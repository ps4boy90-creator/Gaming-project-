import numpy as np
import pytest

from gvc.dsp import AutoGain, SpeechGate, StreamResampler, limit, resample, rms_db


@pytest.mark.parametrize("rates", [(48000, 16000), (44100, 16000), (16000, 48000), (16000, 44100), (96000, 16000)])
def test_resampler_keeps_the_signal_and_adds_no_delay(rates):
    a, b = rates
    t = np.arange(a) / a
    x = np.sin(2 * np.pi * 440 * t).astype(np.float32)
    r = StreamResampler(a, b)
    rng, parts, i = np.random.default_rng(0), [], 0
    while i < len(x):
        n = int(rng.integers(1, a // 50))
        parts.append(r.process(x[i : i + n]))
        i += n
    y = np.concatenate(parts)
    assert (len(x) / a - len(y) / b) < 0.0015          # held back: under 1.5 ms
    want = np.sin(2 * np.pi * 440 * np.arange(len(y)) / b)
    middle = slice(b // 50, -b // 50)
    assert np.abs(y[middle] - want[middle]).max() < 0.002


def test_resampler_removes_what_would_alias():
    x = np.sin(2 * np.pi * 11000 * np.arange(48000) / 48000)
    assert rms_db(resample(x, 48000, 16000)[1000:-1000]) < -60


def test_gate_passes_speech_with_its_onset_and_stops_in_silence():
    quiet, loud = np.zeros(16000, np.float32), np.full(8000, 0.1, np.float32)
    gate = SpeechGate(-50, hold=0.3, preroll=0.09)
    assert len(gate.process(quiet)[0]) == 0 and not gate.open
    out, preroll = gate.process(loud)
    assert preroll == 1440 and len(out) == 8000 + 1440 and gate.open
    out, preroll = gate.process(quiet)
    assert not gate.open and preroll == 0 and len(out) == 4800


def test_auto_gain_reaches_the_target_from_a_quiet_microphone():
    noise = np.random.default_rng(0).standard_normal(16000 * 6).astype(np.float32)
    gain = AutoGain(-23)
    out = [gain.process(b, -70) for b in np.split(noise * 0.005, 600)]
    assert abs(rms_db(np.concatenate(out)[-16000:]) + 23) < 1.5


def test_limiter_never_clips_and_leaves_normal_levels_alone():
    x = np.linspace(-4, 4, 1001, dtype=np.float32)
    y = limit(x)
    assert np.abs(y).max() <= 1.0 and np.array_equal(y[np.abs(x) <= 0.8], x[np.abs(x) <= 0.8])
