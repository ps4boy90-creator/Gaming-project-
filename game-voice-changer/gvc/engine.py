"""Real-time voice conversion engine.

Runs MeanVC2 (ASLP-lab, Apache-2.0) as a set of ONNX graphs on the CPU (see
tools/prepare_models.py for how the graphs are made). Audio goes in
at 16 kHz in blocks of any size and converted audio comes out at 16 kHz as soon as the
model has seen enough. All model state is carried between calls, so the output is one
continuous signal.

    microphone -> log-mel -> content encoder -> flow decoder + target voice -> vocoder

The target voice is a 256-number embedding made once per uploaded sample (see
`SpeakerEncoder`), so switching voices while talking costs nothing.
"""

from __future__ import annotations

import time
from dataclasses import dataclass
from pathlib import Path

import numpy as np

SAMPLE_RATE = 16000
HOP = 160          # one mel frame = 10 ms
FRAME = 400        # analysis frame = 25 ms
N_FFT = 640        # vocoder FFT size
MELS = 80
LOOKAHEAD = 4      # future frames the decoder sees (40 ms)
OFFSET_LIMIT = 4000


@dataclass(frozen=True)
class Preset:
    encoder: str       # which content encoder: content_<encoder>.onnx
    decoder: str       # which decoder: decoder_<decoder>.onnx + voice_<decoder>.onnx
    window: int        # content-encoder window, frames
    stride: int        # content-encoder hop, frames
    cache: int         # content-encoder attention cache length
    chunk: int         # frames produced per decoder step
    steps: int         # flow steps per chunk


# "balanced" pairs the quick encoder with the better decoder.
PRESETS = {
    "fast": Preset("fast", "fast", window=11, stride=8, cache=4, chunk=4, steps=2),
    "balanced": Preset("fast", "quality", window=11, stride=8, cache=4, chunk=12, steps=2),
    "quality": Preset("quality", "quality", window=19, stride=16, cache=8, chunk=12, steps=2),
}


def _session(path: Path, threads: int, weights: dict[str, np.ndarray] | None = None):
    """Load a graph, optionally with some of its weights replaced by others of the same shape."""
    import onnxruntime as ort

    options = ort.SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    # Idle worker threads must sleep instead of spinning, or they steal CPU from the game.
    options.add_session_config_entry("session.intra_op.allow_spinning", "0")
    options.log_severity_level = 3
    values = {name: ort.OrtValue.ortvalue_from_numpy(array) for name, array in (weights or {}).items()}
    for name, value in values.items():
        options.add_initializer(name, value)
    session = ort.InferenceSession(str(path), options, providers=["CPUExecutionProvider"])
    session._replaced = values      # the session reads this memory for as long as it lives
    return session


def _mel_scale(hz):
    return 1127.0 * np.log(1.0 + np.asarray(hz) / 700.0)


def _kaldi_mel_bank(n_fft: int = 512) -> np.ndarray:
    centers = np.linspace(_mel_scale(20.0), _mel_scale(8000.0), MELS + 2)
    bins = _mel_scale(np.arange(n_fft // 2) * SAMPLE_RATE / n_fft)
    bank = np.zeros((MELS, n_fft // 2 + 1))
    for m in range(MELS):
        left, center, right = centers[m : m + 3]
        rising = (bins - left) / (center - left)
        falling = (right - bins) / (right - center)
        bank[m, : n_fft // 2] = np.maximum(0.0, np.minimum(rising, falling))
    return bank


_BANK_T = _kaldi_mel_bank().T
_POVEY = (0.5 - 0.5 * np.cos(2 * np.pi * np.arange(FRAME) / (FRAME - 1))) ** 0.85
_HANN = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(N_FFT) / N_FFT)


def fbank(samples: np.ndarray) -> np.ndarray:
    """Kaldi-compatible 80-bin log-mel features, one row per 10 ms."""
    count = 1 + (len(samples) - FRAME) // HOP
    index = np.arange(FRAME)[None, :] + HOP * np.arange(count)[:, None]
    frames = samples.astype(np.float64)[index] * 32768.0
    frames -= frames.mean(axis=1, keepdims=True)
    emphasized = np.empty_like(frames)
    emphasized[:, 0] = frames[:, 0] * (1 - 0.97)
    emphasized[:, 1:] = frames[:, 1:] - 0.97 * frames[:, :-1]
    power = np.abs(np.fft.rfft(emphasized * _POVEY, 512, axis=1)) ** 2
    return np.log(np.maximum(power @ _BANK_T, np.finfo(np.float32).eps)).astype(np.float32)


def _vocoder_mel_centers() -> np.ndarray:
    """Centre frequency of each decoder mel band (Slaney scale, 0 to 8 kHz)."""
    step, knee, log_step = 200.0 / 3, 1000.0, np.log(6.4) / 27
    top = knee / step + np.log(8000.0 / knee) / log_step
    mel = np.linspace(0.0, top, MELS + 2)[1:-1]
    return np.where(mel < knee / step, mel * step, knee * np.exp(log_step * (mel - knee / step)))


class PitchShift:
    """Moves the voice up or down by stretching each mel frame along frequency. Adds no delay."""

    def __init__(self, semitones: float):
        centers = _vocoder_mel_centers()
        source = np.interp(centers / 2 ** (semitones / 12), centers, np.arange(MELS))
        self._low = np.minimum(source.astype(np.int64), MELS - 2)
        self._weight = (source - self._low).astype(np.float32)[None, :, None]

    def __call__(self, mel: np.ndarray) -> np.ndarray:
        return mel[:, self._low] * (1 - self._weight) + mel[:, self._low + 1] * self._weight


class StreamingVocoder:
    """Turns mel frames into audio, a few frames at a time, with clean joints.

    The vocoder looks at neighbouring frames, so every call repeats `context` past frames, and
    `holdback` frames wait for the next call. Two calls agree on the sound but not on its phase,
    so simply cross-fading them would cancel part of the voice at every joint. Each new piece is
    therefore slid by up to `SEARCH` samples to where it lines up best with the previous one.
    """

    FADE = 160       # cross-fade length, samples (10 ms)
    SEARCH = 80      # +-5 ms: covers a full period of any voice above 100 Hz

    def __init__(self, session, context: int = 16, holdback: int = 2):
        assert holdback * HOP >= self.FADE + self.SEARCH
        self._session = session
        self.context = context
        self.holdback = holdback
        self._fade_in = (0.5 - 0.5 * np.cos(np.pi * (np.arange(self.FADE) + 0.5) / self.FADE)).astype(np.float32)
        self.reset()

    def reset(self) -> None:
        self._mel = np.zeros((1, MELS, 0), np.float32)   # past frames still needed
        self._emitted = 0                                # frames in _mel already played
        self._tail: np.ndarray | None = None             # what followed the last emitted sample

    def _best_shift(self, audio: np.ndarray, start: int) -> int:
        """Where, around `start`, the new audio continues the previous piece best."""
        area = audio[start - self.SEARCH : start + self.SEARCH + self.FADE]
        match = np.correlate(area, self._tail, mode="valid")
        energy = np.convolve(area**2, np.ones(self.FADE, np.float32), mode="valid")
        return int(np.argmax(match / np.sqrt(energy + 1e-6))) - self.SEARCH

    def _decode(self, mel: np.ndarray) -> np.ndarray:
        real, imag = self._session.run(None, {"mel": mel})
        frames = np.fft.irfft(real[0] + 1j * imag[0], N_FFT, axis=0).T * _HANN
        count = frames.shape[0]
        audio = np.zeros((count - 1) * HOP + N_FFT)
        norm = np.zeros_like(audio)
        for i in range(count):
            audio[i * HOP : i * HOP + N_FFT] += frames[i]
            norm[i * HOP : i * HOP + N_FFT] += _HANN**2
        half = N_FFT // 2
        # Sample i*HOP of the result is the centre of mel frame i.
        return (audio[half : half + count * HOP] / np.maximum(norm[half : half + count * HOP], 1e-6)).astype(np.float32)

    def push(self, mel: np.ndarray) -> np.ndarray:
        self._mel = np.concatenate([self._mel, mel], axis=2)
        end = self._mel.shape[2] - self.holdback
        if end <= self._emitted:
            return np.zeros(0, np.float32)
        audio = self._decode(np.ascontiguousarray((self._mel + 1) / 2))
        start, length = self._emitted * HOP, (end - self._emitted) * HOP
        if self._tail is not None:
            if start >= self.SEARCH:
                start += self._best_shift(audio, start)
            audio[start : start + self.FADE] = (
                self._tail * (1 - self._fade_in) + audio[start : start + self.FADE] * self._fade_in
            )
        self._tail = audio[start + length : start + length + self.FADE].copy()
        drop = max(0, end - self.context)
        self._mel = self._mel[:, :, drop:]
        self._emitted = end - drop
        return audio[start : start + length].copy()


class VoiceEngine:
    """Streaming converter. `process(samples)` -> converted samples (possibly none yet)."""

    rate = SAMPLE_RATE      # of the converted sound

    def __init__(self, model_dir: Path, preset: str = "balanced", threads: int = 1, seed: int = 0):
        self.preset_name = preset
        self.p = PRESETS[preset]
        self._history = 2 * self.p.chunk
        self._model_dir, self._threads = model_dir, threads
        self._weights: Path | None = None       # weights learned for one voice, if in use
        self._content = _session(model_dir / f"content_{self.p.encoder}.onnx", threads)
        self._voice_graph = _session(model_dir / f"voice_{self.p.decoder}.onnx", threads)
        # The decoder and the voice it speaks in. They change together, so they are one value.
        self._live = _session(model_dir / f"decoder_{self.p.decoder}.onnx", threads), {}
        self._vocoder = StreamingVocoder(_session(model_dir / "vocoder.onnx", threads))
        self._seed = seed
        self._pitch: PitchShift | None = None
        self.slowest = 0.0      # seconds; measured by warm_up
        self.set_voice(np.zeros(256, np.float32))
        self.reset()

    @property
    def delay(self) -> float:
        """Worst-case seconds between a sound going in and coming out, before compute time."""
        p = self.p
        # Frames still unread when a content window completes, then the biggest gap between
        # what has been read and what the decoder has been able to produce.
        window_tail = (p.window - p.stride) * HOP + (FRAME - HOP)
        backlog = max(
            p.stride * (k + 1) - ((p.stride * k - LOOKAHEAD) // p.chunk) * p.chunk for k in range(1, 13)
        )
        return (window_tail + (backlog + self._vocoder.holdback) * HOP) / SAMPLE_RATE

    @property
    def pending(self) -> float:
        """Seconds of audio that went in and has not come out yet."""
        return (self._samples_in - self._samples_out) / SAMPLE_RATE

    def set_voice(self, embedding: np.ndarray, trained: Path | None = None) -> None:
        """Switch the target voice. Safe to call from another thread while converting.

        `trained` is a file made by `training.train`: a decoder that has learned this one voice.
        """
        path = self._model_dir / f"decoder_{self.p.decoder}.onnx"
        if trained is not None:
            with np.load(trained) as file:
                weights = {name: file[name] for name in file.files}
            voice = {name: weights.pop(name) for name in ("voice", "voice_keys", "voice_values")}
            self._live = _session(path, self._threads, weights), voice
        else:
            spk = np.asarray(embedding, np.float32).reshape(1, 256)
            names = [o.name for o in self._voice_graph.get_outputs()]
            voice = dict(zip(names, self._voice_graph.run(None, {"spk": spk})))
            self._live = (self._live[0] if self._weights is None else _session(path, self._threads)), voice
        self._weights = trained

    def set_pitch(self, semitones: float) -> None:
        """Make the converted voice higher or lower. 0 is the closest match to the sample."""
        self._pitch = PitchShift(semitones) if semitones else None

    def reset(self) -> None:
        p = self.p
        self._rng = np.random.default_rng(self._seed)
        self._samples = np.zeros(0, np.float32)
        self._frames = np.zeros((0, MELS), np.float32)
        self._last_content: np.ndarray | None = None
        self._att = np.zeros((6, 4, p.cache, 128), np.float32)
        self._cnn = np.zeros((6, 1, 256, 8), np.float32)
        self._content_offset = p.cache
        self._cond = np.zeros((0, 256), np.float32)
        self._reset_decoder()
        self._noise_tail: np.ndarray | None = None
        self._vocoder.reset()
        self._samples_in = 0
        self._samples_out = 0

    def _reset_decoder(self) -> None:
        self._k = np.zeros((4, 1, 2, 0, 64), np.float32)
        self._v = np.zeros((4, 1, 2, 0, 64), np.float32)
        self._decoder_offset = 0

    def warm_up(self) -> None:
        """Get past the slow first calls, then measure how long this computer needs at worst.

        Playback has to allow for the slowest conversion from the first word on.
        """
        noise = np.random.default_rng(0).standard_normal(2 * SAMPLE_RATE).astype(np.float32) * 0.05
        times = []
        for i in range(0, len(noise), HOP):
            began = time.perf_counter()
            self.process(noise[i : i + HOP])
            times.append(time.perf_counter() - began)
        self.slowest = max(times[len(times) // 3 :])
        self.reset()

    def process(self, samples: np.ndarray) -> np.ndarray:
        self._samples_in += len(samples)
        self._encode(np.asarray(samples, np.float32))
        mels = []
        need = self.p.chunk + LOOKAHEAD
        while len(self._cond) >= need:
            mels.append(self._decode(self._cond[:need]))
            self._cond = self._cond[self.p.chunk :]
        if not mels:
            return np.zeros(0, np.float32)
        mel = np.concatenate(mels, axis=2)
        pitch = self._pitch
        out = self._vocoder.push(pitch(mel) if pitch else mel)
        self._samples_out += len(out)
        return out

    def content_of(self, samples: np.ndarray) -> np.ndarray:
        """What is being said in a whole recording: one row per 10 ms, exactly as heard live."""
        self.reset()
        self._encode(np.asarray(samples, np.float32))
        content = self._cond
        self.reset()
        return content

    def _encode(self, samples: np.ndarray) -> None:
        p = self.p
        self._samples = np.concatenate([self._samples, samples])
        if len(self._samples) >= FRAME:
            new = fbank(self._samples)
            self._samples = self._samples[len(new) * HOP :]
            self._frames = np.concatenate([self._frames, new])
        while len(self._frames) >= p.window:
            if self._content_offset >= OFFSET_LIMIT:
                self._content_offset = max(p.cache, self._content_offset - OFFSET_LIMIT)
            content, self._att, self._cnn = self._content.run(
                None,
                {
                    "fbank": self._frames[None, : p.window],
                    "offset": np.array(self._content_offset, np.int64),
                    "att_cache": self._att,
                    "cnn_cache": self._cnn,
                },
            )
            content = content[0]
            self._content_offset += len(content)
            self._frames = self._frames[p.stride :]
            previous = content[:1] if self._last_content is None else self._last_content
            self._last_content = content[-1:]
            # Content features come every 40 ms; the decoder wants one every 10 ms.
            points = np.concatenate([previous, content])
            weights = (np.arange(1, 5, dtype=np.float32) / 4)[None, :, None]
            blended = points[:-1, None] * (1 - weights) + points[1:, None] * weights
            self._cond = np.concatenate([self._cond, blended.reshape(-1, 256).astype(np.float32)])

    def _decode(self, cond: np.ndarray) -> np.ndarray:
        p = self.p
        x = self._rng.standard_normal((1, len(cond), MELS), dtype=np.float32)
        if self._noise_tail is not None:
            x[:, :LOOKAHEAD] = self._noise_tail
        self._noise_tail = x[:, -LOOKAHEAD:].copy()
        if self._decoder_offset >= OFFSET_LIMIT:
            self._reset_decoder()
        times = np.linspace(1.0, 0.0, p.steps + 1, dtype=np.float32)
        decoder, voice = self._live
        feed = {
            "cond": np.ascontiguousarray(cond[None]),
            **voice,
            "offset": np.array(self._decoder_offset, np.int64),
            "k_cache": self._k,
            "v_cache": self._v,
        }
        for i in range(p.steps):
            velocity, k, v = decoder.run(None, {**feed, "x": x, "t": times[i : i + 1], "r": times[i + 1 : i + 2]})
            x = x - (times[i] - times[i + 1]) * velocity
        # The decoder looks back at most two chunks. The graphs return everything ever seen, so
        # trim here or the work per chunk grows for as long as someone keeps talking.
        self._k, self._v = k[:, :, :, -self._history :], v[:, :, :, -self._history :]
        self._decoder_offset += p.chunk
        return x[:, : p.chunk].transpose(0, 2, 1)


class SpeakerEncoder:
    """Turns a recording of someone's voice into the 256 numbers the engine needs."""

    def __init__(self, model_path: Path, threads: int = 4):
        self._session = _session(model_path, threads)

    def embed(self, samples: np.ndarray) -> np.ndarray:
        wave = np.asarray(samples, np.float32)[None] * np.float32(32768 / 32767)
        return self._session.run(None, {"wave": wave})[0].reshape(256).astype(np.float32)
