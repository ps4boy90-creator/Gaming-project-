"""Choices that are remembered between runs."""

from __future__ import annotations

import json
from dataclasses import asdict, dataclass, field, fields

from . import paths


@dataclass
class Settings:
    voice: str = ""
    preset: str = "balanced"
    microphone: str = ""
    headphones: str = ""
    pitch: int = 0
    volume: int = 100
    threshold_db: int = -50
    hear_myself: bool = False
    take_over_mic: bool = True          # be the Windows default microphone while on
    hotkey: str = "Ctrl + Alt + V"
    speech_level_db: float | None = None
    usual_pitch: float = 0.0            # Hz; how high the user speaks, learned while talking
    # Default microphones to put back, one per Windows role. Filled only while ours is the default.
    restore_mics: list[str] = field(default_factory=list)

    @classmethod
    def load(cls) -> "Settings":
        try:
            stored = json.loads((paths.data_dir() / "settings.json").read_text("utf-8"))
        except (OSError, ValueError):
            return cls()
        result = cls()
        for item in fields(cls):
            value = stored.get(item.name) if isinstance(stored, dict) else None
            default = getattr(result, item.name)
            if type(value) is type(default) or (item.name == "speech_level_db" and isinstance(value, (int, float))):
                setattr(result, item.name, value)
        return result

    def save(self) -> None:
        path = paths.data_dir() / "settings.json"
        temporary = path.with_suffix(".tmp")
        temporary.write_text(json.dumps(asdict(self), indent=1), "utf-8")
        temporary.replace(path)
