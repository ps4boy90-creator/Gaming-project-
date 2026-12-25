"""Windows-only pieces. Every function is a harmless no-op on other systems."""

from __future__ import annotations

import ctypes
import os
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
import zipfile
from pathlib import Path
from typing import Callable

IS_WINDOWS = sys.platform == "win32"
CABLE_PAGE = "https://vb-audio.com/Cable/"
CABLE_SIGNER = "BUREL VINCENT"      # the developer behind VB-Audio
CABLE_ZIP = "https://download.vb-audio.com/Download_CABLE/VBCABLE_Driver_Pack46.zip"


def stay_responsive() -> None:
    """Keep Windows from slowing this app down while a game has the focus."""
    if not IS_WINDOWS:
        return
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel32.GetCurrentProcess.restype = ctypes.c_void_p
    process = ctypes.c_void_p(kernel32.GetCurrentProcess())
    above_normal = 0x8000
    kernel32.SetPriorityClass(process, above_normal)

    class PowerThrottling(ctypes.Structure):
        _fields_ = [("version", ctypes.c_ulong), ("control", ctypes.c_ulong), ("state", ctypes.c_ulong)]

    execution_speed, ignore_timer_resolution = 1, 4
    setting = PowerThrottling(1, execution_speed | ignore_timer_resolution, 0)
    process_power_throttling = 4
    kernel32.SetProcessInformation(process, process_power_throttling, ctypes.byref(setting), ctypes.sizeof(setting))


def stay_in_background() -> None:
    """Only use processor time nothing else wants. For training."""
    if IS_WINDOWS:
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.GetCurrentProcess.restype = ctypes.c_void_p
        idle = 0x40
        kernel32.SetPriorityClass(ctypes.c_void_p(kernel32.GetCurrentProcess()), idle)
    else:
        os.nice(10)


def exit_with(parent: int) -> None:
    """End this process as soon as the process `parent` is gone, however that happened."""

    def watch():
        if IS_WINDOWS:
            kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
            kernel32.OpenProcess.restype = ctypes.c_void_p
            synchronize, forever = 0x00100000, 0xFFFFFFFF
            handle = kernel32.OpenProcess(synchronize, False, parent)
            if handle:
                kernel32.WaitForSingleObject(ctypes.c_void_p(handle), forever)
        else:
            while os.getppid() == parent:
                time.sleep(1)
        os._exit(1)

    threading.Thread(target=watch, daemon=True).start()


def raise_audio_thread_priority() -> None:
    """Register the calling thread as an audio thread, as music software does."""
    if IS_WINDOWS:
        avrt = ctypes.WinDLL("avrt")
        avrt.AvSetMmThreadCharacteristicsW.restype = ctypes.c_void_p
        avrt.AvSetMmThreadCharacteristicsW(ctypes.c_wchar_p("Pro Audio"), ctypes.byref(ctypes.c_ulong(0)))


# -- the default microphone -----------------------------------------------------------------


# Windows keeps separate defaults: games mostly use "console", voice chat apps "communications".
ROLES = (0, 1, 2)       # console, multimedia, communications


def default_microphones() -> list[str]:
    """Device id of the default microphone for each of ROLES ("" where there is none)."""
    if not IS_WINDOWS:
        return []
    from comtypes import COMError
    from pycaw.constants import EDataFlow
    from pycaw.pycaw import AudioUtilities

    enumerator = AudioUtilities.GetDeviceEnumerator()
    found = []
    for role in ROLES:
        try:
            found.append(enumerator.GetDefaultAudioEndpoint(EDataFlow.eCapture.value, role).GetId())
        except COMError:
            found.append("")
    return found


def microphone_id(name_part: str) -> str | None:
    if not IS_WINDOWS:
        return None
    from pycaw.constants import DEVICE_STATE, EDataFlow
    from pycaw.pycaw import AudioUtilities

    for device in AudioUtilities.GetAllDevices(EDataFlow.eCapture.value, DEVICE_STATE.ACTIVE.value):
        if name_part.lower() in (device.FriendlyName or "").lower():
            return device.id
    return None


def set_default_microphones(device_ids: list[str]) -> None:
    """Set the default microphone for each of ROLES. Empty ids are left as they are."""
    if not IS_WINDOWS:
        return
    from pycaw.constants import ERole
    from pycaw.pycaw import AudioUtilities

    failure = None
    for role, device_id in zip(ROLES, device_ids):
        if device_id:
            try:
                AudioUtilities.SetDefaultDevice(device_id, [ERole(role)])
            except Exception as error:      # keep going, so one bad entry does not block the others
                failure = error
    if failure:
        raise failure


def microphone_blocked() -> bool:
    """True if Windows privacy settings keep desktop apps away from the microphone.

    Only meaningful after opening a microphone failed: Windows also blocks it when the user's
    setting is missing altogether.
    """
    if not IS_WINDOWS:
        return False
    import winreg

    store = r"SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone"
    for root, key in ((winreg.HKEY_LOCAL_MACHINE, store), (winreg.HKEY_CURRENT_USER, store),
                      (winreg.HKEY_CURRENT_USER, store + r"\NonPackaged")):
        try:
            with winreg.OpenKey(root, key) as opened:
                if winreg.QueryValueEx(opened, "Value")[0] != "Allow":
                    return True
        except OSError:
            return True
    return False


# -- the virtual cable ----------------------------------------------------------------------


def install_cable(silent: bool = False) -> None:
    """Download VB-CABLE from its maker, check its signature and start its installer.

    Windows asks for permission before the installer runs.
    """
    folder = Path(tempfile.mkdtemp(prefix="vbcable-"))
    archive = folder / "vbcable.zip"
    request = urllib.request.Request(CABLE_ZIP, headers={"User-Agent": "voice-changer"})
    with urllib.request.urlopen(request, timeout=60) as source:
        archive.write_bytes(source.read())
    with zipfile.ZipFile(archive) as files:
        files.extractall(folder / "files")
    setup = folder / "files" / "VBCABLE_Setup_x64.exe"
    if CABLE_SIGNER not in signer(setup):
        raise RuntimeError("The VB-CABLE installer is not signed by its maker, so it was not started.")
    shell32 = ctypes.WinDLL("shell32")
    shell32.ShellExecuteW.restype = ctypes.c_void_p
    result = shell32.ShellExecuteW(None, "runas", str(setup), "-i -h" if silent else None, str(setup.parent), 1)
    if (result or 0) <= 32:
        raise RuntimeError("The VB-CABLE installer was not allowed to start.")


def signer(path: Path) -> str:
    """Subject of the file's digital signature, or "" if it has no valid one."""
    script = (
        "$s = Get-AuthenticodeSignature -LiteralPath $env:GVC_FILE; "
        "if ($s.Status -eq 'Valid') { $s.SignerCertificate.Subject } else { exit 3 }"
    )
    # A module path left by a newer PowerShell stops this one from loading its own modules.
    environment = {k: v for k, v in os.environ.items() if k.upper() != "PSMODULEPATH"}
    environment["GVC_FILE"] = str(path)
    powershell = Path(os.environ["SystemRoot"]) / "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe"
    done = subprocess.run(
        [str(powershell), "-NoProfile", "-NonInteractive", "-Command", script],
        capture_output=True, text=True, timeout=60, env=environment, creationflags=0x08000000,  # no console window
    )
    if done.returncode not in (0, 3) or done.stderr.strip():
        raise RuntimeError(f"Windows could not check the installer's signature: {done.stderr.strip()[:300]}")
    return done.stdout.strip()


# -- global hotkey --------------------------------------------------------------------------

HOTKEYS = {
    "Ctrl + Alt + V": (0x0001 | 0x0002, 0x56),
    "F6": (0, 0x75), "F7": (0, 0x76), "F8": (0, 0x77), "F9": (0, 0x78), "F10": (0, 0x79),
}


class Hotkey:
    """Calls `action` when the key is pressed anywhere in Windows, including in a game.

    Uses the ordinary RegisterHotKey call. It does not watch other keys or touch the game.
    """

    def __init__(self, name: str, action: Callable[[], None]):
        self.ok = False
        self._thread_id = 0
        if not IS_WINDOWS or name not in HOTKEYS:
            return
        ready = threading.Event()
        modifiers, key = HOTKEYS[name]

        def run():
            from ctypes import wintypes

            user32 = ctypes.WinDLL("user32")
            self._thread_id = ctypes.WinDLL("kernel32").GetCurrentThreadId()
            no_repeat = 0x4000
            self.ok = bool(user32.RegisterHotKey(None, 1, modifiers | no_repeat, key))
            ready.set()
            message = wintypes.MSG()
            while self.ok and user32.GetMessageW(ctypes.byref(message), None, 0, 0) > 0:
                if message.message == 0x0312:
                    action()
            user32.UnregisterHotKey(None, 1)

        threading.Thread(target=run, name="hotkey", daemon=True).start()
        ready.wait(2)

    def close(self) -> None:
        if self.ok:
            self.ok = False
            ctypes.WinDLL("user32").PostThreadMessageW(self._thread_id, 0x0012, 0, 0)
