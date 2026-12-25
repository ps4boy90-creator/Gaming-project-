"""Graphics-card voices. Everything here runs on the processor, without the big base models."""

import hashlib
import io
import json
import os
import zipfile

import numpy as np
import pytest
import torch

from gvc import gpu, paths, rvc, rvc_live, rvc_training
from gvc.live import Controls, Converter
from gvc.rvc_live import Joiner, PitchHabit, StudioEngine
from gvc.voices import VoiceError


class Ear:
    """Stands in for the content and pitch networks."""

    device, type = torch.device("cpu"), torch.float32

    def hear(self, speech):
        frames = len(speech) // 160
        return torch.zeros(frames, 768), np.full(frames, 120.0, np.float32)


class EchoVoice:
    """Stands in for a trained voice: says exactly what went in."""

    def __init__(self, engine):
        self.engine = engine

    def speak(self, content, pitch, skip, frames):
        self.pitch = pitch
        speech = torch.from_numpy(self.engine._speech)[None, None]
        loud = torch.nn.functional.interpolate(speech, scale_factor=3, mode="linear")[0]
        return loud[:, skip * 480 : (skip + frames) * 480]


@pytest.fixture(params=list(rvc_live.PRESETS))
def engine(request):
    e = StudioEngine(Ear(), request.param)
    e._net = EchoVoice(e)
    return e


def test_joiner_continues_a_wave_without_a_jump():
    t = np.arange(48000) / 48000
    wave = lambda offset: np.sin(2 * np.pi * 180 * (t + offset)).astype(np.float32) * 0.5
    joiner, size = Joiner(48000), 4800
    pieces = [joiner.join(wave(offset)[: size + joiner.extra], size) for offset in (0, 0.0013, 0.0041, 0.0022)]
    assert all(len(p) == size for p in pieces)
    steps = np.abs(np.diff(np.concatenate(pieces)))
    assert steps.max() < 1.3 * np.abs(np.diff(wave(0))).max()


def test_studio_engine_is_on_time(engine):
    """What comes out is what went in, exactly `lag` later, and `delay` tells the truth."""
    speech = np.random.default_rng(0).standard_normal(16000 * 3).astype(np.float32)
    speech = np.convolve(speech, np.ones(40) / 40, "same") * 0.5
    out, worst = [], 0.0
    for i in range(0, len(speech), 160):
        worst = max(worst, engine.pending + 0.01)
        out.append(engine.process(speech[i : i + 160]))
    out = np.concatenate(out)[engine.lag :][::3]
    n = min(len(out), len(speech))
    shifts = {s: np.corrcoef(np.roll(out, s)[1000 : n - 1000], speech[1000 : n - 1000])[0, 1] for s in range(-200, 201, 10)}
    assert abs(max(shifts, key=shifts.get)) <= 130       # the joiner may slide a piece by 8 ms
    assert engine.delay - 0.02 <= worst <= engine.delay + 0.011


def test_live_path_works_with_48_khz_voices(engine):
    engine.slowest = 0.0
    converter = Converter(engine, Controls(threshold_db=-60), 48000)
    rng, total = np.random.default_rng(0), 0
    for i in range(300):
        audio, rate, wait = converter.feed(rng.standard_normal(480).astype(np.float32) * 0.1)
        assert not len(audio) or (rate == 48000 and wait < converter.delay)
        total += len(audio)
    assert 2.0 < total / 48000 < 3.0


def test_pitch_moves_to_the_target_voice(engine):
    engine._target = 210.0
    engine.habit = PitchHabit(120.0)
    engine.process(np.ones(16000 * 2, np.float32) * 0.1)
    assert engine._net.pitch[0, -20].item() == pytest.approx(210, abs=2)
    engine.set_pitch(12)
    engine.process(np.ones(16000, np.float32) * 0.1)
    assert engine._net.pitch[0, -20].item() == pytest.approx(420, abs=4)


def test_pitch_habit_learns_without_jumping():
    habit = PitchHabit()
    assert habit.hear(np.zeros(50)) == habit.TYPICAL                # nothing heard yet
    assert abs(habit.hear(np.full(12, 60.0)) - habit.TYPICAL) < 10  # one odd syllable changes little
    assert habit.hear(np.full(300, 95.0)) == pytest.approx(95, abs=2)
    assert habit.hear(np.full(60, 250.0)) == pytest.approx(95, abs=2)       # a shout does not change the voice
    assert PitchHabit(101.0).hear(np.zeros(5)) == 101.0             # remembered from last time


def test_voice_file_keeps_only_what_speaking_needs():
    torch.manual_seed(0)
    trained = rvc.Synthesizer().eval()
    saved = rvc_live.voice_file(trained, 200.0, torch.zeros(0, 768))
    assert not any(name.startswith("enc_q") for name in saved["weights"])
    engine = StudioEngine(Ear(), "balanced")
    engine.use(saved)
    content, pitch = torch.randn(1, 60, 768), torch.full((1, 60), 200.0)
    torch.manual_seed(1)
    a = trained.speak(content, pitch, 20, 30)
    torch.manual_seed(1)
    b = engine._net.speak(content, pitch, 20, 30)
    assert a.shape == (1, 30 * 480) and torch.allclose(a, b, atol=0.02)


def test_pull_moves_towards_the_nearest_sounds():
    pool = torch.zeros(20, 768)
    pool[:10, 0], pool[10:, 1] = 1.0, 1.0
    said = torch.zeros(1, 768)
    said[0, 0] = 0.6
    moved = rvc_live.pull(said, pool, 0.5)
    assert moved[0, 0] == pytest.approx(0.8, abs=0.01) and moved[0, 1] == pytest.approx(0, abs=0.01)
    assert torch.equal(rvc_live.pull(said, pool, 0), said)


def test_training_step_runs_pauses_and_resumes(tmp_path, monkeypatch):
    monkeypatch.setattr(rvc.Synthesizer, "load_base", lambda self, path: self)
    monkeypatch.setattr(rvc.Discriminator, "load_base", lambda self, path: self)
    monkeypatch.setattr(rvc, "SEGMENT", 8)
    frames = torch.tensor([24, 20])
    rng = torch.Generator().manual_seed(0)
    material = rvc_training.Material(
        torch.randn(2, 24 * 480, generator=rng) * 0.05, torch.randn(2, 24, 768, generator=rng),
        torch.full((2, 24), 200.0), frames, 200.0)
    seen, checkpoint = [], tmp_path / "c.pt"
    count = lambda step, net: (seen.append(step), False)[1]
    with pytest.raises(rvc_training.Paused):
        rvc_training.fit(tmp_path, material, 3, 2, checkpoint, lambda: len(seen) == 2, count)
    assert seen == [1, 2] and checkpoint.exists()
    voice = rvc_training.fit(tmp_path, material, 3, 2, checkpoint, lambda: False, count)
    assert seen == [1, 2, 3] and not voice.training


# -- finding and setting up the card --------------------------------------------------------


@pytest.mark.parametrize("line,name,problem", [
    ("NVIDIA GeForce RTX 4080, 16376, 591.44", "RTX 4080", ""),
    ("NVIDIA GeForce RTX 4080, 16376, 551.23", "RTX 4080", "Update your NVIDIA driver"),
    ("NVIDIA GeForce GTX 1050, 4096, 591.44", "GTX 1050", "too little memory"),
])
def test_card(monkeypatch, line, name, problem):
    class Done:
        stdout = "NVIDIA GeForce GT 710, 2048, 591.44\n" + line + "\n"

    monkeypatch.setattr(gpu.shutil, "which", lambda name: "nvidia-smi")
    monkeypatch.setattr(gpu.subprocess, "run", lambda *a, **k: Done)
    gpu.card.cache_clear()
    card = gpu.card()
    gpu.card.cache_clear()
    assert card.name == name and (problem in card.problem if problem else not card.problem)


def test_pack_list_is_complete():
    plan = gpu._plan()
    assert {item["name"] for item in plan["models"]} == {"content.bin", "pitch.pt", "voice_base.pth", "judge_base.pth"}
    for item in plan["models"] + plan["packages"]:
        assert item["url"].startswith("https://") and len(item["sha256"]) == 64 and item["bytes"] > 0
    assert 2e9 < gpu.download_bytes() < 4e9


def test_install_downloads_checks_and_unpacks(monkeypatch):
    def wheel(files):
        data = io.BytesIO()
        with zipfile.ZipFile(data, "w") as z:
            for name, text in files.items():
                z.writestr(name, text)
        return data.getvalue()

    served = {
        "m": b"model" * 1000,
        "torch": wheel({"torch/__init__.py": "x = 1"}),
        "nvidia": wheel({"nvidia-1.data/purelib/nvidia/bin/a.dll": "dll"}),
    }
    item = lambda key, name: {"name": name, "url": f"https://x/{key}", "bytes": len(served[key]),
                              "sha256": hashlib.sha256(served[key]).hexdigest()}
    plan = {"version": 7, "models": [item("m", "content.bin")], "packages": [item("torch", "t.whl"), item("nvidia", "n.whl")]}
    monkeypatch.setattr(gpu, "_plan", lambda: plan)
    monkeypatch.setattr(gpu, "UNPACKED_BYTES", 1000)
    asked = []

    def urlopen(request, timeout):
        start = int((request.get_header("Range") or "bytes=0-")[6:-1])
        asked.append((request.full_url, start))
        response = io.BytesIO(served[request.full_url.rsplit("/", 1)[1]][start:])
        response.status = 206 if start else 200
        return response

    monkeypatch.setattr(gpu.urllib.request, "urlopen", urlopen)
    gpu.models().mkdir(parents=True)
    (gpu.models() / "content.bin.part").write_bytes(served["m"][:100])      # an interrupted earlier attempt
    seen = []
    assert not gpu.ready()
    gpu.install(seen.append)
    assert asked[0] == ("https://x/m", 100) and gpu.ready()
    assert (gpu.models() / "content.bin").read_bytes() == served["m"]
    assert (gpu.folder() / "library" / "torch" / "__init__.py").exists()
    assert (gpu.folder() / "library" / "nvidia" / "bin" / "a.dll").exists()
    assert not (gpu.folder() / "downloads").exists() and seen[-1] == pytest.approx(1.0) and seen == sorted(seen)

    plan["version"] = 8
    plan["models"][0]["sha256"] = "0" * 64
    (gpu.models() / "content.bin").unlink()
    with pytest.raises(VoiceError, match="damaged"):
        gpu.install()
    assert not gpu.ready()


def test_voices_are_trained_again_once_the_card_is_ready(tmp_path, monkeypatch):
    from gvc import voices

    voice = voices.Voice("x", "X", "", np.zeros(256, np.float32), tmp_path / "sample.ogg", False)
    monkeypatch.setattr(voices.Voice, "seconds", 60.0)
    (tmp_path / "training.json").write_text(json.dumps({"state": "done"}))
    assert not voice.wants_training
    monkeypatch.setattr(gpu, "ready", lambda: True)
    assert voice.wants_training
    (tmp_path / "training.json").write_text(json.dumps({"state": "done", "on_card": True}))
    assert not voice.wants_training


def test_a_pack_that_does_not_load_falls_back_to_the_light_training(tmp_path):
    """The training process must neither stop for good nor wait at an error box."""
    import subprocess

    library = tmp_path / "graphics" / "library" / "torch"
    library.mkdir(parents=True)
    (library / "__init__.py").write_text("raise ImportError('DLL load failed')")
    (tmp_path / "graphics" / "ready.json").write_text(json.dumps({"version": gpu._plan()["version"]}))
    environment = {k: v for k, v in os.environ.items() if k != "GVC_CARD"} | {"GVC_DATA": str(tmp_path)}
    voice = tmp_path / "voice"
    voice.mkdir()       # empty, so that the second attempt ends right after it began
    done = subprocess.run([*paths.command(), "--train", str(voice)], env=environment, capture_output=True, text=True, timeout=120)
    assert done.returncode == 1
    assert "DLL load failed" in done.stderr         # the pack was tried first
    assert "voice.json" in done.stderr              # then the training that comes with the app
    status = json.loads((voice / "training.json").read_text())
    assert status["state"] == "failed" and status["card_problem"] and status["on_card"]


def test_a_crash_on_the_card_gets_one_more_try_without_it(tmp_path, monkeypatch):
    from gvc import ui, voices

    class Crashed:
        returncode = 0xC0000005

        def __init__(self, command, env=None, **more):
            started.append("GVC_NO_CARD" in (env or {}))

        def poll(self):
            return self.returncode

    started = []
    voice = voices.Voice("v", "V", "", np.zeros(256, np.float32), tmp_path / "sample.ogg", False)
    # Trained before the card was set up: the next training may crash before it writes anything.
    (tmp_path / "training.json").write_text(json.dumps({"state": "done"}))
    monkeypatch.setattr(voices.Voice, "seconds", 60.0)
    monkeypatch.setattr(voices, "load_all", lambda: [voice])
    monkeypatch.setattr(gpu, "ready", lambda: True)
    monkeypatch.setattr(ui.subprocess, "Popen", Crashed)
    monkeypatch.setenv("GVC_DATA", str(tmp_path))
    trainer = ui.Trainer(None)
    for _ in range(12):
        trainer._look()
    assert started == [False, True]
    assert voice.training == {"state": "failed", "on_card": True}
