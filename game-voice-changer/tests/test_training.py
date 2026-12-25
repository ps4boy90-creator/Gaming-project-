import json

import numpy as np
import pytest
import torch

from gvc import training, voices
from gvc.engine import PRESETS, VoiceEngine
from gvc.selftest import median_pitch as pitch


@pytest.fixture(scope="module", params=["fast", "quality"])
def decoder(request):
    return request.param


def start_weights(decoder):
    with np.load(training.base_weights_path(decoder)) as file:
        return {name: torch.from_numpy(file[name].astype(np.float32)) for name in file.files}


def test_mel_frames_are_what_the_vocoder_understands(models, male):
    engine = VoiceEngine(models, "fast")
    audio = engine._vocoder._decode((training.mel_frames(male).T[None] + 1) / 2)
    assert abs(pitch(audio) - pitch(male)) < 4
    n = min(len(audio), len(male)) // 160 * 160
    made, real = (np.sqrt(np.mean(x[:n].reshape(-1, 160) ** 2, axis=1)) for x in (audio, male))
    match = {shift: np.corrcoef(made[5:-5], np.roll(real, shift)[5:-5])[0, 1] for shift in range(-3, 4)}
    assert max(match, key=match.get) == 0 and match[0] > 0.9        # in step, to the frame


def test_untouched_weights_sound_like_the_shipped_decoder(models, decoder, tmp_path, male):
    """Proves the whole way from PyTorch weights into the live converter: names, order, int8."""
    voice = voices.load_all()[0].embedding
    model = training.Decoder(start_weights(decoder), PRESETS[decoder].chunk)
    np.savez(tmp_path / "trained.npz", **training.live_weights(model, voice))
    engine, mels = VoiceEngine(models, decoder), []
    for trained in (None, tmp_path / "trained.npz", None):
        engine.set_voice(voice, trained)
        engine.reset()
        got = []
        engine._vocoder.push = lambda mel: (got.append(mel), np.zeros(0, np.float32))[1]
        engine.process(male[: 16000 * 3])
        mels.append(np.concatenate(got, axis=2))
    assert np.sqrt(np.mean((mels[0] - mels[1]) ** 2)) < 0.12 * mels[0].std()
    assert np.array_equal(mels[0], mels[2])         # and back to the untrained voice


@pytest.mark.parametrize("jumps", [False, True])
def test_practice_brings_the_model_closer(models, male, jumps):
    """Hear a man, produce the same man: his own recording is the right answer."""
    start = start_weights("fast")
    weights = {n: v.clone().requires_grad_("inv_freq" not in n) for n, v in start.items()}
    model, original = training.Decoder(weights, 4), training.Decoder(start, 4)
    said = VoiceEngine(models, "fast").content_of(male)
    mel = training.mel_frames(male)[: len(said)]
    cut = lambda x: torch.from_numpy(np.stack([x[i : i + 96] for i in range(0, 700, 88)]))
    who = torch.from_numpy(voices.load_all()[0].embedding).expand(8, -1)
    optimizer = torch.optim.AdamW([v for v in weights.values() if v.requires_grad], lr=2e-4)

    def check():
        torch.manual_seed(1)
        return training.voice_loss(model, original, original, cut(mel), cut(said), who, keep=0, jumps=jumps)

    before = check().item()
    torch.manual_seed(2)
    for _ in range(20):
        loss = training.voice_loss(model, original, original, cut(mel), cut(said), who, keep=0, jumps=jumps)
        optimizer.zero_grad()
        loss.backward()
        optimizer.step()
    assert check().item() < 0.9 * before


@pytest.fixture
def uploaded(tmp_path, monkeypatch, male):
    """An uploaded voice, with everything heavy around the training loop replaced."""
    class FakeEncoder:
        def __init__(self, path): ...
        def embed(self, x): return np.arange(256, dtype=np.float32) / 256

    monkeypatch.setattr(voices, "SpeakerEncoder", FakeEncoder)
    monkeypatch.setenv("GVC_TRAIN_STEPS", "4")
    monkeypatch.setattr(training, "BATCH", 4)
    import soundfile as sf
    sf.write(tmp_path / "friend.wav", male, 16000)
    monkeypatch.setattr(voices, "LEAST_TRAINING_SECONDS", 5)
    voice = voices.add_voice([tmp_path / "friend.wav"] * 4, "Friend")
    n, rng = 400, np.random.default_rng(0)
    frames = lambda width: rng.standard_normal((n, width)).astype(np.float32) * 0.3
    np.savez(voice.folder / "practice.npz", mel=frames(80), set0=frames(256), set1=frames(256),
             everyday=frames(256), everyday_mel=frames(80))
    return voice


def judge(*likeness):
    class Fake:
        def __init__(self, voice, decoder, unseen):
            assert len(unseen) >= 8 * 16000

        def __call__(self, trained):
            return {"likeness": likeness if trained else [0.5] * len(likeness), "clearness": 0.9, "level_db": -20}
    return Fake


def test_blend_is_chosen_by_the_judge(uploaded, monkeypatch):
    """The best mix of old and new weights is kept, not simply the last one tried."""
    class Fake(judge(0.7)):
        tried = 0

        def __call__(self, trained):
            if trained is None:
                return {"likeness": [0.5] * 3, "clearness": 0.9, "level_db": -20}
            Fake.tried += 1
            return {"likeness": [[0.55, 0.62, 0.58, 0.3][(Fake.tried - 1) % 4]] * 3, "clearness": 0.9, "level_db": -20}

    monkeypatch.setattr(training, "Judge", Fake)
    result = training.train(uploaded.folder)
    assert result["quality"]["blend"] == training.BLENDS[1] and result["quality"]["after"] == 0.62


def test_training_replaces_the_first_impression_when_it_is_closer(uploaded, monkeypatch):
    monkeypatch.setattr(training, "Judge", judge(0.7, 0.7, 0.7))
    assert uploaded.wants_training
    result = training.train(uploaded.folder)
    assert result["quality"]["improved"] and uploaded.trained("quality") and uploaded.trained("fast")
    assert not uploaded.wants_training and uploaded.training["state"] == "done"
    assert {p.name for p in uploaded.folder.iterdir()} == {
        "voice.json", "sample.ogg", "speech.flac", "training.json", "trained_quality.npz", "trained_fast.npz",
        "result_quality.json", "result_fast.json"}


@pytest.mark.parametrize("likeness", [(0.4, 0.4, 0.4), (0.505, 0.505, 0.505), (0.9, 0.49, 0.49)],
                         ids=["worse", "no clear win", "closer for one speaker only"])
def test_training_without_a_clear_win_is_thrown_away(uploaded, monkeypatch, likeness):
    monkeypatch.setattr(training, "Judge", judge(*likeness))
    assert not training.train(uploaded.folder)["quality"]["improved"]
    assert uploaded.trained("quality") is None and not uploaded.wants_training


def test_clearer_words_matter():
    old = {"likeness": [0.6, 0.6], "clearness": 0.9}
    assert training.better({"likeness": [0.65, 0.65], "clearness": 0.9}, old) > 0.04
    assert training.better({"likeness": [0.65, 0.65], "clearness": 0.8}, old) == 0


def test_card_voices_may_win_by_being_clearer():
    light = {"likeness": [0.70, 0.70], "clearness": 0.90}
    assert training.better_on_card({"likeness": [0.69, 0.69], "clearness": 0.94}, light) > 0
    assert training.better_on_card({"likeness": [0.60, 0.60], "clearness": 0.99}, light) < 0
    assert training.better_on_card({"likeness": [0.72, 0.72], "clearness": 0.85}, light) < 0


def test_interrupted_training_continues(uploaded, monkeypatch):
    monkeypatch.setattr(training, "Judge", judge(0.7, 0.7, 0.7))
    real, steps = training.voice_loss, []

    def dies_at_third(*args, **kwargs):
        steps.append(1)
        if len(steps) == 3:
            raise KeyboardInterrupt
        return real(*args, **kwargs)

    monkeypatch.setattr(training, "voice_loss", dies_at_third)
    monkeypatch.setattr(training.time, "time", iter(range(0, 10**9, 200)).__next__)     # save after every step
    with pytest.raises(KeyboardInterrupt):
        training.train(uploaded.folder)
    assert uploaded.wants_training
    steps.clear()
    monkeypatch.setattr(training, "voice_loss", lambda *a, **k: (steps.append(1), real(*a, **k))[1])
    training.train(uploaded.folder)
    assert len(steps) == 2 + 4          # the two missing steps of the first decoder, then the second one


def test_failure_is_reported_not_repeated(uploaded, monkeypatch):
    monkeypatch.setattr(training, "train", lambda folder: 1 / 0)
    monkeypatch.setattr(training.windows, "stay_in_background", lambda: None)
    assert training.main(uploaded.folder) == 1      # an escaping error would open a box on Windows and wait there
    assert json.loads((uploaded.folder / "training.json").read_text())["state"] == "failed"
    assert not uploaded.wants_training


def test_short_uploads_wait_for_more_talking(uploaded, monkeypatch, tmp_path):
    monkeypatch.setattr(voices, "LEAST_TRAINING_SECONDS", uploaded.seconds + 5)
    assert not uploaded.wants_training
    (uploaded.folder / "trained_fast.npz").write_bytes(b"from the shorter recording")
    longer = voices.add_recordings(uploaded, [tmp_path / "friend.wav"])
    assert longer.id == uploaded.id and longer.name == "Friend"
    assert longer.seconds > uploaded.seconds - 1 and longer.wants_training
    assert longer.trained("fast") is None
