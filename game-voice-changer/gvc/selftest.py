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


def check_live(speech: np.ndarray, feed: str, mic: str, preset: str) -> dict:
    import sounddevice as sd

    def find(kind: str, name: str) -> int:
        return next(d.index for d in devices._list(kind) if d.name.lower().startswith(name.lower()))

    cable = devices.cable()
    if cable is None:
        return {"ok": False, "error": "no virtual cable"}
    engine = VoiceEngine(paths.models_dir(), preset)
    engine.set_voice(next(v for v in voices.load_all() if v.builtin).embedding)
    engine.warm_up()

    recorder = find("input", devices.CABLE_MICROPHONE)
    feeder = find("output", feed)
    record_rate = int(sd.query_devices(recorder)["default_samplerate"])
    feed_rate = int(sd.query_devices(feeder)["default_samplerate"])
    extra = sd.WasapiSettings(auto_convert=True) if windows.IS_WINDOWS else None
    heard, played = [], resample(speech, SAMPLE_RATE, feed_rate)
    position, fed_at, heard_at = 0, None, None

    def on_heard(data, frames, when, flags):
        nonlocal heard_at
        heard_at = heard_at if heard_at is not None else time.perf_counter()
        heard.append(data[:, 0].copy())

    def on_feed(data, frames, when, flags):
        nonlocal position, fed_at
        fed_at = fed_at if fed_at is not None else time.perf_counter()
        piece = played[position : position + frames]
        position += frames
        data[:] = 0
        data[: len(piece)] = piece[:, None]

    session = LiveSession(engine, Controls(), find("input", mic), cable.index)
    worst_load = 0.0
    try:
        with sd.InputStream(device=recorder, samplerate=record_rate, channels=1, dtype="float32", latency=0.02,
                            callback=on_heard, extra_settings=extra):
            time.sleep(0.5)
            with sd.OutputStream(device=feeder, samplerate=feed_rate, channels=2, dtype="float32", latency=0.02,
                                 callback=on_feed, extra_settings=extra):
                end = time.perf_counter() + len(speech) / SAMPLE_RATE + 1.0
                while time.perf_counter() < end:
                    time.sleep(0.1)
                    worst_load = max(worst_load, session.status.load)
    finally:
        session.stop()
    got = resample(np.concatenate(heard), record_rate, SAMPLE_RATE)
    got = got[max(0, round((fed_at - heard_at) * SAMPLE_RATE)) :]
    a, b = envelope(np.concatenate([speech, np.zeros(SAMPLE_RATE, np.float32)])), envelope(got)
    n = min(len(a), len(b))
    lag = max(range(100), key=lambda k: float(a[: n - k] @ b[k:n]))
    match = float(a[: n - lag] @ b[lag:n] / np.sqrt((a[: n - lag] @ a[: n - lag]) * (b[lag:n] @ b[lag:n])))
    return {
        "mode": preset,
        "pitch_in": round(median_pitch(speech)),
        "pitch_heard_by_game": round(median_pitch(got)),
        "measured_delay_ms": lag * 10,
        "shown_delay_ms": round(session.status.delay * 1000),
        "envelope_match": round(match, 3),
        "dropouts": session.status.dropouts,
        "peak_load": round(worst_load, 3),
        "error": session.error,
        "ok": session.error is None and match > 0.6 and rms_db(got) > -45,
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


def check_hotkey() -> dict:
    hotkey = windows.Hotkey("Ctrl + Alt + V", lambda: None)
    ok = hotkey.ok
    hotkey.close()
    return {"ok": ok}


def main(report: Path, speech_file: Path | None, feed: str | None, mic: str | None) -> int:
    windows.stay_responsive()
    result: dict = {}

    def attempt(name, check, *args):
        try:
            result[name] = check(*args)
        except Exception as error:      # the report must say what failed
            result[name] = {"ok": False, "error": f"{type(error).__name__}: {error}"}

    source = speech_file or next(v for v in voices.load_all() if v.builtin).sample
    speech = voices.read_audio(source)
    attempt("engines", check_engines, speech)
    if windows.IS_WINDOWS:
        attempt("hotkey", check_hotkey)
        attempt("microphone_allowed", lambda: {"ok": not windows.microphone_blocked()})
    if feed and mic:
        for preset in PRESETS:
            attempt(f"live_{preset}", check_live, speech, feed, mic, preset)
        if windows.IS_WINDOWS:
            attempt("default_microphone", check_default_microphone)
    if voices.encoder_ready():
        def add():
            voice = voices.add_voice(source, "Self test")
            voices.remove_voice(voice)
            return {"ok": abs(float(np.linalg.norm(voice.embedding))) > 0}
        attempt("add_voice", add)
    good = all(part.get("ok", all(isinstance(v, dict) and v.get("ok") for v in part.values())) for part in result.values())
    result["ok"] = good
    report.write_text(json.dumps(result, indent=1), "utf-8")
    return 0 if good else 1
