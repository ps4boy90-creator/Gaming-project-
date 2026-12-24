"""Draw the app icon into build/app.ico."""

import os
import sys
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
root = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(root))

from PySide6.QtGui import QGuiApplication  # noqa: E402

from gvc.ui import draw_icon  # noqa: E402

app = QGuiApplication([])
(root / "build").mkdir(exist_ok=True)
if not draw_icon(256).save(str(root / "build" / "app.ico"), "ICO"):
    raise SystemExit("could not write the icon")
