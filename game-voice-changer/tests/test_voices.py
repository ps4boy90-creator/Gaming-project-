import hashlib
import io

import av
import numpy as np
import pytest

from gvc import voices


def write(path, audio, rate, codec):
    with av.open(str(path), "w") as c:
        stream = c.add_stream(codec, rate=rate)
        stream.layout = "mono"
        fifo = av.AudioFifo()
        frame = av.AudioFrame.from_ndarray(audio[None].astype(np.float32), format="fltp", layout="mono")
        frame.sample_rate = rate
        for piece in av.AudioResampler(stream.format, "mono", rate).resample(frame):
            fifo.write(piece)
        size = stream.codec_context.frame_size or 1024
        while (piece := fifo.read(size, partial=True)) is not None:
            c.mux(stream.encode(piece))
        c.mux(stream.encode(None))


@pytest.mark.parametrize("name,codec", [("a.wav", "pcm_s16le"), ("a.m4a", "aac"), ("a.flac", "flac"), ("a.mp4", "aac")])
def test_reads_common_files(tmp_path, male, name, codec):
    write(tmp_path / name, male, 16000, codec)
    got = voices.read_audio(tmp_path / name)
    assert abs(len(got) - len(male)) < 4000 and abs(got.std() - male.std()) < 0.02


def test_rejects_files_that_are_not_audio(tmp_path):
    (tmp_path / "notes.mp3").write_text("hello")
    with pytest.raises(voices.VoiceError, match="could not be read"):
        voices.read_audio(tmp_path / "notes.mp3")


def test_pick_speech_drops_silence_and_sets_level(male):
    padded = np.concatenate([np.zeros(80000, np.float32), male * 0.05, np.zeros(80000, np.float32)])
    got = voices.pick_speech(padded)
    assert len(got) < len(male) + 8000
    assert abs(20 * np.log10(got.std()) + 23) < 1


@pytest.mark.parametrize("audio,message", [
    (np.zeros(16000 * 10, np.float32), "silent"),
    (np.random.default_rng(0).standard_normal(16000).astype(np.float32) * 0.1, "seconds of talking"),
])
def test_pick_speech_explains_bad_recordings(audio, message):
    with pytest.raises(voices.VoiceError, match=message):
        voices.pick_speech(audio)


def test_add_and_remove(tmp_path, male, monkeypatch):
    class FakeEncoder:
        def __init__(self, path): ...
        def embed(self, x): return np.arange(256, dtype=np.float32) / 256

    monkeypatch.setattr(voices, "SpeakerEncoder", FakeEncoder)
    write(tmp_path / "friend.m4a", male, 16000, "aac")
    made = voices.add_voice([tmp_path / "friend.m4a"], "Zoë / test")
    assert made.sample.exists() and [v.id for v in voices.load_all() if not v.builtin] == [made.id]
    (voices.user_dir() / "broken").mkdir()
    (voices.user_dir() / "broken" / "voice.json").write_text("{")
    assert made.id in [v.id for v in voices.load_all()]
    voices.remove_voice(made)
    assert all(v.builtin for v in voices.load_all())
    with pytest.raises(ValueError):
        voices.remove_voice(voices.load_all()[0])


class FakeResponse(io.BytesIO):
    status = 200


@pytest.fixture
def fake_download(monkeypatch):
    content = bytes(range(256)) * 4000
    monkeypatch.setattr(voices, "ENCODER_BYTES", len(content))
    monkeypatch.setattr(voices, "ENCODER_SHA256", hashlib.sha256(content).hexdigest())
    asked = []

    def urlopen(request, timeout):
        asked.append(request.get_header("Range"))
        start = int(asked[-1][6:-1]) if asked[-1] else 0
        response = FakeResponse(content[start:])
        response.status = 206 if start else 200
        return response

    monkeypatch.setattr(voices.urllib.request, "urlopen", urlopen)
    return content, asked


def test_download_resumes(fake_download):
    content, asked = fake_download
    part = voices.paths.data_dir() / "speaker.part"
    part.write_bytes(content[:5000])
    voices.download_encoder()
    assert asked == ["bytes=5000-"] and voices.encoder_ready()
    assert voices.encoder_path().read_bytes() == content


def test_download_refuses_a_damaged_file(fake_download):
    part = voices.paths.data_dir() / "speaker.part"
    part.write_bytes(b"x" * 5000)
    with pytest.raises(voices.VoiceError, match="damaged"):
        voices.download_encoder()
    assert not voices.encoder_ready() and not part.exists()


def test_other_people_in_a_recording_are_left_out(male):
    """Pieces 2 and 5 of six are somebody else."""
    class Encoder:
        calls = 0

        def embed(self, piece):
            Encoder.calls += 1
            own, other = np.eye(256, dtype=np.float32)[:2]
            noise = np.random.default_rng(Encoder.calls).standard_normal(256).astype(np.float32) * 0.03
            return (other if Encoder.calls in (2, 5) else own) + noise

    speech = np.concatenate([np.full(int(voices.PIECE_SECONDS * 16000), i, np.float32) for i in range(1, 7)])
    kept, embedding = voices.one_person(speech, Encoder())
    assert sorted(set(kept)) == [1, 3, 4, 6]
    assert embedding[0] > 0.9 and abs(embedding[1]) < 0.1


def test_long_sound_is_saved_in_blocks(tmp_path):
    """In one piece this overflows the stack on Windows and kills the program."""
    import soundfile as sf

    tone = np.sin(np.arange(48000 * 12) / 40).astype(np.float32) * 0.3
    voices.write_sound(tmp_path / "a.ogg", tone, 48000, format="OGG", subtype="VORBIS")
    voices.write_sound(tmp_path / "a.flac", tone, 48000)
    for name in ("a.ogg", "a.flac"):
        back, rate = sf.read(tmp_path / name, dtype="float32")
        assert rate == 48000 and len(back) == len(tone) and np.abs(back - tone).max() < 0.05
