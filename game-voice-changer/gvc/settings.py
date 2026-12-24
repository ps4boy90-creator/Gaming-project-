"""Choices that are remembered between runs."""

from __future__ import annotations

import json
from dataclasses import asdict, dataclass, fields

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
    restore_mic: str = ""               # set while our microphone is the default; empty = nothing to undo

    @classmethod
    def load(cls) -> "Settings":
        try:
            stored = json.loads((paths.data_dir() / "settings.json").read_text("utf-8"))
        except (OSError, ValueError):
            return cls()
        result = cls()
        for field in fields(cls):
            value = stored.get(field.name) if isinstance(stored, dict) else None
            default = getattr(result, field.name)
            if type(value) is type(default) or (field.name == "speech_level_db" and isinstance(value, (int, float))):
                setattr(result, field.name, value)
        return result

    def save(self) -> None:
        path = paths.data_dir() / "settings.json"
        temporary = path.with_suffix(".tmp")
        temporary.write_text(json.dumps(asdict(self), indent=1), "utf-8")
        temporary.replace(path)
