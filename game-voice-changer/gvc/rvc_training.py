"""Trains a graphics-card voice (see rvc.py) on one person's recordings.

The recipe is RVC v2's: start from a base model that has heard many speakers, let the synthesizer
rebuild short pieces of the person's own recordings from content and pitch, and let a second
network judge whether the result can be told from the real thing.
"""

from __future__ import annotations

import math
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Callable

import numpy as np
import torch
import torch.nn.functional as F

from . import rvc
from .dsp import resample

PIECE = 3.6             # seconds per training example; the network sees all of it as context
RATE, BETAS, DECAY = 1e-4, (0.8, 0.99), 0.999875
MEL_WEIGHT = 45.0
AVERAGE_STEPS = 250


def autocast(device: torch.device):
    """Half precision where the hardware likes it. bfloat16 needs no loss scaling."""
    if device.type == "cuda":
        good = torch.cuda.is_bf16_supported()
        return torch.autocast("cuda", torch.bfloat16, enabled=good)
    # On processors this only pays off with matrix instructions; elsewhere it is emulated and crawls.
    return torch.autocast("cpu", torch.bfloat16, enabled="amx_int8" in _processor_flags())


def _processor_flags() -> str:
    try:
        return Path("/proc/cpuinfo").read_text()
    except OSError:
        return ""


class Listener:
    """The two fixed networks that describe speech: what is said, and at which pitch."""

    def __init__(self, folder: Path, device: torch.device):
        self.device = device
        half = torch.float16 if device.type == "cuda" else torch.float32
        self.type = half
        self.content = rvc.ContentEncoder.load(folder / "content.bin").to(device, half)
        self.pitch = rvc.PitchTracker.load(folder / "pitch.pt").to(device, half)

    @torch.no_grad()
    def hear(self, speech16: np.ndarray) -> tuple[torch.Tensor, np.ndarray]:
        """16 kHz speech -> (content [frames, 768], pitch [frames]) at 100 frames per second."""
        x = torch.from_numpy(np.ascontiguousarray(speech16, np.float32)).to(self.device)
        frames = len(x) // 160
        content = self.content(x[None].to(self.type))[0].repeat_interleave(2, 0)
        content = torch.cat((content, content[-1:].expand(max(0, frames - len(content)), -1)))[:frames]
        return content.float(), self.pitch(x)[:frames].cpu().numpy()


@dataclass
class Material:
    """Training examples, padded to one length and kept on the training device."""

    wave: torch.Tensor          # [pieces, samples]
    content: torch.Tensor       # [pieces, frames, 768]
    pitch: torch.Tensor         # [pieces, frames]
    frames: torch.Tensor        # [pieces]
    usual_pitch: float          # Hz, the person's median


def prepare(speech48: np.ndarray, listener: Listener, progress: Callable[[float], None] = lambda _: None) -> Material:
    size = int(PIECE * rvc.RATE) // rvc.HOP * rvc.HOP
    pieces = [speech48[i : i + size] for i in range(0, len(speech48), size)]
    pieces = [p for p in pieces if len(p) >= 2 * rvc.SEGMENT * rvc.HOP]
    # Rumble below the voice wastes the model's effort.
    def clean(x):
        bins = np.fft.rfft(x)
        hz = np.arange(len(bins)) * rvc.RATE / len(x)
        x = np.fft.irfft(bins * np.clip((hz - 30) / 30, 0, 1), len(x))
        return (x * (0.675 / max(np.abs(x).max(), 1e-4) + 0.25)).astype(np.float32)

    pieces = [clean(p) for p in pieces]
    pieces += [np.zeros(size, np.float32)] * max(1, len(pieces) // 60)      # silence has to be learned, too
    frames = max(len(p) for p in pieces) // rvc.HOP
    count, device = len(pieces), listener.device
    wave = torch.zeros(count, frames * rvc.HOP)
    content, pitch = torch.zeros(count, frames, 768), torch.zeros(count, frames)
    lengths, voiced = [], []
    for i, piece in enumerate(pieces):
        said, melody = listener.hear(resample(piece, rvc.RATE, 16000))
        n = min(len(said), len(piece) // rvc.HOP)
        voiced.append(melody[melody > 0])
        wave[i, : n * rvc.HOP] = torch.from_numpy(piece[: n * rvc.HOP])
        content[i, :n], pitch[i, :n] = said[:n].cpu(), torch.from_numpy(rvc.fill_gaps(melody[:n]))
        lengths.append(n)
        progress((i + 1) / count)
    usual = float(np.median(np.concatenate(voiced)))
    return Material(wave.to(device), content.to(device), pitch.to(device), torch.tensor(lengths, device=device), usual)


class Paused(Exception):
    """Training was asked to make room. It continues from its checkpoint."""


def fit(folder: Path, material: Material, steps: int, batch: int, checkpoint: Path | None = None,
        stop: Callable[[], bool] | None = None,
        each_step: Callable[[int, rvc.Synthesizer], bool] = lambda *_: False, seed: int = 0) -> rvc.Synthesizer:
    """Train and return the synthesizer. `each_step` may return True to ask for a checkpoint."""
    device = material.wave.device
    torch.manual_seed(seed)
    voice = rvc.Synthesizer().load_base(folder / "voice_base.pth").to(device).train()
    judge = rvc.Discriminator().load_base(folder / "judge_base.pth").to(device).train()
    spectra = rvc.Spectra().to(device)
    optimizers = [torch.optim.AdamW(net.parameters(), RATE, BETAS, 1e-9, fused=device.type == "cuda") for net in (voice, judge)]
    # The two networks push each other back and forth, so any single step can be a bad one. The
    # average over the last few hundred steps is steadier; that is what is judged and kept.
    steady = rvc.Synthesizer().to(device).eval().requires_grad_(False)
    steady.load_state_dict(voice.state_dict())
    first, count = 1, len(material.wave)
    if checkpoint and checkpoint.exists():
        saved = torch.load(checkpoint, map_location=device, weights_only=True)
        if saved["steps"] == steps:
            for part, state in zip((voice, judge, *optimizers, steady), saved["states"]):
                part.load_state_dict(state)
            first = saved["step"] + 1
        del saved
    if device.type == "cuda":
        torch.backends.cudnn.benchmark = True
    generator = np.random.default_rng(seed + first)
    waiting: list[int] = []
    for step in range(first, steps + 1):
        while len(waiting) < batch:
            waiting += generator.permutation(count).tolist()
        pick, waiting = torch.tensor(waiting[:batch], device=device), waiting[batch:]
        rate = RATE * DECAY ** ((step * batch) // count)
        for optimizer in optimizers:
            optimizer.param_groups[0]["lr"] = rate
        wave, frames = material.wave[pick], material.frames[pick]
        spectrum = spectra.spectrum(wave)
        with autocast(device):
            made, start, hidden = voice(material.content[pick], material.pitch[pick], spectrum, frames)
        made = made.float()
        index = start[:, None] * rvc.HOP + torch.arange(rvc.SEGMENT * rvc.HOP, device=device)[None]
        real = wave.gather(1, index)[:, None]

        with autocast(device):
            truth, guess = judge(real), judge(made.detach())
        loss = rvc.judge_loss(truth, guess)
        optimizers[1].zero_grad(set_to_none=True)
        loss.backward()
        optimizers[1].step()

        judge.requires_grad_(False)
        with autocast(device):
            with torch.no_grad():
                truth = judge(real)
            guess = judge(made)
        fooled, alike = rvc.voice_losses(truth, guess)
        places = start[:, None] + torch.arange(rvc.SEGMENT, device=device)[None]
        wanted = spectra.mel(spectrum).gather(2, places[:, None].expand(-1, 128, -1))
        sound = F.l1_loss(spectra.mel(spectra.spectrum(made[:, 0])), wanted)
        loss = fooled + alike + MEL_WEIGHT * sound + rvc.hidden_loss(hidden)
        optimizers[0].zero_grad(set_to_none=True)
        loss.backward()
        optimizers[0].step()
        judge.requires_grad_(True)
        if not math.isfinite(loss.item()):
            raise RuntimeError(f"training diverged at step {step}")
        fit.losses = {"sound": sound.item(), "alike": alike.item(), "fooled": fooled.item()}
        with torch.no_grad():
            follow = max(1 / AVERAGE_STEPS, 1 / step)
            torch._foreach_lerp_(list(steady.parameters()), list(voice.parameters()), follow)
        everything = (voice, judge, *optimizers, steady)
        if each_step(step, steady) and checkpoint:
            save_checkpoint(checkpoint, steps, step, everything)
        if stop and stop():
            save_checkpoint(checkpoint, steps, step, everything)
            raise Paused
    return steady


def save_checkpoint(path: Path, steps: int, step: int, parts) -> None:
    temporary = path.with_name(path.name + ".tmp")
    torch.save({"steps": steps, "step": step, "states": [part.state_dict() for part in parts]}, temporary)
    temporary.replace(path)
