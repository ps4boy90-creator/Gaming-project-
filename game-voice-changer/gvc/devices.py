"""Finding microphones, headphones and the virtual cable."""

from __future__ import annotations

from dataclasses import dataclass

from .windows import IS_WINDOWS

# What this app plays into, and what games then see as a microphone.
CABLE_PLAYBACK = "CABLE Input"
CABLE_MICROPHONE = "CABLE Output"


@dataclass(frozen=True)
class Device:
    index: int
    name: str
    is_default: bool


def refresh() -> None:
    """Look for newly plugged-in devices. Only call this while no audio is running."""
    import sounddevice as sd

    sd._terminate()
    sd._initialize()


def _list(kind: str) -> list[Device]:
    import sounddevice as sd

    try:
        apis = sd.query_hostapis()
        # Windows lists every device once per audio system; WASAPI is the fast, modern one.
        api = next((a for a in apis if "WASAPI" in a["name"]), None) if IS_WINDOWS else apis[sd.default.hostapi]
    except (sd.PortAudioError, IndexError):
        return []
    if api is None:
        return []
    default = api[f"default_{kind}_device"]
    found = []
    for index in api["devices"]:
        info = sd.query_devices(index)
        if info[f"max_{kind}_channels"] > 0:
            found.append(Device(index, info["name"], index == default))
    return found


def microphones() -> list[Device]:
    return [d for d in _list("input") if not d.name.lower().startswith(CABLE_MICROPHONE.lower())]


def headphones() -> list[Device]:
    return [d for d in _list("output") if "vb-audio" not in d.name.lower()]


def cable() -> Device | None:
    # "Hi-Fi CABLE Input" is a different product, so match from the start of the name.
    return next((d for d in _list("output") if d.name.lower().startswith(CABLE_PLAYBACK.lower())), None)


def choose(devices: list[Device], name: str) -> Device | None:
    """The remembered device if it is still there, else the system default, else the first."""
    return (
        next((d for d in devices if d.name == name), None)
        or next((d for d in devices if d.is_default), None)
        or (devices[0] if devices else None)
    )
