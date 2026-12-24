import time

import numpy as np
import pytest

from gvc import voices
from gvc.dsp import resample
from gvc.engine import PRESETS, VoiceEngine
from gvc.live import Controls, Converter, Playout


def envelope(x, hop):
    n = len(x) // hop
    return np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1))


def run(engine, controls, mic, rate=48000, block=480, each=None):
    """Simulated clock: every 10 ms one microphone block goes in and one output block is played."""
    converter, playout = Converter(engine, controls, rate), Playout(rate)
    engine.reset()
    played = []
    for i in range(0, len(mic) - block, block):
        if each:
            each(i / rate, controls)
        audio, audio_rate, delay = converter.feed(mic[i : i + block])
        if len(audio):
            playout.push(audio, audio_rate, delay, engine.delay + 0.35)
        playout.more_coming = converter.gate.open or not controls.changed
        played.append(playout.read(block))
    return np.concatenate(played), playout, converter


@pytest.fixture(scope="module", params=list(PRESETS))
def engine(request, models):
    e = VoiceEngine(models, request.param)
    e.set_voice(voices.load_all()[0].embedding)
    e.warm_up()
    return e


@pytest.fixture(scope="module")
def mic(male):
    """Three phrases with long pauses, a quiet room underneath, 48 kHz."""
    pause = np.zeros(16000 * 2, np.float32)
    x = np.concatenate([pause, male, pause, male, pause])
    x = x + np.random.default_rng(1).standard_normal(len(x)).astype(np.float32) * 0.0005
    return resample(x, 16000, 48000)


def test_steady_delay_and_no_dropouts(engine, mic):
    out, playout, converter = run(engine, Controls(), mic)
    assert playout.dropouts == 0
    hop = 480
    a, b = np.log(envelope(mic, hop) + 0.01), np.log(envelope(out, hop) + 0.01)
    n = min(len(a), len(b))
    half = n // 2
    for part in (slice(0, half), slice(half, n)):       # same delay after a pause as before it
        x, y = a[part] - a[part].mean(), b[part] - b[part].mean()
        lags = range(0, 80)
        best = max(lags, key=lambda k: float(np.dot(x[: len(x) - k], y[k:])))
        expected = engine.delay + converter.guard
        assert abs(best * 0.01 - expected) <= 0.05, (best, expected)


def test_silence_is_silent_and_costs_nothing(engine, mic):
    calls = []
    process = engine.process
    engine.process = lambda x: (calls.append(len(x)), process(x))[1]
    out, _, _ = run(engine, Controls(), mic[: 48000 * 2 - 9600])
    engine.process = process
    assert not calls and not out.any()


def test_real_voice_switch(engine, mic):
    def flip(now, controls):
        controls.changed = now > 5

    out, playout, _ = run(engine, Controls(changed=False), mic, each=flip)
    first = slice(48000 * 2, 48000 * 4)
    shift = int(0.02 * 48000)
    assert np.corrcoef(mic[first], out[first.start + shift : first.stop + shift])[0, 1] > 0.99
    assert out[48000 * 6 :].std() > 0.01 and np.abs(out).max() <= 1.0


def test_playout_counts_dropouts_only_during_speech():
    p = Playout(16000)
    p.push(np.ones(800, np.float32), 16000, 0.0, 1.0)
    p.more_coming = False
    p.read(1600)
    assert p.dropouts == 0
    p.push(np.ones(800, np.float32), 16000, 0.0, 1.0)
    p.more_coming = True
    p.read(1600)
    p.read(1600)
    assert p.dropouts == 1


def test_playout_does_not_fall_behind_forever():
    p = Playout(16000)
    for _ in range(100):
        p.push(np.ones(1600, np.float32), 16000, 0.0, 0.5)
    assert len(p._buffer) <= 8000
