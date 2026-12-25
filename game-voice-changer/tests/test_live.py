import time

import numpy as np
import pytest

from gvc import voices
from gvc.dsp import resample
from gvc.engine import PRESETS, VoiceEngine
from gvc.live import BASE_GUARD, Controls, Converter, Playout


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
            playout.push(audio, audio_rate, delay)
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
        expected = converter.delay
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
    shift = int(BASE_GUARD * 48000)
    assert np.corrcoef(mic[first], out[first.start + shift : first.stop + shift])[0, 1] > 0.99
    assert out[48000 * 6 :].std() > 0.01 and np.abs(out).max() <= 1.0


def test_first_word_allows_for_a_slow_computer(models):
    e = VoiceEngine(models, "quality")
    e.warm_up()
    assert 0 < e.slowest < 1
    e.slowest = 0.080
    assert Converter(e, Controls(), 48000).delay >= e.delay + 0.080


def test_playout_counts_dropouts_only_during_speech():
    p = Playout(16000)
    p.push(np.ones(800, np.float32), 16000, 0.0)
    p.more_coming = False
    p.read(1600)
    assert p.dropouts == 0
    p.push(np.ones(800, np.float32), 16000, 0.0)
    p.more_coming = True
    p.read(1600)
    p.read(1600)
    assert p.dropouts == 1


def test_catches_up_after_sound_piled_up(mic):
    """A device that wakes up late delivers a pile of old sound; that must not become lasting delay."""
    block, pile = 480, 48000
    playout, played = Playout(48000), []
    playout.push(mic[:pile], 48000, 0.02)
    for i in range(pile, 48000 * 6, block):
        playout.push(mic[i : i + block], 48000, 0.02)
        played.append(playout.read(block))
    assert len(playout._buffer) < 0.09 * 48000
    out = np.concatenate(played)
    now, heard = mic[48000 * 4 : 48000 * 5], out[48000 * 3 : 48000 * 4]
    a, b = envelope(now, 480), envelope(heard, 480)
    lag = max(range(60), key=lambda k: float(np.corrcoef(a[: 100 - k], b[k:])[0, 1]) if k < 60 else -1)
    assert lag <= 8


def test_a_slow_chunk_does_not_break_the_sound(engine, mic, monkeypatch):
    """Playback allows for the slowest recent conversion, on a clock where converting takes time."""
    clock = [0.0]
    monkeypatch.setattr("gvc.live.time.perf_counter", lambda: clock[0])
    process, calls = engine.process, [0]

    def slow(x):
        out = process(x)
        if len(out):
            calls[0] += 1
            clock[0] += 0.045 if calls[0] % 7 == 0 else 0.012
        return out

    engine.process = slow
    converter, playout, block = Converter(engine, Controls(), 48000), Playout(48000), 480
    engine.reset()
    next_mic, next_play, i = 0.0, 0.0, 0
    while i < len(mic) - block:
        if next_play <= max(clock[0], next_mic):       # the sound card asks every 10 ms no matter what
            playout.read(block)
            next_play += 0.01
            continue
        clock[0] = max(clock[0], next_mic)
        audio, rate, delay = converter.feed(mic[i : i + block])
        while next_play <= clock[0]:
            playout.read(block)
            next_play += 0.01
        if len(audio):
            playout.push(audio, rate, delay)
        playout.more_coming = converter.gate.open
        i += block
        next_mic += 0.01
    engine.process = process
    assert playout.dropouts <= 1        # the very first slow chunk may still surprise it
