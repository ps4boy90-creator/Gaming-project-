"""The voice library: built-in voices plus the ones the user adds from a recording."""

from __future__ import annotations

import hashlib
import json
import re
import shutil
import urllib.request
import uuid
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

import numpy as np

from . import paths
from .dsp import resample
from .engine import SAMPLE_RATE, SpeakerEncoder

MIN_SECONDS = 3.0
MAX_SECONDS = 25.0             # used for the first impression of a voice
LEAST_TRAINING_SECONDS = 30.0   # gains grow with length: small at 30 s, clear from 60 s, best from 5 min
TRAINING_SECONDS = 15 * 60     # used for training, at most
STORED_RATE = 48000            # recordings are kept in full quality; graphics-card voices use all of it
PIECE_SECONDS = 8.0            # how finely a recording is checked for other people
SAME_PERSON = 0.5              # likeness of two pieces: one person gives 0.7 to 0.9, two people 0.1 to 0.3
AUDIO_TYPES = ("wav", "mp3", "m4a", "aac", "ogg", "opus", "flac", "wma", "mp4", "mov", "webm", "mkv")

ENCODER_URL = (
    "https://huggingface.co/moonbox-dev/MeanVC2-ONNX/resolve/efb0d9bcca3c96511e7a120d2f0f10d73d479610/int8/speaker.onnx"
)
ENCODER_SHA256 = "24764e4095c917db72078cf8490947a0d623a61e078b72dbfb8efbc8d76f2b46"
ENCODER_BYTES = 352627179


class VoiceError(Exception):
    """A problem worth showing to the user as-is."""


@dataclass
class Voice:
    id: str
    name: str
    note: str
    embedding: np.ndarray
    sample: Path
    builtin: bool

    @property
    def folder(self) -> Path:
        return self.sample.parent

    @property
    def speech(self) -> Path:
        """Everything the person said in the uploaded recordings; training learns from it."""
        return self.folder / "speech.flac"

    @property
    def studio(self) -> Path | None:
        """The voice as trained on the graphics card, if it has been."""
        path = self.folder / "studio.pt"
        return path if not self.builtin and path.exists() else None

    def trained(self, decoder: str) -> Path | None:
        """Weights learned for this voice, for one of the two decoders ("fast" or "quality")."""
        path = self.folder / f"trained_{decoder}.npz"
        return path if not self.builtin and path.exists() else None

    @property
    def training(self) -> dict:
        """How training this voice is going: see training.Status. Empty if it has not started."""
        try:
            return json.loads((self.folder / "training.json").read_text("utf-8"))
        except (OSError, ValueError):
            return {}

    @property
    def seconds(self) -> float:
        """How much talking of this person the app has."""
        import soundfile as sf

        try:
            return sf.info(str(self.speech)).duration
        except (OSError, RuntimeError):
            return 0.0

    @property
    def wants_training(self) -> bool:
        from . import gpu

        if self.builtin or self.seconds < LEAST_TRAINING_SECONDS:
            return False
        status = self.training
        # Once the graphics card is set up, voices trained without it get a second, better training.
        return status.get("state") not in ("done", "failed") or (gpu.ready() and not status.get("on_card"))


def _read(folder: Path, builtin: bool) -> Voice:
    info = json.loads((folder / "voice.json").read_text("utf-8"))
    embedding = np.asarray(info["embedding"], np.float32)
    if embedding.shape != (256,):
        raise ValueError(f"{folder}: bad embedding")
    return Voice(folder.name, info["name"], info.get("note", ""), embedding, folder / info["sample"], builtin)


def load_all() -> list[Voice]:
    voices = []
    for root, builtin in ((user_dir(), False), (paths.presets_dir(), True)):
        for folder in sorted(p for p in root.glob("*") if (p / "voice.json").exists()):
            try:
                voices.append(_read(folder, builtin))
            except (OSError, ValueError, KeyError):
                continue    # one damaged folder must not hide the rest
    return voices


def user_dir() -> Path:
    folder = paths.data_dir() / "voices"
    folder.mkdir(exist_ok=True)
    return folder


# -- reading recordings ---------------------------------------------------------------------


def read_audio(path: Path, wanted_rate: int = SAMPLE_RATE) -> np.ndarray:
    """Any common audio or video file -> mono sound."""
    import av

    try:
        with av.open(str(path)) as container:
            if not container.streams.audio:
                raise VoiceError("That file has no sound in it.")
            rate = container.streams.audio[0].codec_context.sample_rate
            resampler = av.AudioResampler(format="flt", layout="mono", rate=rate)
            parts, total = [], 0
            for frame in container.decode(audio=0):
                for piece in resampler.resample(frame):
                    parts.append(piece.to_ndarray().reshape(-1))
                    total += len(parts[-1])
                if total > rate * 2 * TRAINING_SECONDS:
                    break
    except av.FFmpegError as error:
        raise VoiceError("That file could not be read as audio. Try an MP3, WAV or M4A.") from error
    if not parts:
        raise VoiceError("That file has no sound in it.")
    return resample(np.concatenate(parts).astype(np.float32), rate, wanted_rate)


def pick_speech(audio: np.ndarray, limit: float = MAX_SECONDS, least: float = MIN_SECONDS,
                rate: int = SAMPLE_RATE) -> np.ndarray:
    """Keep the parts with talking (up to `limit` seconds), at a standard level."""
    block = rate // 50
    count = len(audio) // block
    if count == 0:
        raise VoiceError("That recording is too short.")
    blocks = audio[: count * block].reshape(count, block)
    level = 10 * np.log10(np.mean(blocks.astype(np.float64) ** 2, axis=1) + 1e-12)
    loud = np.percentile(level, 95)
    if loud < -65:
        raise VoiceError("That recording is silent or far too quiet.")
    speech = level > max(loud - 30, -60)
    # Keep 200 ms around speech so words are not chopped.
    keep = np.convolve(speech, np.ones(21), mode="same") > 0
    seconds = speech.sum() * block / rate
    if seconds < least:
        raise VoiceError(
            f"Only {seconds:.1f} seconds of talking found. Use at least {MIN_SECONDS:.0f} seconds; "
            f"with {LEAST_TRAINING_SECONDS:.0f} seconds or more the app can train on the voice."
        )
    picked = blocks[keep].reshape(-1)[: int(limit * rate)]
    rms = np.sqrt(np.mean(picked.astype(np.float64) ** 2))
    return np.clip(picked * (10 ** (-23 / 20) / rms), -1, 1).astype(np.float32)


# -- speaker encoder ------------------------------------------------------------------------


def encoder_path() -> Path:
    bundled = paths.models_dir() / "speaker.onnx"
    return bundled if bundled.exists() else paths.data_dir() / "speaker.onnx"


def encoder_ready() -> bool:
    path = encoder_path()
    return path.exists() and path.stat().st_size == ENCODER_BYTES


def download_encoder(progress: Callable[[float], None] = lambda _: None) -> None:
    """Fetch the 353 MB voice-analysis model (once). Resumes, and checks the file's hash."""
    path = paths.data_dir() / "speaker.onnx"
    part = path.with_suffix(".part")
    have = part.stat().st_size if part.exists() else 0
    if have > ENCODER_BYTES:
        part.unlink()
        have = 0
    if have < ENCODER_BYTES:
        if shutil.disk_usage(path.parent).free < ENCODER_BYTES - have + 100_000_000:
            raise VoiceError("Not enough free disk space. Adding voices needs about 450 MB.")
        request = urllib.request.Request(ENCODER_URL, headers={"User-Agent": "voice-changer"})
        if have:
            request.add_header("Range", f"bytes={have}-")
        try:
            with urllib.request.urlopen(request, timeout=30) as source:
                if have and source.status != 206:
                    have = 0
                with open(part, "ab" if have else "wb") as target:
                    while chunk := source.read(1 << 18):
                        target.write(chunk)
                        have += len(chunk)
                        progress(min(1.0, have / ENCODER_BYTES))
        except OSError as error:
            raise VoiceError("The download was interrupted. Try again and it continues where it stopped.") from error
    digest = hashlib.sha256()
    with open(part, "rb") as file:
        while chunk := file.read(1 << 20):
            digest.update(chunk)
    if digest.hexdigest() != ENCODER_SHA256:
        part.unlink()
        raise VoiceError("The download was damaged. Please try again.")
    part.replace(path)


# -- adding and removing --------------------------------------------------------------------


def write_sound(path: Path, sound: np.ndarray, rate: int, **kind) -> None:
    """Save sound in small blocks. The Vorbis encoder puts each block on the stack, and on Windows a
    few seconds at 48 kHz are enough to overflow it, which ends the program on the spot."""
    import soundfile as sf

    with sf.SoundFile(path, "w", rate, 1, **kind) as file:
        for i in range(0, len(sound), 4096):
            file.write(sound[i : i + 4096])


def write_voice(folder: Path, name: str, note: str, embedding: np.ndarray, speech: np.ndarray,
                rate: int = SAMPLE_RATE) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    write_sound(folder / "sample.ogg", speech[: 12 * rate], rate, format="OGG", subtype="VORBIS")
    info = {"name": name, "note": note, "sample": "sample.ogg", "embedding": [round(float(v), 6) for v in embedding]}
    (folder / "voice.json").write_text(json.dumps(info, ensure_ascii=False), "utf-8")


def one_person(speech: np.ndarray, encoder: SpeakerEncoder, rate: int = SAMPLE_RATE) -> tuple[np.ndarray, np.ndarray]:
    """Keep only the person who talks most. Returns (their speech, their embedding).

    Recordings often contain somebody else: a friend who answers, a video's intro. Averaging two
    people gives a voice that is neither, and training on them does the same more thoroughly.
    """
    count = max(1, len(speech) // int(PIECE_SECONDS * rate))
    pieces = np.array_split(speech, count)
    embeddings = np.stack([encoder.embed(resample(piece, rate, SAMPLE_RATE)) for piece in pieces])
    unit = embeddings / np.linalg.norm(embeddings, axis=1, keepdims=True)
    alike = unit @ unit.T
    # The person who talks most has the most pieces that sound like each other.
    center = int(np.argmax((alike > SAME_PERSON).sum(axis=1) + alike.mean(axis=1)))
    same = alike[center] > SAME_PERSON
    return np.concatenate([p for p, keep in zip(pieces, same) if keep]), embeddings[same].mean(axis=0)


def add_voice(sources: list[Path], name: str) -> Voice:
    """Create a voice from one or more recordings of the same person."""
    speech = _speech_in(sources)
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")[:24] or "voice"
    folder = user_dir() / f"{slug}-{uuid.uuid4().hex[:6]}"
    return _learn(folder, name, speech)


def add_recordings(voice: Voice, sources: list[Path]) -> Voice:
    """Give a voice more to learn from. It starts training afresh."""
    import soundfile as sf

    known, rate = sf.read(voice.speech if voice.speech.exists() else voice.sample, dtype="float32")
    speech = np.concatenate([resample(known, rate, STORED_RATE), _speech_in(sources)])[: int(TRAINING_SECONDS * STORED_RATE)]
    for file in voice.folder.iterdir():
        file.unlink()
    return _learn(voice.folder, voice.name, speech)


def _speech_in(sources: list[Path]) -> np.ndarray:
    sound = np.concatenate([read_audio(source, STORED_RATE) for source in sources])
    return pick_speech(sound, TRAINING_SECONDS, rate=STORED_RATE)


def _learn(folder: Path, name: str, speech: np.ndarray) -> Voice:
    total = len(speech) / STORED_RATE
    speech, embedding = one_person(speech, SpeakerEncoder(encoder_path()), STORED_RATE)
    others = total - len(speech) / STORED_RATE
    note = f"Left out {others:.0f} s of other voices" if others > 1 else "Your upload"
    write_voice(folder, name, note, embedding, speech, STORED_RATE)
    write_sound(folder / "speech.flac", speech, STORED_RATE)
    return _read(folder, False)


def remove_voice(voice: Voice) -> None:
    if voice.builtin:
        raise ValueError("built-in voices cannot be removed")
    shutil.rmtree(user_dir() / voice.id)
