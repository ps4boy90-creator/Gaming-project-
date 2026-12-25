"""Trains the voice decoder on one uploaded voice.

    GameVoiceChanger.exe --train VOICE_FOLDER

Out of the box the decoder imitates anybody from a 256-number summary of their voice. Training
continues from there on that person's own recordings. For every recording the app first makes
practice material: the same sentences in the voices of other people. The decoder then hears
somebody else say a sentence and is corrected until it produces it the way this person said it,
which is exactly its job during a game.

It runs in a process of its own at the lowest priority, reports through a small status file, and
continues where it stopped if the app is closed. This is the only part of the app that uses
PyTorch; the live voice changer never loads it.

The network follows MeanVC2 (ASLP-lab, Apache-2.0: src/model/backbones/dit.py). The loss does not:
see `voice_loss`.
"""

from __future__ import annotations

import json
import math
import os
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import torch
import torch.nn.functional as F

from . import paths, windows
from .dsp import resample, rms_db
from .engine import HOP, MELS, PRESETS, SAMPLE_RATE, SpeakerEncoder, VoiceEngine

HEADS, HEAD_DIM, LAYERS = 2, 64, 4
LOOK_BACK = (2, 2, 1, 1)        # chunks of the past each layer sees
LOOK_AHEAD = (4, 0, 0, 0)       # frames of the next chunk each layer sees


# -- what the decoder must learn to produce -------------------------------------------------


def _mel_bank(n_fft: int = 1024) -> np.ndarray:
    """Slaney mel filters, as in librosa.filters.mel(sr=16000, n_fft=1024, n_mels=80)."""
    step, knee, log_step = 200.0 / 3, 1000.0, np.log(6.4) / 27
    top = knee / step + np.log(8000.0 / knee) / log_step
    mel = np.linspace(0.0, top, MELS + 2)
    edges = np.where(mel < knee / step, mel * step, knee * np.exp(log_step * (mel - knee / step)))
    bins = np.arange(n_fft // 2 + 1) * SAMPLE_RATE / n_fft
    rising = (bins - edges[:-2, None]) / (edges[1:-1] - edges[:-2])[:, None]
    falling = (edges[2:, None] - bins) / (edges[2:] - edges[1:-1])[:, None]
    return np.maximum(0, np.minimum(rising, falling)) * (2 / (edges[2:] - edges[:-2]))[:, None]


def mel_frames(samples: np.ndarray) -> np.ndarray:
    """Mel frames in the decoder's own scale (-1 to 1), one row per 10 ms."""
    n_fft, win = 1024, 640
    window = np.zeros(n_fft)
    window[(n_fft - win) // 2 : (n_fft + win) // 2] = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(win) / win)
    count = len(samples) // HOP
    padded = np.pad(samples.astype(np.float64), n_fft // 2)
    frames = np.lib.stride_tricks.sliding_window_view(padded, n_fft)[::HOP][:count]
    spectrum = np.abs(np.fft.rfft(frames * window, axis=1))
    level = 20 * np.log10(np.maximum(spectrum @ _mel_bank().T, 10 ** (-115 / 20))) - 20
    return np.clip(2 * (level + 115) / 115 - 1, -1, 1).astype(np.float32)


# -- the decoder ----------------------------------------------------------------------------


def _attention_masks(length: int, chunk: int) -> list[torch.Tensor]:
    index = torch.arange(length)
    row, column = (index // chunk)[:, None], (index // chunk)[None, :]
    masks = []
    for back, ahead in zip(LOOK_BACK, LOOK_AHEAD):
        seen = (column <= row) & (column >= row - back)
        seen |= (column == row + 1) & ((index % chunk)[None, :] < ahead)
        masks.append(torch.where(seen, 0.0, -torch.inf))
    return masks


def _rotary(length: int, inv_freq: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor]:
    angles = torch.arange(length)[:, None].float() * inv_freq[None]
    angles = angles.repeat_interleave(2, dim=-1)
    return angles.cos(), angles.sin()


def _rotate(x: torch.Tensor, rope) -> torch.Tensor:
    cos, sin = rope
    turned = torch.stack((-x[..., 1::2], x[..., ::2]), dim=-1).flatten(-2)
    return x * cos + turned * sin


class Decoder:
    """The MeanVC2 decoder as plain functions over a dictionary of named weights."""

    def __init__(self, weights: dict[str, torch.Tensor], chunk: int):
        self.w = weights
        self.chunk = chunk
        self._shape: int | None = None

    def _linear(self, name: str, x: torch.Tensor) -> torch.Tensor:
        return F.linear(x, self.w[f"{name}.weight"], self.w[f"{name}.bias"])

    def _norm(self, name: str, x: torch.Tensor) -> torch.Tensor:
        return F.layer_norm(x, x.shape[-1:], self.w[f"{name}.weight"], self.w[f"{name}.bias"])

    def _rms(self, name: str, x: torch.Tensor) -> torch.Tensor:
        return x * torch.rsqrt(x.square().mean(-1, keepdim=True) + 1e-6) * self.w[f"{name}.weight"]

    def _time(self, name: str, t: torch.Tensor) -> torch.Tensor:
        freq = torch.exp(torch.arange(128).float() * -(math.log(10000) / 127))
        angle = 1000 * t[:, None] * freq[None]
        x = torch.cat((angle.sin(), angle.cos()), dim=-1)
        return self._linear(f"{name}.time_mlp.2", F.silu(self._linear(f"{name}.time_mlp.0", x)))

    def voice_memory(self, voice: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor]:
        """What the live decoder needs to know about the voice, computed once."""
        out = []
        for kind in "kv":
            x = self._linear(f"gtm.mlp_{kind}.2", F.silu(self._linear(f"gtm.mlp_{kind}.0", voice)))
            x = x.view(len(voice), 32, 256) + torch.tanh(self.w[f"gtm.{kind}_prior"])
            out.append(self._linear(f"temporal_timbre.{kind}_proj", self._norm(f"gtm.norm_{kind}", x)))
        return out[0], out[1]

    def _timbre(self, content: torch.Tensor, memory) -> torch.Tensor:
        split = lambda x: x.view(*x.shape[:2], 4, 32).transpose(1, 2)
        query = split(self._linear("temporal_timbre.q_proj", content))
        key, value = split(memory[0]), split(memory[1])
        weight = torch.softmax(query @ key.transpose(-2, -1) * 32**-0.5, dim=-1)
        x = (weight @ value).transpose(1, 2).flatten(2)
        return self._norm("temporal_timbre.attn_norm", self._linear("temporal_timbre.out_proj", x))

    def _block(self, i: int, x: torch.Tensor, time: torch.Tensor) -> torch.Tensor:
        at = f"transformer_blocks.{i}"
        shift, scale, gate, shift2, scale2, gate2 = self._linear(f"{at}.attn_norm.linear", time)[:, None].chunk(6, -1)
        y = F.layer_norm(x, x.shape[-1:], eps=1e-6) * (1 + scale) + shift
        split = lambda z: z.view(*z.shape[:2], HEADS, HEAD_DIM).transpose(1, 2)
        query = _rotate(self._rms(f"{at}.attn.q_norm", split(self._linear(f"{at}.attn.to_q", y))), self._rope)
        key = _rotate(self._rms(f"{at}.attn.k_norm", split(self._linear(f"{at}.attn.to_k", y))), self._rope)
        value = split(self._linear(f"{at}.attn.to_v", y))
        weight = torch.softmax(query @ key.transpose(-2, -1) / math.sqrt(HEAD_DIM) + self._masks[i], dim=-1)
        x = x + gate * self._linear(f"{at}.attn.to_out.0", (weight @ value).transpose(1, 2).flatten(2))
        y = F.layer_norm(x, x.shape[-1:], eps=1e-6) * (1 + scale2) + shift2
        y = F.gelu(self._linear(f"{at}.ff.ff.0.0", y), approximate="tanh")
        return x + gate2 * self._linear(f"{at}.ff.ff.2", y)

    def __call__(self, x, t, r, content, voice, hide: torch.Tensor | None = None) -> torch.Tensor:
        """Velocity for noisy frames `x`. `hide` marks items whose content and voice are withheld."""
        if self._shape != x.shape[1]:
            self._shape = x.shape[1]
            self._masks = _attention_masks(x.shape[1], self.chunk)
            self._rope = _rotary(x.shape[1], self.w["rotary_embed.inv_freq"])
        time = F.silu(self._time("t_time_embed", t) + self._time("r_time_embed", r))
        timbre = self._timbre(content, self.voice_memory(voice))
        voices = voice[:, None].expand(-1, x.shape[1], -1)
        if hide is not None:
            show = (~hide).float()[:, None, None]
            timbre, voices = timbre * show, voices * show
        x = self._linear("input_embed.proj", torch.cat((x, timbre, voices), dim=-1))
        for i in range(LAYERS):
            x = self._block(i, x, time)
        scale, shift = self._linear("norm_out.linear", time)[:, None].chunk(2, -1)
        return self._linear("proj_out", F.layer_norm(x, x.shape[-1:], eps=1e-6) * (1 + scale) + shift)


def live_weights(model: Decoder, voice: np.ndarray) -> dict[str, np.ndarray]:
    """Everything the live converter needs, by the names used in decoder_*.onnx.

    Matrices are stored as int8 with one scale per output, like tools/prepare_models.py does.
    """
    out = {}
    with torch.no_grad():
        spk = torch.from_numpy(np.asarray(voice, np.float32)).reshape(1, 256)
        keys, values = model.voice_memory(spk)
        out |= {"voice": spk[:, None].numpy(), "voice_keys": keys.numpy(), "voice_values": values.numpy()}
    for name, weight in model.w.items():
        if name.startswith(("gtm.", "temporal_timbre.k_proj", "temporal_timbre.v_proj", "rotary_embed.")):
            continue        # already summed up in the three arrays above
        array = weight.detach().numpy()
        if array.ndim == 2:
            scale = np.maximum(np.abs(array).max(axis=1), 1e-8) / 64
            out[f"{name}.int8"] = np.ascontiguousarray(np.rint(array.T / scale), np.int8)
            out[f"{name}.scale"] = scale.astype(np.float32)
        else:
            out[name] = array.astype(np.float32)
    return out


# -- learning -------------------------------------------------------------------------------

GUIDANCE = 2.0          # as in MeanVC2's own training
JUMP_SHARE = 0.4        # part of each batch spent on the two jumps used live


def _small_steps(model: Decoder, x, content, voice, start, end, count: int = 3):
    for i in range(count):
        t = start + (end - start) * (i + 0.5) / count
        x = x + ((end - start) / count)[:, None, None] * model(x, t, t, content, voice)
    return x


def voice_loss(model: Decoder, steady: Decoder, original: Decoder, mel, content, voice, keep: int,
               jumps: bool) -> torch.Tensor:
    """How far `model` is from turning `content` into the real frames `mel`.

    The last `keep` examples are not recordings of the person but everyday sentences as the
    original model says them in this voice. There the model must simply stay as it was, or it
    would forget every sound that a short recording happens to lack.

    Two things differ from how MeanVC2 itself was trained, because its loss makes a single voice
    trained at home less alike, not more:

    * Guidance steers away from what an average speaker would sound like. That average must come
      from the `original` model. A model that hears only one voice soon takes that voice for the
      average, and the push towards it disappears.
    * The live converter covers the way from noise to voice in two big jumps. They are learned from
      `steady`, a running average of the model that takes the same way in small steps, instead of
      from derivatives of the model, which are too noisy with small batches.
    """
    batch = len(mel)
    t = torch.sigmoid(1.2 * torch.randn(batch))
    r = t.clone()
    noise = torch.randn_like(mel)
    at = t[:, None, None]
    x, velocity = (1 - at) * mel + at * noise, noise - mel
    with torch.no_grad():
        real = torch.arange(batch) < batch - keep
        # One call: the "average speaker" for recordings, the original's own answer for the rest.
        answer = original(x, t, t, content, voice, real)
        guided = GUIDANCE * velocity + (1 - GUIDANCE) * answer
        target = torch.where(real[:, None, None], guided, answer)
        if jumps:
            order = torch.randperm(batch)       # both kinds of examples take part in the jumps
            x, t, r, target, content, voice = (v[order] for v in (x, t, r, target, content, voice))
            count = int(batch * JUMP_SHARE)
            half = count // 2
            start = torch.ones(count)
            start[half:] = 0.5
            here = torch.randn(count, *mel.shape[1:])
            said, who = content[:count], voice[:count]
            here[half:] = _small_steps(steady, here[half:], said[half:], who[half:], start[half:] + 0.5, start[half:])
            there = _small_steps(steady, here, said, who, start, start - 0.5)
            x[:count], target[:count] = here, (here - there) / 0.5
            t[:count], r[:count] = start, start - 0.5
    error = (model(x, t, r, content, voice) - target).square().mean(-1)
    return (error / (error.detach() + 1e-3).sqrt()).mean()


# -- the job --------------------------------------------------------------------------------

LENGTH, BATCH = 96, 16          # about one second per example, 16 examples per step
RATE = 2e-4
BLENDS = (0.25, 0.5, 0.75, 1.0)
DECODERS = ("quality", "fast")  # "quality" first: it serves two of the three speed modes


def base_weights_path(decoder: str) -> Path:
    return paths.models_dir() / f"trainable_{decoder}.npz"


def practice_voices() -> list[np.ndarray]:
    with np.load(paths.presets_dir() / "practice_voices.npz") as file:
        return [file[name] for name in file.files]


class Status:
    """What the window shows. Written to training.json next to the voice."""

    def __init__(self, folder: Path, go_on: bool = False):
        self._path = folder / "training.json"
        self.values = {"state": "running", "stage": "Getting ready", "done": 0.0, "total_left": None}
        if go_on:
            try:
                self.values |= json.loads(self._path.read_text("utf-8"))
            except (OSError, ValueError):
                pass

    def update(self, **values) -> None:
        self.values |= values
        temporary = self._path.with_suffix(".tmp")
        temporary.write_text(json.dumps(self.values), "utf-8")
        for _ in range(20):     # Windows refuses while the window is reading the file
            try:
                temporary.replace(self._path)
                return
            except PermissionError:
                time.sleep(0.02)


def wait_while_paused(status: Status) -> float:
    if not paths.training_pause().exists():
        return 0.0
    began = time.time()
    status.update(state="paused")
    while paths.training_pause().exists():
        time.sleep(0.5)
    status.update(state="running")
    return time.time() - began


def _at_level(x: np.ndarray, db: float) -> np.ndarray:
    return x * np.float32(10 ** ((db - rms_db(x)) / 20))


class Workers:
    """A few converters working side by side."""

    def __init__(self, count: int):
        self._engines = [{} for _ in range(count)]
        self._pool = ThreadPoolExecutor(count)
        self._free = list(range(count))

    def map(self, work, items):
        def one(item):
            while paths.training_pause().exists():
                time.sleep(0.5)
            slot = self._free.pop()
            try:
                return work(self._engines[slot], item)
            finally:
                self._free.append(slot)

        return self._pool.map(one, items)


def _followed(results, count: int, status: Status, share: tuple[float, float]):
    """Pass results on while keeping the status up to date."""
    for i, result in enumerate(results, 1):
        wait_while_paused(status)
        status.update(stage="Preparing practice sentences", done=share[0] + (share[1] - share[0]) * i / count)
        yield result


def _engine(engines: dict, preset: str) -> VoiceEngine:
    if preset not in engines:
        engines[preset] = VoiceEngine(paths.models_dir(), preset)
    return engines[preset]


def convert(engine: VoiceEngine, x: np.ndarray) -> np.ndarray:
    """Convert a whole recording; the result lines up with it sample by sample."""
    engine.reset()
    out = engine.process(np.concatenate([x, np.zeros(SAMPLE_RATE, np.float32)]))[: len(x)]
    return np.pad(out, (0, len(x) - len(out)))


def everyday_sentences(voice: np.ndarray, workers: Workers, status: Status, share: tuple[float, float]):
    """Sentences read by others, and how the original model says them in this voice."""
    import soundfile as sf

    sentences = _at_level(sf.read(paths.presets_dir() / "sentences.ogg", dtype="float32")[0], -23)
    piece = 12 * SAMPLE_RATE
    jobs = [(preset, sentences[i : i + piece]) for preset in ("fast", "quality") for i in range(0, len(sentences), piece)]

    def work(engines, job):
        preset, part = job
        speaker = _engine(engines, "balanced" if preset == "fast" else "quality")
        speaker.set_voice(voice)
        said, sound = _engine(engines, preset).content_of(part), mel_frames(convert(speaker, part))
        n = min(len(said), len(sound))
        return said[:n], sound[:n]

    said, sound = zip(*_followed(workers.map(work, jobs), len(jobs), status, share))
    return np.concatenate(said), np.concatenate(sound)


def practice_material(speech: np.ndarray, sets: int, workers: Workers, status: Status,
                      share: tuple[float, float]):
    """The recording's content as spoken by other people: `sets` versions, each [frames, 256]."""
    others = practice_voices()
    piece = 12 * SAMPLE_RATE
    pieces = [speech[i : i + piece] for i in range(0, len(speech), piece)]
    pieces = [p for p in pieces if len(p) > SAMPLE_RATE]
    rng = np.random.default_rng(0)
    jobs = [(s, p, others[rng.integers(len(others))]) for s in range(sets) for p in pieces]

    def work(engines, job):
        number, part, other = job
        speaker = _engine(engines, "balanced")
        speaker.set_voice(other)
        spoken = _at_level(convert(speaker, part), -23)
        # Live, the content comes from either of two encoders, depending on the speed mode.
        return _engine(engines, "quality" if number % 2 else "fast").content_of(spoken)[: len(part) // HOP]

    content = list(_followed(workers.map(work, jobs), len(jobs), status, share))
    lengths = [min(len(content[s * len(pieces) + k]) for s in range(sets)) for k in range(len(pieces))]
    mel = [mel_frames(p) for p in pieces]
    lengths = [min(n, len(m)) for n, m in zip(lengths, mel)]
    sets_out = [
        np.concatenate([content[s * len(pieces) + k][:n] for k, n in enumerate(lengths)]) for s in range(sets)
    ]
    return np.concatenate([m[:n] for m, n in zip(mel, lengths)]), sets_out


class Judge:
    """Scores a decoder the way it will be used: several other people's speech in, this voice out.

    The voice is compared with `unseen`, recordings of the person that training never gets. Judged
    by the recordings it practised on, or with a single speaker, training looks good even when it
    does nothing.
    """

    def __init__(self, voice: np.ndarray, decoder: str, unseen: np.ndarray):
        import soundfile as sf

        from . import voices

        self._encoder = SpeakerEncoder(voices.encoder_path(), threads=_threads())
        self._engine = VoiceEngine(paths.models_dir(), decoder, threads=2)
        self._voice = voice
        reference = self._encoder.embed(unseen)
        self._reference = reference / np.linalg.norm(reference)
        files = sorted(paths.presets_dir().glob("checker*.ogg"))
        self._speech = [_at_level(sf.read(file, dtype="float32")[0], -23) for file in files]
        self._said = [self._engine.content_of(x) for x in self._speech]

    def __call__(self, trained: Path | None) -> dict:
        self._engine.set_voice(self._voice, trained)
        return self.score(lambda speech: convert(self._engine, speech))

    def score(self, speak) -> dict:
        """`speak` turns 16 kHz speech of somebody else into 16 kHz speech in the voice."""
        likeness, clearness, level = [], [], []
        for speech, said in zip(self._speech, self._said):
            out = speak(speech)
            heard = self._encoder.embed(out)
            likeness.append(float(heard @ self._reference / np.linalg.norm(heard)))
            again = self._engine.content_of(_at_level(out, -23))
            n = min(len(said), len(again))
            a, b = said[:n] - said.mean(0), again[:n] - again.mean(0)
            clearness.append(float(np.mean(
                np.sum(a * b, axis=1) / (np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1) + 1e-6))))
            level.append(rms_db(out))
        return {"likeness": likeness, "clearness": float(np.mean(clearness)), "level_db": float(np.mean(level))}


CLEAR_WIN = 0.012       # smaller gains than this are within the error of measurement


def better(new: dict, old: dict) -> float:
    """Average gain in likeness, minus a price for words getting harder to understand.

    Zero unless the voice got closer for most of the speakers.
    """
    gains = np.array(new["likeness"]) - np.array(old["likeness"])
    gain = float(gains.mean()) - 2 * max(0.0, old["clearness"] - new["clearness"] - 0.02)
    return gain if np.mean(gains > 0) > 0.5 and gain > CLEAR_WIN else 0.0


def better_on_card(new: dict, old: dict) -> float:
    """The same for a graphics-card voice compared with the light one.

    Clearer words count in its favour here, and it does not need a clear win: at equal likeness it is
    the better voice, because it carries the full sound range where the light one stops at 8 kHz.
    """
    gain = float(np.mean(new["likeness"]) - np.mean(old["likeness"]))
    clear = float(np.clip(new["clearness"] - old["clearness"], -0.1, 0.05))
    return gain + clear


def _threads() -> int:
    logical = os.cpu_count() or 4
    return max(1, logical // 2 if logical >= 8 else logical)


def _save_atomically(path: Path, write) -> None:
    temporary = path.with_name(path.name + ".tmp")
    with open(temporary, "wb") as file:
        write(file)
    temporary.replace(path)


def everyday_count(seconds: float) -> int:
    """How many of a batch's examples are everyday sentences (see `voice_loss`).

    With 25 seconds of speech they decide whether training helps or harms. With minutes of it the
    recordings cover most sounds themselves, and too many everyday sentences hold the voice back.
    """
    return int(np.clip(round(6 * (45 / max(seconds, 1)) ** 0.75), 1, 6))


def step_count(seconds: float) -> int:
    """More speech is worth more practice. Beyond this, longer training did not get closer."""
    if "GVC_TRAIN_STEPS" in os.environ:     # for tests
        return int(os.environ["GVC_TRAIN_STEPS"])
    return int(np.clip(350 + seconds, 350, 600))


def train_decoder(folder: Path, decoder: str, voice: np.ndarray, material: dict, judge: Judge, status: Status,
                  steps: int, keep: int, share: tuple[float, float], rounds_after: int) -> dict:
    """Train one decoder and keep its best version, if any beats the untrained one."""
    result, checkpoint = folder / f"trained_{decoder}.npz", folder / "checkpoint.pt"
    with np.load(base_weights_path(decoder)) as file:
        start = {name: torch.from_numpy(file[name].astype(np.float32)) for name in file.files}
    chunk = PRESETS[decoder].chunk
    names = [name for name in start if not name.startswith("rotary_embed.")]
    weights = {name: value.clone() for name, value in start.items()}
    average = {name: value.clone() for name, value in start.items()}
    learned = [weights[name].requires_grad_(True) for name in names]
    model, steady, original = Decoder(weights, chunk), Decoder(average, chunk), Decoder(start, chunk)
    optimizer = torch.optim.AdamW(learned, lr=RATE, weight_decay=0.01, betas=(0.9, 0.99))
    mel, contents = material["mel"], [material[name] for name in material if name.startswith("set")]
    before = judge(None)
    first = 1
    if checkpoint.exists():
        saved = torch.load(checkpoint, weights_only=True)
        if saved["decoder"] == decoder and saved["steps"] == steps:
            with torch.no_grad():
                for name in names:
                    weights[name].copy_(saved["weights"][name])
                    average[name].copy_(saved["average"][name])
            optimizer.load_state_dict(saved["optimizer"])
            first = saved["step"] + 1

    def save(step: int) -> None:
        state = {"decoder": decoder, "steps": steps, "step": step, "optimizer": optimizer.state_dict(),
                 "weights": {n: weights[n].detach() for n in names}, "average": {n: average[n] for n in names}}
        _save_atomically(checkpoint, lambda file: torch.save(state, file))

    who = torch.from_numpy(np.asarray(voice, np.float32)).expand(BATCH, -1)
    rng = np.random.default_rng(first)
    torch.manual_seed(first)
    began, waited, saved_at = time.time(), 0.0, time.time()
    for step in range(first, steps + 1):
        paused = wait_while_paused(status)
        waited += paused
        for group in optimizer.param_groups:
            group["lr"] = RATE * min(1, step / 50) * (0.05 + 0.95 * 0.5 * (1 + math.cos(math.pi * step / steps)))
        cut = lambda array, places: [array[i : i + LENGTH] for i in places]
        own = rng.integers(0, len(mel) - LENGTH + 1, BATCH - keep)
        everyday = rng.integers(0, len(material["everyday_mel"]) - LENGTH + 1, keep)
        truth = np.stack(cut(mel, own) + cut(material["everyday_mel"], everyday))
        said = np.stack([contents[rng.integers(len(contents))][i : i + LENGTH] for i in own]
                        + cut(material["everyday"], everyday))
        loss = voice_loss(model, steady, original, torch.from_numpy(truth), torch.from_numpy(said), who, keep,
                          jumps=step > 0.3 * steps)
        optimizer.zero_grad(set_to_none=True)
        loss.backward()
        torch.nn.utils.clip_grad_norm_(learned, 1.0)
        optimizer.step()
        with torch.no_grad():
            for name, value in zip(names, learned):
                average[name].lerp_(value, min(0.02, step**-0.7))
        if time.time() - saved_at > 120 or paused:
            save(step)
            saved_at = time.time()
        if step % 5 == 0 or step == steps:
            per_step = (time.time() - began - waited) / (step - first + 1)
            low, high = share
            status.update(stage="Learning the voice", done=low + 0.95 * (high - low) * step / steps,
                          total_left=round(per_step * (steps - step + rounds_after * steps)))

    # Practice on one voice also wears down what the model knew before. Going only part of the way
    # from the old weights to the new ones keeps most of the likeness and little of the damage. How
    # far is best differs from voice to voice, so try.
    status.update(stage="Choosing the best result", total_left=None)
    best, candidate = {**before, "gain": 0.0, "blend": 0.0}, folder / f"candidate_{decoder}.npz"
    for blend in BLENDS:
        wait_while_paused(status)
        mixed = Decoder({name: start[name] + blend * (average[name] - start[name]) for name in start}, chunk)
        arrays = live_weights(mixed, voice)
        _save_atomically(candidate, lambda file: np.savez(file, **arrays))
        score = judge(candidate)
        gain = better(score, before)
        if gain > best["gain"]:
            best = {**score, "gain": gain, "blend": blend}
            candidate.replace(result)
        candidate.unlink(missing_ok=True)
    checkpoint.unlink(missing_ok=True)
    average_of = lambda score: round(float(np.mean(score["likeness"])), 3)
    return {"before": average_of(before), "after": average_of(best),
            "clearness_before": round(before["clearness"], 3), "clearness_after": round(best["clearness"], 3),
            "blend": best["blend"], "steps": steps, "improved": best["blend"] > 0}


def studio_steps(seconds: float) -> int:
    if "GVC_TRAIN_STEPS" in os.environ:     # for tests
        return int(os.environ["GVC_TRAIN_STEPS"])
    return int(np.clip(1200 + 6 * seconds, 1500, 4000))


def train_on_card(folder: Path, status: Status, device: torch.device) -> dict:
    """Train a graphics-card voice (rvc.py) and keep its best version, if it beats the light one.

    Raises rvc_training.Paused when the voice changer is turned on: a game needs the card's memory,
    so this process has to end, not just wait.
    """
    import soundfile as sf

    from . import gpu, rvc_live, rvc_training
    from .rvc import RATE as STUDIO_RATE

    info = json.loads((folder / "voice.json").read_text("utf-8"))
    voice = np.asarray(info["embedding"], np.float32)
    speech, rate = sf.read(folder / "speech.flac", dtype="float32")
    speech = resample(speech, rate, STUDIO_RATE)
    held = int(np.clip(0.12 * len(speech), 8 * STUDIO_RATE, 25 * STUDIO_RATE))
    speech, unseen = speech[:-held], resample(speech[-held:], STUDIO_RATE, SAMPLE_RATE)
    steps = studio_steps(len(speech) / STUDIO_RATE)

    listener = rvc_training.Listener(gpu.models(), device)
    material = rvc_training.prepare(
        speech, listener, lambda part: status.update(stage="Listening to the recording", done=0.05 * part, on_card=False))
    judge, engine = Judge(voice, "quality", unseen), rvc_live.StudioEngine(listener, "quality")
    if device.type == "cpu":
        engine.p = rvc_live.WHOLE_SECONDS
        engine.reset()
    sounds = rvc_live.sounds_of(material)
    light = folder / "trained_quality.npz"
    before = judge(light if light.exists() else None)
    result, notes = folder / "studio.pt", folder / "studio.json"
    best = json.loads(notes.read_text("utf-8")) if notes.exists() and result.exists() else {**before, "gain": 0.0, "step": 0}

    def speak(x: np.ndarray) -> np.ndarray:
        engine.reset()
        engine.habit = rvc_live.PitchHabit()
        engine.habit.hear(listener.hear(x)[1])
        sound = engine.process(np.concatenate([x, np.zeros(SAMPLE_RATE, np.float32)]))[engine.lag :]
        return resample(sound, engine.rate, SAMPLE_RATE)[: len(x)]

    looks = {round(steps * part) for part in ((0.25, 0.4, 0.55, 0.7, 0.85, 1.0) if device.type == "cuda" else (1.0,))}
    began, first, saved = time.time(), None, time.time()

    def each_step(step: int, net) -> bool:
        nonlocal best, first, saved
        first = first or step
        if step in looks:
            candidate = rvc_live.voice_file(net, material.usual_pitch, sounds)
            engine.use(candidate)
            score = judge.score(speak)
            gain = better_on_card(score, before)
            print(f"step {step}: likeness {np.mean(score['likeness']):.3f} (light voice {np.mean(before['likeness']):.3f}), "
                  f"clearness {score['clearness']:.3f} ({before['clearness']:.3f}), {rvc_training.fit.losses}", flush=True)
            if gain > best["gain"] or "GVC_CARD" in os.environ:     # tests are too short to improve anything
                best = {**score, "gain": gain, "step": step}
                _save_atomically(result, lambda file: torch.save(candidate, file))
                _save_atomically(notes, lambda file: file.write(json.dumps(best).encode()))
                status.update(ready=["studio"])
        if step % 10 == 0 or step == steps:
            left = (time.time() - began) / (step - first + 1) * (steps - step)
            status.update(stage="Learning the voice", done=0.05 + 0.95 * step / steps, total_left=round(left))
        if time.time() - saved > 180:
            saved = time.time()
            return True
        return False

    batch = 2
    if device.type == "cuda":
        batch = 8 if torch.cuda.get_device_properties(device).total_memory > 10e9 else 4
    rvc_training.fit(gpu.models(), material, steps, batch, folder / "studio_checkpoint.pt",
                     paths.training_pause().exists, each_step)
    (folder / "studio_checkpoint.pt").unlink(missing_ok=True)
    average_of = lambda score: round(float(np.mean(score["likeness"])), 3)
    return {"before": average_of(before), "after": average_of(best), "clearness_before": round(before["clearness"], 3),
            "clearness_after": round(best["clearness"], 3), "best_step": best["step"], "steps": steps,
            "improved": best["step"] > 0}


def train(folder: Path) -> dict:
    """Train on the voice in `folder`, on the graphics card if it is set up. Safe to call again."""
    from . import gpu

    status = Status(folder)
    status.update()
    card = gpu.device()
    if card is not None:
        from .rvc_training import Paused

        print(f"PyTorch {torch.__version__} on {card}", flush=True)
        status.update(card=(torch.cuda.get_device_name(card).replace("NVIDIA ", "").replace("GeForce ", "")
                            if card.type == "cuda" else "graphics card"))

        try:
            result = train_on_card(folder, status, card)
            if result["improved"]:
                status.update(state="done", stage="Trained", done=1.0, total_left=0, on_card=True, results={"studio": result})
                return {"studio": result}
        except Paused:
            raise
        except Exception:       # out of memory, a driver problem: the light training still works
            import traceback

            traceback.print_exc()
            status.update(card_problem=True)
    elif gpu.ready():
        status.update(card_problem=True)
    status.update(on_card=gpu.ready())
    return train_light(folder, status)


def train_light(folder: Path, status: Status) -> dict:
    """Train both decoders of the light converter on the processor."""
    import soundfile as sf

    torch.set_num_threads(_threads())
    info = json.loads((folder / "voice.json").read_text("utf-8"))
    voice = np.asarray(info["embedding"], np.float32)
    speech, rate = sf.read(folder / "speech.flac", dtype="float32")
    speech = resample(speech, rate, SAMPLE_RATE)
    # Keep a part from the end out of training, to judge the result by.
    held = int(np.clip(0.12 * len(speech), 8 * SAMPLE_RATE, 25 * SAMPLE_RATE))
    speech, unseen = speech[:-held], speech[-held:]
    seconds = len(speech) / SAMPLE_RATE

    prepared = folder / "practice.npz"
    if prepared.exists():
        with np.load(prepared) as file:
            material = {name: file[name] for name in file.files}
    else:
        # Match the loudness the model gives this voice by itself, so no effort goes into volume.
        speech = _at_level(speech, Judge(voice, "quality", unseen)(None)["level_db"])
        sets = int(np.clip(300 / seconds, 2, 8))
        workers = Workers(max(1, _threads() - 1))
        mel, contents = practice_material(speech, sets, workers, status, (0.0, 0.08))
        material = {"mel": mel, **{f"set{i}": c for i, c in enumerate(contents)}}
        material["everyday"], material["everyday_mel"] = everyday_sentences(voice, workers, status, (0.08, 0.12))
        _save_atomically(prepared, lambda file: np.savez(file, **material))

    results, steps = {}, step_count(seconds)
    for i, decoder in enumerate(DECODERS):
        finished = folder / f"result_{decoder}.json"
        if finished.exists():
            results[decoder] = json.loads(finished.read_text("utf-8"))
            continue
        share = (0.12 + 0.44 * i, 0.12 + 0.44 * (i + 1))
        results[decoder] = train_decoder(
            folder, decoder, voice, material, Judge(voice, decoder, unseen), status, steps,
            min(BATCH - 1, everyday_count(seconds)), share, len(DECODERS) - 1 - i)
        finished.write_text(json.dumps(results[decoder]), "utf-8")
        status.update(ready=[d for d in results if results[d]["improved"]])
    prepared.unlink(missing_ok=True)
    status.update(state="done", stage="Trained", done=1.0, total_left=0, results=results)
    return results


def main(folder: Path, parent: int | None = None) -> int:
    windows.stay_in_background()
    if parent:
        windows.exit_with(parent)
    try:
        train(folder)
        return 0
    except Exception as error:
        status = Status(folder, go_on=True)
        if type(error).__name__ == "Paused":
            status.update(state="paused")
            return 0
        # Do not let the error out: Windows would show it in a box and keep this process waiting for a click.
        import traceback

        traceback.print_exc()
        status.update(state="failed", message=f"{type(error).__name__}: {error}")
        return 1
