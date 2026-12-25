# PyInstaller recipe:  pyinstaller --noconfirm packaging/app.spec   (run from the project folder)
import sys
from pathlib import Path

root = Path(SPECPATH).parent
sys.path.insert(0, str(root))

a = Analysis(
    [str(root / "main.py")],
    pathex=[str(root)],
    datas=[
        (str(root / "models"), "models"),
        (str(root / "presets"), "presets"),
        (str(root / "THIRD_PARTY.md"), "."),
        (str(root / "gvc" / "gpu_pack.json"), "gvc"),
    ],
    hiddenimports=["comtypes.stream"],
    excludes=["tkinter", "matplotlib", "scipy", "PIL", "onnx", "pytest", "PySide6.QtNetwork"],
)
exe = EXE(
    PYZ(a.pure), a.scripts, exclude_binaries=True, name="GameVoiceChanger", console=False,
    icon=str(root / "build" / "app.ico"),
)
COLLECT(exe, a.binaries, a.datas, name="GameVoiceChanger")
