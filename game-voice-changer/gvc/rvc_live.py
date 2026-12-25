"""Speaks in a graphics-card voice in real time.

`StudioEngine` offers the same calls as engine.VoiceEngine, so the live path in live.py treats both
alike. Every block it looks at the last two seconds of speech, converts them, and keeps only the
newest part, joined to the previous one where the two waves line up.
"""

from __future__ import annotations

import time
from collections import deque
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import torch
from torch.nn.utils import parametrize

from . import rvc
from .rvc_training import Listener

IN_RATE = 16000
FRAME = 160                     # one frame = 10 ms of input
CONTEXT = 200                   # frames of past speech the networks see


@dataclass(frozen=True)
class Preset:
    block: int                  # frames converted at a time
    ahead: int                  # frames of the future each block may look at


PRESETS = {"fast": Preset(10, 4), "balanced": Preset(16, 8), "quality": Preset(24, 12)}
WHOLE_SECONDS = Preset(100, 24)     # for judging a voice on a machine without a card
PULL = 0.5                      # how far to move each sound towards how the person says it
POOL = 24000                    # remembered sounds at most (8 minutes)


def pull(said: torch.Tensor, pool: torch.Tensor, share: float = PULL) -> torch.Tensor:
    """Move each sound part of the way to the most similar sounds in the person's recordings.

    This removes what is left of the user's own way of speaking (RVC's "retrieval").
    """
    if share == 0 or len(pool) < 8:
        return said
    apart, which = torch.cdist(said.float(), pool.float()).topk(8, largest=False)
    weight = apart.clamp(min=1e-4) ** -2
    weight = weight / weight.sum(1, keepdim=True)
    near = (pool[which].float() * weight[..., None]).sum(1)
    return ((1 - share) * said + share * near).to(said.dtype)


class Joiner:
    """Joins consecutive pieces of sound without clicks."""

    def __init__(self, rate: int, fade: float = 0.03, search: float = 0.008):
        self.fade, self.search = round(rate * fade), round(rate * search)
        self._in = (0.5 - 0.5 * np.cos(np.pi * (np.arange(self.fade) + 0.5) / self.fade)).astype(np.float32)
        self.tail: np.ndarray | None = None

    @property
    def extra(self) -> int:
        """Samples needed beyond the ones that are returned."""
        return self.fade + self.search

    def join(self, sound: np.ndarray, count: int) -> np.ndarray:
        """`sound` holds at least `count + extra` samples; returns `count`."""
        shift = 0
        if self.tail is not None:
            area = sound[: self.fade + self.search]
            match = np.correlate(area, self.tail, "valid")
            energy = np.convolve(area**2, np.ones(self.fade, np.float32), "valid")
            shift = int(np.argmax(match / np.sqrt(energy + 1e-6)))
            sound = sound[shift:].copy()
            sound[: self.fade] = self.tail * (1 - self._in) + sound[: self.fade] * self._in
        self.tail = sound[count : count + self.fade].copy()
        return sound[:count]


class PitchHabit:
    """How high the user usually speaks, to know how far to move their voice.

    The middle of everything heard so far, starting from a guess: what was learned last time, or a
    typical man. The guess keeps the first syllables, a poor guide, from throwing the voice off.
    """

    TYPICAL = 125.0

    def __init__(self, usual: float = 0.0):
        self.usual = usual or self.TYPICAL
        self._heard: deque[float] = deque([self.usual] * (400 if usual else 80), maxlen=3000)

    def hear(self, pitch: np.ndarray) -> float:
        self._heard.extend(pitch[pitch > 0].tolist())
        self.usual = float(np.median(self._heard))
        return self.usual


class StudioEngine:
    """Streaming converter for one graphics-card voice."""

    rate = rvc.RATE

    def __init__(self, listener: Listener, preset: str = "balanced"):
        self.preset_name, self.p = preset, PRESETS[preset]
        self.device, self._listener, self._type = listener.device, listener, listener.type
        self._net: rvc.Synthesizer | None = None
        self._target = 200.0
        self._pool = torch.zeros(0, 768)
        self._semitones = 0.0
        self.habit = PitchHabit()
        self.slowest = 0.0
        self.reset()

    # -- the same calls as VoiceEngine ----------------------------------------------------

    @property
    def delay(self) -> float:
        return self.p.block / 100 + self.lag / self.rate

    @property
    def pending(self) -> float:
        return self._taken / IN_RATE - self._given / self.rate

    def set_pitch(self, semitones: float) -> None:
        self._semitones = semitones

    def set_voice(self, path: Path) -> None:
        """Load a voice made by `voice_file`. Safe while converting."""
        self.use(torch.load(path, map_location="cpu", weights_only=True))

    def use(self, saved: dict) -> None:
        net = rvc.Synthesizer(training_parts=False, speakers=1)
        net.load_state_dict(saved["weights"])
        for part in net.modules():      # work out the weights once, not for every block
            if parametrize.is_parametrized(part):
                parametrize.remove_parametrizations(part, "weight")
        net.to(self.device, self._type).eval()
        self._net, self._target = net, float(saved["usual_pitch"])
        self._pool = saved["sounds"].to(self.device, self._type)

    @property
    def lag(self) -> int:
        """How many samples the converted sound trails the original by."""
        return (self.p.ahead + self._extra_frames) * rvc.HOP

    @property
    def _extra_frames(self) -> int:
        return -(-self._joiner.extra // rvc.HOP)

    def reset(self) -> None:
        self._speech = np.zeros((CONTEXT + self.p.block + self.p.ahead) * FRAME, np.float32)
        self._waiting = np.zeros(0, np.float32)
        self._joiner = Joiner(self.rate)
        self._taken, self._given = 0, -self.lag     # the first samples belong to the time before the start

    def warm_up(self) -> None:
        net = self._net
        if net is None:
            self._net = rvc.Synthesizer(training_parts=False, speakers=1).to(self.device, self._type).eval()
        noise = np.random.default_rng(0).standard_normal(self.p.block * FRAME * 12).astype(np.float32) * 0.05
        times = []
        for part in np.split(noise, 12):
            began = time.perf_counter()
            self.process(part)
            times.append(time.perf_counter() - began)
        self.slowest = max(times[4:])
        self._net = net
        self.habit = PitchHabit(self.habit.usual)
        self.reset()

    def process(self, samples: np.ndarray) -> np.ndarray:
        self._taken += len(samples)
        self._waiting = np.concatenate([self._waiting, np.asarray(samples, np.float32)])
        size, out = self.p.block * FRAME, []
        while len(self._waiting) >= size:
            self._speech = np.concatenate([self._speech[size:], self._waiting[:size]])
            self._waiting = self._waiting[size:]
            out.append(self._convert())
        out = np.concatenate(out) if out else np.zeros(0, np.float32)
        self._given += len(out)
        return out

    # -- one block ------------------------------------------------------------------------

    def _convert(self) -> np.ndarray:
        # The window ends with `ahead` frames the listener may already hear but that are not
        # spoken yet, except for the few the joiner needs.
        extra = self._extra_frames
        first = CONTEXT - extra
        with torch.inference_mode():
            content, pitch = self._listener.hear(self._speech)
            usual = self.habit.hear(pitch[-self.p.block - self.p.ahead : -self.p.ahead])
            content = pull(content[::2], self._pool).repeat_interleave(2, 0)[: len(content)]
            pitch = rvc.fill_gaps(pitch) * (self._target / usual * 2 ** (self._semitones / 12))
            sound = self._net.speak(
                content[None].to(self._type), torch.from_numpy(pitch.astype(np.float32))[None].to(self.device),
                first, self.p.block + extra)
            sound = sound[0].float().cpu().numpy()
        return self._joiner.join(sound, self.p.block * rvc.HOP)


def sounds_of(material) -> torch.Tensor:
    """The person's own sounds, for `pull`."""
    sounds = torch.cat([c[:n:2] for c, n in zip(material.content, material.frames.tolist())])
    if len(sounds) > POOL:
        sounds = sounds[torch.randperm(len(sounds), generator=torch.Generator().manual_seed(0))[:POOL].to(sounds.device)]
    return sounds.half().cpu()


def voice_file(voice: rvc.Synthesizer, usual_pitch: float, sounds: torch.Tensor) -> dict:
    """What speaking needs, in half precision (60 to 100 MB). Save with torch.save."""
    weights = {}
    for name, value in voice.state_dict().items():
        if not name.startswith("enc_q."):
            weights[name] = (value[:1] if name == "emb_g.weight" else value).half().cpu().clone()
    return {"weights": weights, "usual_pitch": usual_pitch, "sounds": sounds}
