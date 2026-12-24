import time

import numpy as np
import pytest
from gvc.selftest import median_pitch as pitch

from gvc import voices
from gvc.engine import PRESETS, StreamingVocoder, VoiceEngine


@pytest.fixture(scope="module", params=list(PRESETS))
def engine(request, models):
    e = VoiceEngine(models, request.param)
    e.set_voice(voices.load_all()[0].embedding)
    e.warm_up()
    return e


def stream(engine, x, block=160):
    engine.reset()
    return np.concatenate([engine.process(x[i : i + block]) for i in range(0, len(x), block)])


def test_male_voice_comes_out_female(engine, male):
    out = stream(engine, male)
    assert pitch(male) < 140
    assert 160 < pitch(out) < 260
    assert out.std() > 0.03 and np.isfinite(out).all()


def test_block_size_does_not_change_the_result(engine, male):
    x = male[: 16000 * 3]
    a, b = stream(engine, x, 160), stream(engine, x, 1777)
    n = min(len(a), len(b))
    assert abs(len(a) - len(b)) <= 16000 * 0.17
    # Vocoder calls are grouped differently, so compare energy envelopes, not samples.
    ea, eb = (np.sqrt(np.mean(v[: n // 160 * 160].reshape(-1, 160) ** 2, axis=1)) for v in (a, b))
    assert np.corrcoef(ea, eb)[0, 1] > 0.98


def test_delay_is_what_we_tell_the_user(engine, male):
    engine.reset()
    worst = 0.0
    for i in range(0, 16000 * 4, 160):
        worst = max(worst, engine.pending + 0.01)
        engine.process(male[i : i + 160])
    assert engine.delay - 0.02 <= worst <= engine.delay + 0.011


def test_work_per_second_stays_flat_while_talking(engine, male):
    engine.reset()
    talk = np.tile(male, 5)[: 16000 * 24]
    costs = []
    for part in np.split(talk, 6):
        start = time.perf_counter()
        for i in range(0, len(part), 1600):
            engine.process(part[i : i + 1600])
        costs.append(time.perf_counter() - start)
    assert min(costs[3:]) < 1.6 * min(costs[:3])
    print(f"\n{engine.preset_name}: {np.median(costs) / 4:.3f} s of work per second of speech")


def test_pitch_control(engine, male):
    base = pitch(stream(engine, male))
    engine.set_pitch(3)
    higher = pitch(stream(engine, male))
    engine.set_pitch(0)
    assert 1.08 < higher / base < 1.30


@pytest.fixture
def mels(engine, male):
    got = []
    push = engine._vocoder.push
    engine._vocoder.push = lambda m: (got.append(m), push(m))[1]
    stream(engine, male[: 16000 * 5])
    engine._vocoder.push = push
    return got


def test_vocoder_is_exact_when_it_can_see_everything(engine, mels):
    session = engine._vocoder._session
    whole = StreamingVocoder(session)._decode(np.ascontiguousarray((np.concatenate(mels, 2) + 1) / 2))
    v = StreamingVocoder(session, context=10**6, holdback=40)
    out = np.concatenate([v.push(m) for m in mels])
    error = out - whole[: len(out)]
    assert 10 * np.log10(np.sum(out**2) / np.sum(error**2)) > 60


def test_pieces_line_up_where_they_join(engine, mels):
    """Without alignment the median here is about 0.1, which is audible as a buzz."""
    v, joins = engine._vocoder, []
    v.reset()
    best_shift = v._best_shift

    def spy(audio, start):
        shift = best_shift(audio, start)
        new = audio[start + shift : start + shift + v.FADE]
        if v._tail.std() > 0.02:
            joins.append(float(v._tail @ new / np.sqrt((v._tail @ v._tail) * (new @ new))))
        return shift

    v._best_shift = spy
    for m in mels:
        v.push(m)
    del v._best_shift
    assert len(joins) > 15 and np.median(joins) > 0.85
    print(f"\n{engine.preset_name}: median similarity at {len(joins)} joins {np.median(joins):.2f}")
