import json

from gvc import paths
from gvc.settings import Settings


def test_round_trip():
    s = Settings(voice="x", pitch=3, speech_level_db=-31.5, restore_mics=["a", "b", ""])
    s.save()
    assert Settings.load() == s


def test_survives_damaged_or_foreign_files():
    path = paths.data_dir() / "settings.json"
    path.write_text("{not json")
    assert Settings.load() == Settings()
    path.write_text(json.dumps({"pitch": "high", "volume": 80, "unknown": 1, "hear_myself": 1}))
    assert Settings.load() == Settings(volume=80)
    path.write_text("[]")
    assert Settings.load() == Settings()
