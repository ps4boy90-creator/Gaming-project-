"""Checks an installed copy on a real machine and writes the findings to a JSON file.

    GameVoiceChanger.exe --self-test report.json
    GameVoiceChanger.exe --self-test report.json --speech me.wav --feed "Hi-Fi Cable Input" --mic "Hi-Fi Cable Output"

The first form converts a built-in recording in every mode. The second also runs the whole live
path: it plays a recording into one virtual cable, uses that as the microphone, and records
what a game would hear from the other cable.
"""

from __future__ import annotations

import json
import time
from pathlib import Path

import numpy as np

from . import devices, paths, voices, windows
from .dsp import resample, rms_db
from .engine import PRESETS, SAMPLE_RATE, VoiceEngine
from .live import Controls, LiveSession


def median_pitch(x: np.ndarray, low: int = 70, high: int = 400) -> float:
    """Median pitch in Hz of the clearly voiced parts of a 16 kHz recording."""
    size, taper = 1024, np.hanning(1024)
    window = np.fft.irfft(np.abs(np.fft.rfft(taper, 4096)) ** 2)[:size]
    lags, found = np.arange(SAMPLE_RATE // high, SAMPLE_RATE // low), []
    for i in range(0, len(x) - size, size // 2):
        frame = x[i : i + size] - x[i : i + size].mean()
        if rms_db(frame) < -31:
            continue
        corr = np.fft.irfft(np.abs(np.fft.rfft(frame * taper, 4096)) ** 2)[:size]
        corr = corr / corr[0] / (window / window[0])
        best = lags[np.argmax(corr[lags] - 0.0002 * lags)]      # prefer the shorter of two similar periods
        if corr[best] > 0.6:
            found.append(SAMPLE_RATE / best)
    return float(np.median(found)) if found else 0.0


def envelope(x: np.ndarray) -> np.ndarray:
    n = len(x) // 160
    level = np.log(np.sqrt(np.mean(x[: n * 160].reshape(n, 160) ** 2, axis=1)) + 0.01)
    return level - level.mean()


def check_engines(speech: np.ndarray) -> dict:
    result = {}
    voice = next(v for v in voices.load_all() if v.builtin)
    for name in PRESETS:
        start = time.perf_counter()
        engine = VoiceEngine(paths.models_dir(), name)
        engine.set_voice(voice.embedding)
        engine.warm_up()
        loaded = time.perf_counter()
        out = np.concatenate([engine.process(speech[i : i + 160]) for i in range(0, len(speech), 160)])
        spent = time.perf_counter() - loaded
        result[name] = {
            "load_seconds": round(loaded - start, 2),
            "work_per_second": round(spent / (len(speech) / SAMPLE_RATE), 3),
            "model_delay_ms": round(engine.delay * 1000),
            "pitch_in": round(median_pitch(speech)),
            "pitch_out": round(median_pitch(out)),
            "ok": bool(np.isfinite(out).all() and rms_db(out) > -40),
        }
    return result


def device_index(kind: str, name: str) -> int:
    return next(d.index for d in devices._list(kind) if d.name.lower().startswith(name.lower()))


def play_and_record(speech: np.ndarray, feed: str, listen: str, while_playing=lambda: None,
                    ready=lambda: True) -> tuple[np.ndarray, float]:
    """Play into one device while recording another. Returns (recording, how far it lags in ms)."""
    import sounddevice as sd

    recorder, feeder = device_index("input", listen), device_index("output", feed)
    record_rate = int(sd.query_devices(recorder)["default_samplerate"])
    feed_rate = int(sd.query_devices(feeder)["default_samplerate"])
    extra = sd.WasapiSettings(auto_convert=True) if windows.IS_WINDOWS else None
    heard, played = [], resample(speech, SAMPLE_RATE, feed_rate)
    position, fed_at, heard_at, go = 0, None, None, False

    def on_heard(data, frames, when, flags):
        nonlocal heard_at
        heard_at = heard_at if heard_at is not None else time.perf_counter()
        heard.append(data[:, 0].copy())

    def on_feed(data, frames, when, flags):
        nonlocal position, fed_at
        data[:] = 0
        if not go:
            return      # devices are still waking up
        fed_at = fed_at if fed_at is not None else time.perf_counter()
        piece = played[position : position + frames]
        position += frames
        data[: len(piece)] = piece[:, None]

    with sd.InputStream(device=recorder, samplerate=record_rate, channels=1, dtype="float32", latency=0.02,
                        callback=on_heard, extra_settings=extra):
        with sd.OutputStream(device=feeder, samplerate=feed_rate, channels=2, dtype="float32", latency=0.02,
                             callback=on_feed, extra_settings=extra):
            limit = time.perf_counter() + 12
            while not (heard and ready()) and time.perf_counter() < limit:
                time.sleep(0.05)
            time.sleep(1.5)
            go = True
            end = time.perf_counter() + len(speech) / SAMPLE_RATE + 1.0
            while time.perf_counter() < end:
                time.sleep(0.1)
                while_playing()
    got = resample(np.concatenate(heard), record_rate, SAMPLE_RATE)
    got = got[max(0, round((fed_at - heard_at) * SAMPLE_RATE)) :]
    a, b = envelope(np.concatenate([speech, np.zeros(SAMPLE_RATE, np.float32)])), envelope(got)
    n = min(len(a), len(b))
    lag = max(range(120), key=lambda k: float(a[: n - k] @ b[k:n]))
    match = float(a[: n - lag] @ b[lag:n] / np.sqrt((a[: n - lag] @ a[: n - lag]) * (b[lag:n] @ b[lag:n]) + 1e-9))
    play_and_record.match = match
    return got, lag * 10


def check_live(speech: np.ndarray, feed: str, mic: str, preset: str, changed: bool = True) -> dict:
    cable = devices.cable()
    if cable is None:
        return {"ok": False, "error": "no virtual cable"}
    # The same trip without the app: what the test's own playing, recording and first cable add.
    _, test_lag = play_and_record(speech[: SAMPLE_RATE * 3], feed, mic)
    engine = VoiceEngine(paths.models_dir(), preset)
    engine.set_voice(next(v for v in voices.load_all() if v.builtin).embedding)
    engine.warm_up()
    session = LiveSession(engine, Controls(changed=changed), device_index("input", mic), cable.index)
    loads = [0.0]
    try:
        got, lag = play_and_record(
            speech, feed, devices.CABLE_MICROPHONE, lambda: loads.append(session.status.load),
            lambda: session._heard_microphone)
    finally:
        session.stop()
    status, match = session.status, play_and_record.match
    return {
        "mode": preset if changed else "real voice",
        "pitch_in": round(median_pitch(speech)),
        "pitch_heard_by_game": round(median_pitch(got)),
        "whole_test_delay_ms": lag,
        "test_only_delay_ms": test_lag,
        "app_and_cable_delay_ms": lag - test_lag,
        "shown_delay_ms": round(status.delay * 1000),
        "device_delays_ms": round(session._device_delay * 1000),
        "envelope_match": round(match, 3),
        "dropouts": status.dropouts,
        "dropout_times": status.dropout_times,
        "ran_dry_at_db": session._main.ran_dry_db,
        "spare_audio_ms": round(session._converter.guard * 1000),
        "peak_load": round(max(loads), 3),
        "error": session.error,
        "ok": session.error is None and match > 0.6 and rms_db(got) > -45 and lag - test_lag < status.delay * 1000 + 250,
    }


def check_default_microphone() -> dict:
    """Make the cable the default microphone for every kind of app, then put the old ones back."""
    before = windows.default_microphones()
    ours = windows.microphone_id(devices.CABLE_MICROPHONE)
    other = windows.microphone_id("Hi-Fi")
    if ours is None or other is None:
        return {"ok": False, "error": "cables not found"}
    windows.set_default_microphones([other, other, other])      # a known start that is not ours
    start = windows.default_microphones()
    windows.set_default_microphones([ours] * 3)
    during = windows.default_microphones()
    windows.set_default_microphones(start)
    after = windows.default_microphones()
    windows.set_default_microphones(before)
    return {
        "taken": [d == ours for d in during], "given_back": [d == other for d in after],
        "ok": start == after == [other] * 3 and during == [ours] * 3,
    }


def check_training() -> dict:
    """Upload a voice and train on it exactly as the window does: this program starts itself with --train."""
    import os
    import subprocess

    # One voice, long enough to train on. (Repeating it teaches nothing new, but tests everything.)
    # A few seconds of somebody else are mixed in, which the app has to notice and leave out.
    builtin = [v for v in voices.load_all() if v.builtin]
    sample, stranger = builtin[0].sample, builtin[1].sample
    voice = voices.add_voice([*[sample] * 8, stranger, *[sample] * 4], "Self test")
    try:
        began = time.perf_counter()
        code = subprocess.run([*paths.command(), "--train", str(voice.folder), "--parent", str(os.getpid())], timeout=1500).returncode
        status = voice.training
        result = {"left_out": voice.note, "exit_code": code, "seconds": round(time.perf_counter() - began), **status}
        spoke = {}
        for preset, details in PRESETS.items():
            trained = voice.trained(details.decoder)
            if trained:
                engine = VoiceEngine(paths.models_dir(), preset)
                engine.set_voice(voice.embedding, trained)
                spoke[preset] = round(rms_db(engine.process(voices.read_audio(sample))))
        result["trained_voices_speak_at_db"] = spoke
        result["ok"] = "Left out" in voice.note and code == 0 and status.get("state") == "done" and all(level > -40 for level in spoke.values())
        return result
    finally:
        voices.remove_voice(voice)


def check_card(steps: str) -> dict:
    """Set up the graphics-card pack for real and train with it. Works without a card, only slower."""
    import os
    import subprocess

    from . import gpu

    began = time.perf_counter()
    gpu.install()
    if not voices.encoder_ready():
        voices.download_encoder()
    installed = time.perf_counter()
    sample = next(v for v in voices.load_all() if v.builtin).sample
    voice = voices.add_voice([sample] * 4, "Card test")
    try:
        environment = {**os.environ, "GVC_TRAIN_STEPS": steps}
        output = paths.data_dir() / "card-test.log"
        with open(output, "w") as file:
            code = subprocess.run([*paths.command(), "--train", str(voice.folder)], timeout=3000, env=environment,
                                  stdout=file, stderr=file).returncode
        status = voice.training
        log_text = output.read_text("utf-8", "replace")
        live = speak_on_card(voice)
        return {
            "card": str(gpu.card()), "download_gb": round(gpu.download_bytes() / 1e9, 2),
            "install_seconds": round(installed - began), "train_seconds": round(time.perf_counter() - installed),
            "exit_code": code, **status, "log": log_text[-1500:], "live": live,
            "ok": live["ok"] and code == 0 and status.get("state") == "done" and not status.get("card_problem") and "+cu" in log_text,
        }
    finally:
        voices.remove_voice(voice)


def speak_on_card(voice: voices.Voice) -> dict:
    """Speak in a card-trained voice in this process, with the window's libraries loaded first as in the app."""
    import soundfile as sf

    from . import gpu, ui  # noqa: F401

    device = gpu.device()
    if device is None:
        return {"ok": False, "error": "PyTorch does not load next to the window"}
    import torch

    from .rvc_live import StudioEngine
    from .rvc_training import Listener

    engine = StudioEngine(Listener(gpu.models(), device), "balanced")
    engine.set_voice(voice.studio)
    engine.warm_up()
    speech, rate = sf.read(voice.sample, dtype="float32")
    speech = resample(speech, rate, SAMPLE_RATE)[: 3 * SAMPLE_RATE]
    began = time.perf_counter()
    sound = np.concatenate([engine.process(speech[i : i + 1600]) for i in range(0, len(speech), 1600)])
    return {"torch": torch.__version__, "out_db": round(float(rms_db(sound)), 1), "seconds": round(len(sound) / engine.rate, 2),
            "took": round(time.perf_counter() - began, 1), "ok": "+cu" in torch.__version__ and float(rms_db(sound)) > -50}


def check_hotkey() -> dict:
    hotkey = windows.Hotkey("Ctrl + Alt + V", lambda: None)
    ok = hotkey.ok
    hotkey.close()
    return {"ok": ok}


def main(report: Path, speech_file: Path | None, feed: str | None, mic: str | None, card: bool = False) -> int:
    import faulthandler

    crashes = open(report.with_suffix(".crash.txt"), "w")
    faulthandler.enable(crashes)
    windows.stay_responsive()
    if card:
        try:
            result = check_card("2")
        except Exception as error:
            result = {"ok": False, "error": f"{type(error).__name__}: {error}"}
        report.write_text(json.dumps(result, indent=1), "utf-8")
        return 0 if result["ok"] else 1
    result: dict = {}

    def attempt(name, check, *args):
        try:
            result[name] = check(*args)
        except Exception as error:      # the report must say what failed
            result[name] = {"ok": False, "error": f"{type(error).__name__}: {error}"}
        report.write_text(json.dumps(result, indent=1, default=str), "utf-8")      # in case the next check crashes

    source = speech_file or next(v for v in voices.load_all() if v.builtin).sample
    speech = voices.read_audio(source)
    attempt("engines", check_engines, speech)
    if windows.IS_WINDOWS:
        attempt("hotkey", check_hotkey)
        attempt("microphone_allowed", lambda: {"ok": not windows.microphone_blocked()})
    if feed and mic:
        for preset in PRESETS:
            attempt(f"live_{preset}", check_live, speech, feed, mic, preset)
        attempt("live_real_voice", check_live, speech, feed, mic, "fast", False)
        if windows.IS_WINDOWS:
            attempt("default_microphone", check_default_microphone)
    if voices.encoder_ready():
        attempt("train_voice", check_training)
    good = all(part.get("ok", all(isinstance(v, dict) and v.get("ok") for v in part.values())) for part in result.values())
    result["ok"] = good
    report.write_text(json.dumps(result, indent=1), "utf-8")
    return 0 if good else 1
