"""Where things live. Program files are read-only; everything else is in the user's data folder."""

from __future__ import annotations

import os
import sys
from pathlib import Path

APP_NAME = "Game Voice Changer"
APP_ID = "GameVoiceChanger"


def program_dir() -> Path:
    return Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent.parent))


def models_dir() -> Path:
    return Path(os.environ.get("GVC_MODELS", program_dir() / "models"))


def presets_dir() -> Path:
    return program_dir() / "presets"


def training_pause() -> Path:
    """While this file exists, training waits: the processor belongs to the live voice."""
    return data_dir() / "training.pause"


def data_dir() -> Path:
    if "GVC_DATA" in os.environ:
        base = Path(os.environ["GVC_DATA"])
    elif sys.platform == "win32":
        base = Path(os.environ["LOCALAPPDATA"]) / APP_ID
    else:
        base = Path.home() / ".local" / "share" / APP_ID
    base.mkdir(parents=True, exist_ok=True)
    return base


def command() -> list[str]:
    """How to start this program again."""
    return [sys.executable] if getattr(sys, "frozen", False) else [sys.executable, str(program_dir() / "main.py")]
