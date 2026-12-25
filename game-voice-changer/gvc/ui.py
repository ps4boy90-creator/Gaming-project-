"""The app window."""

from __future__ import annotations

import json
import logging
import os
import subprocess
import sys
import traceback
from pathlib import Path
from typing import Callable

from PySide6.QtCore import QLockFile, QObject, QPointF, QRectF, QSize, Qt, QTimer, QUrl, Signal
from PySide6.QtGui import QColor, QDesktopServices, QIcon, QPainter, QPainterPath, QPalette, QPen, QPixmap
from PySide6.QtWidgets import (
    QApplication, QCheckBox, QComboBox, QDialog, QFileDialog, QFrame, QGridLayout, QHBoxLayout, QLabel, QLineEdit,
    QMessageBox, QProgressBar, QPushButton, QScrollArea, QSizePolicy, QSlider, QToolButton, QVBoxLayout, QWidget,
)

from . import devices, gpu, paths, voices, windows
from .engine import VoiceEngine
from .live import Controls, LiveSession
from .settings import Settings

log = logging.getLogger("gvc")

INK, PANEL, RAISED, LINE = "#12161b", "#1a2027", "#242c35", "#313b46"
TEXT, MUTED, ACCENT, ACCENT_TEXT, WARN, BAD = "#eef1f4", "#9aa6b2", "#ffb454", "#1d1405", "#ffd479", "#ff8577"

STYLE = f"""
* {{ font-family: "Segoe UI Variable Text", "Segoe UI", "DejaVu Sans"; font-size: 14px; color: {TEXT}; }}
QWidget#root, QDialog {{ background: {INK}; }}
QFrame#panel {{ background: {PANEL}; border-radius: 12px; }}
QFrame#notice {{ background: #33290f; border: 1px solid #6b5418; border-radius: 12px; }}
QLabel {{ background: transparent; }}
QLabel#title {{ font-size: 16px; font-weight: 600; }}
QLabel#state {{ font-size: 26px; font-weight: 600; }}
QLabel#muted {{ color: {MUTED}; }}
QLabel#error {{ color: {BAD}; }}
QPushButton {{ background: {RAISED}; border: 1px solid {LINE}; border-radius: 8px; padding: 8px 14px; }}
QPushButton:hover {{ border-color: {MUTED}; }}
QPushButton:focus, QToolButton:focus, QComboBox:focus, QLineEdit:focus {{ border: 1px solid {ACCENT}; }}
QPushButton:disabled {{ color: #66717d; }}
QPushButton#primary {{ background: {ACCENT}; color: {ACCENT_TEXT}; border-color: {ACCENT}; font-weight: 600; }}
QPushButton#primary:disabled {{ background: {RAISED}; color: #66717d; border-color: {LINE}; }}
QPushButton#power {{ font-size: 17px; font-weight: 600; padding: 14px 30px; border-radius: 10px; }}
QPushButton#left, QPushButton#right {{ padding: 8px 16px; }}
QPushButton#left {{ border-top-right-radius: 0; border-bottom-right-radius: 0; border-right: none; }}
QPushButton#right {{ border-top-left-radius: 0; border-bottom-left-radius: 0; }}
QPushButton#left:checked, QPushButton#right:checked {{ background: {TEXT}; color: {INK}; }}
QToolButton {{ background: transparent; border: 1px solid transparent; border-radius: 6px; padding: 5px; }}
QToolButton:hover {{ background: {LINE}; }}
QFrame#voice {{ background: transparent; border: 1px solid transparent; border-radius: 9px; }}
QFrame#voice:hover {{ background: {RAISED}; }}
QFrame#voice[chosen="true"] {{ background: {RAISED}; border: 1px solid {ACCENT}; }}
QFrame#voice:focus {{ border: 1px solid {TEXT}; }}
QComboBox, QLineEdit {{ background: {RAISED}; border: 1px solid {LINE}; border-radius: 8px; padding: 7px 10px; }}
QComboBox::drop-down {{ border: none; width: 26px; }}
QComboBox QAbstractItemView {{ background: {RAISED}; border: 1px solid {LINE}; selection-background-color: {LINE}; }}
QSlider::groove:horizontal {{ height: 4px; background: {LINE}; border-radius: 2px; }}
QSlider::sub-page:horizontal {{ background: {MUTED}; border-radius: 2px; }}
QSlider::handle:horizontal {{ width: 16px; height: 16px; margin: -6px 0; border-radius: 8px; background: {TEXT}; }}
QSlider::handle:horizontal:focus {{ background: {ACCENT}; }}
QCheckBox {{ spacing: 9px; padding: 2px 0; }}
QProgressBar {{ background: {LINE}; border: none; border-radius: 4px; height: 8px; }}
QProgressBar::chunk {{ background: {ACCENT}; border-radius: 4px; }}
QScrollArea, QScrollArea > QWidget > QWidget {{ background: transparent; border: none; }}
QScrollBar:vertical {{ background: transparent; width: 8px; }}
QScrollBar::handle:vertical {{ background: {LINE}; border-radius: 4px; min-height: 30px; }}
QScrollBar::add-line, QScrollBar::sub-line {{ height: 0; }}
"""

MODES = [("fast", "Fastest, about 0.35 s behind"), ("balanced", "Balanced, about 0.45 s behind"),
         ("quality", "Closest match, about 0.5 s behind")]


class Background(QObject):
    """Runs a function on another thread and reports back on the window's thread."""

    done = Signal(object)
    failed = Signal(str)
    progress = Signal(float)

    def __init__(self, parent: QObject, work: Callable[[], object]):
        super().__init__(parent)
        import threading

        def run():
            try:
                self.done.emit(work())
            except voices.VoiceError as error:
                self.failed.emit(str(error))
            except Exception as error:
                log.error("background work failed\n%s", traceback.format_exc())
                self.failed.emit(f"Something went wrong: {error}")

        self.start = threading.Thread(target=run, daemon=True).start


class Trainer(QObject):
    """Trains uploaded voices one after another, in a separate process, without being asked."""

    changed = Signal(str)       # id of the voice whose training moved on

    def __init__(self, parent: QObject):
        super().__init__(parent)
        self.voice: voices.Voice | None = None
        self.skip = ""          # id of a voice that is being changed right now
        self._process: subprocess.Popen | None = None
        self._seen: dict = {}
        self.wait(False)
        self._timer = QTimer(self)
        self._timer.timeout.connect(self._look)
        self._timer.start(1000)

    def wait(self, waiting: bool) -> None:
        """Hold training while the voice changer is on, so the game keeps its processor time."""
        if waiting:
            paths.training_pause().touch()
        else:
            paths.training_pause().unlink(missing_ok=True)

    def _look(self) -> None:
        if self._process is None:
            if paths.training_pause().exists():
                return
            self.voice = next((v for v in voices.load_all() if v.wants_training and v.id != self.skip), None)
            if self.voice:
                self._start()
            return
        status = self.voice.training
        if self._process.poll() is not None:
            # Training on the graphics card ends itself to make room for a game; it starts again later.
            if self._process.returncode and self.voice.wants_training:
                log.error("training of %s crashed (%s)", self.voice.id, self._process.returncode)
                self._after_crash(status)
            self._process = None
            self.changed.emit(self.voice.id)
        elif status != self._seen:
            self._seen = status
            self.changed.emit(self.voice.id)

    def _start(self) -> None:
        with open(paths.data_dir() / "training.log", "w") as output:
            self._process = subprocess.Popen(
                [*paths.command(), "--train", str(self.voice.folder), "--parent", str(os.getpid())],
                stdin=subprocess.DEVNULL, stdout=output, stderr=output,
                env={**os.environ, "GVC_NO_CARD": "1"} if self.voice.training.get("crashed") else None,
                creationflags=0x08000000 if windows.IS_WINDOWS else 0)      # no console window
        self.changed.emit(self.voice.id)

    def _after_crash(self, status: dict) -> None:
        """Try once more without the graphics card if that was in use, then leave it."""
        card = gpu.ready()
        again = card and not status.get("on_card") and not status.get("crashed")
        try:
            (self.voice.folder / "training.json").write_text(
                json.dumps({"crashed": True} if again else {"state": "failed", "on_card": card}), "utf-8")
        except OSError:
            pass        # the voice was removed meanwhile

    def stop(self) -> None:
        """Stop for now. Training continues from its last checkpoint the next time."""
        if self._process and self._process.poll() is None:
            self._process.kill()
            self._process.wait(5)
        self._process = None


def training_text(voice: voices.Voice) -> tuple[str, float | None]:
    """(what to show under the voice's name, progress from 0 to 1 while training)."""
    status = voice.training
    state = status.get("state")
    if voice.wants_training:
        done = float(status.get("done") or 0)
        if paths.training_pause().exists():
            return "Training continues when you turn off", done
        if not state:
            return "Waiting to train", 0.0
        left, where = status.get("total_left"), f" on your {status['card']}" if status.get("card") else ""
        return (f"Training{where}, {done:.0%}" + (f", {max(1, round(left / 60))} min left" if left else "")), done
    missing = voices.LEAST_TRAINING_SECONDS - voice.seconds
    if not voice.builtin and missing > 0:
        return f"Add {int(missing // 60)}:{int(missing % 60):02d} more talking to train", None
    if state == "failed":
        return "Training failed. Works, but less alike", None
    if voice.studio and status.get("card"):
        return f"Trained on your {status['card']}", None
    if state == "done":
        improved = any(r.get("improved") for r in status.get("results", {}).values())
        return ("Trained voice" if improved else "Trained, kept first version"), None
    return voice.note, None


def app_icon() -> QIcon:
    icon = QIcon()
    for size in (16, 24, 32, 48, 64, 128, 256):
        icon.addPixmap(draw_icon(size))
    return icon


def draw_icon(size: int) -> QPixmap:
    """Two sound waves: a low, slow one turning into a high, quick one."""
    pixmap = QPixmap(size, size)
    pixmap.fill(Qt.transparent)
    p = QPainter(pixmap)
    p.setRenderHint(QPainter.Antialiasing)
    p.setBrush(QColor(PANEL))
    p.setPen(Qt.NoPen)
    p.drawRoundedRect(QRectF(0, 0, size, size), size * 0.22, size * 0.22)
    heights = (0.34, 0.62, 0.34, 0.5, 0.24)
    for i, height in enumerate(heights):
        p.setBrush(QColor(MUTED if i < 2 else ACCENT))
        width, x = size * 0.1, size * (0.16 + i * 0.145)
        p.drawRoundedRect(QRectF(x, size * (0.5 - height / 2), width, size * height), width / 2, width / 2)
    p.end()
    return pixmap


def glyph(kind: str) -> QIcon:
    pixmap = QPixmap(32, 32)
    pixmap.fill(Qt.transparent)
    p = QPainter(pixmap)
    p.setRenderHint(QPainter.Antialiasing)
    if kind == "play":
        path = QPainterPath(QPointF(10, 7))
        path.lineTo(25, 16)
        path.lineTo(10, 25)
        path.closeSubpath()
        p.fillPath(path, QColor(TEXT))
    elif kind == "stop":
        p.fillRect(QRectF(9, 9, 14, 14), QColor(TEXT))
    elif kind == "add":
        p.setPen(QPen(QColor(TEXT), 2.6, Qt.SolidLine, Qt.RoundCap))
        p.drawLine(16, 8, 16, 24)
        p.drawLine(8, 16, 24, 16)
    else:
        p.setPen(QPen(QColor(MUTED), 2.6, Qt.SolidLine, Qt.RoundCap))
        p.drawLine(9, 9, 23, 23)
        p.drawLine(23, 9, 9, 23)
    p.end()
    return QIcon(pixmap)


def dark_palette() -> QPalette:
    """Colours for the parts the style sheet leaves to Qt, such as tick boxes."""
    palette = QPalette()
    for role, color in ((QPalette.Window, INK), (QPalette.Base, RAISED), (QPalette.Button, RAISED),
                        (QPalette.WindowText, TEXT), (QPalette.Text, TEXT), (QPalette.ButtonText, TEXT),
                        (QPalette.Highlight, ACCENT), (QPalette.HighlightedText, ACCENT_TEXT),
                        (QPalette.Accent, ACCENT), (QPalette.PlaceholderText, MUTED)):
        palette.setColor(role, QColor(color))
    return palette


class Check(QCheckBox):
    """A tick box that is easy to read on the dark background."""

    def paintEvent(self, event) -> None:
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        top = (self.height() - 18) / 2
        box = QRectF(1, top, 18, 18)
        p.setPen(QPen(QColor(TEXT if self.hasFocus() else ACCENT if self.isChecked() else MUTED), 1.5))
        p.setBrush(QColor(ACCENT if self.isChecked() else RAISED))
        p.drawRoundedRect(box, 5, 5)
        if self.isChecked():
            p.setPen(QPen(QColor(ACCENT_TEXT), 2.2, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
            p.drawPolyline([QPointF(5.5, top + 9.5), QPointF(8.8, top + 12.6), QPointF(14.6, top + 5.8)])
        p.setPen(QColor(TEXT if self.isEnabled() else MUTED))
        p.drawText(self.rect().adjusted(28, 0, 0, 0), Qt.AlignVCenter | Qt.AlignLeft, self.text())

    def sizeHint(self) -> QSize:
        return QSize(32 + self.fontMetrics().horizontalAdvance(self.text()), 24)

    def hitButton(self, position) -> bool:
        return self.rect().contains(position)


class Combo(QComboBox):
    def __init__(self):
        super().__init__()
        self.setSizeAdjustPolicy(QComboBox.AdjustToMinimumContentsLengthWithIcon)
        self.setMinimumContentsLength(20)

    def paintEvent(self, event) -> None:
        super().paintEvent(event)
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        p.setPen(QPen(QColor(MUTED), 1.8, Qt.SolidLine, Qt.RoundCap, Qt.RoundJoin))
        x, y = self.width() - 19, self.height() / 2
        p.drawPolyline([QPointF(x - 4, y - 2), QPointF(x, y + 2), QPointF(x + 4, y - 2)])


class Meter(QWidget):
    """A level bar, optionally with a mark at the sensitivity setting."""

    def __init__(self, label: str):
        super().__init__()
        self.setAccessibleName(label)
        self.setFixedHeight(8)
        self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)
        self.level, self.mark = -80.0, None

    def show_level(self, db: float, mark: float | None = None) -> None:
        self.level, self.mark = db, mark
        self.update()

    def paintEvent(self, event) -> None:
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        p.setPen(Qt.NoPen)
        area = QRectF(self.rect())
        p.setBrush(QColor(LINE))
        p.drawRoundedRect(area, 4, 4)
        part = lambda db: min(1.0, max(0.0, (db + 70) / 65))
        width = area.width() * part(self.level)
        if width > 2:
            counted = self.mark is None or self.level >= self.mark
            p.setBrush(QColor(ACCENT if counted else MUTED))
            p.drawRoundedRect(QRectF(0, 0, width, area.height()), 4, 4)
        if self.mark is not None:
            p.fillRect(QRectF(area.width() * part(self.mark) - 1, 0, 2, area.height()), QColor(TEXT))


class VoiceRow(QFrame):
    chosen = Signal(object)
    play = Signal(object)
    remove = Signal(object)
    extend = Signal(object)

    def __init__(self, voice: voices.Voice):
        super().__init__()
        self.voice = voice
        self.setObjectName("voice")
        self.setFocusPolicy(Qt.StrongFocus)
        self.setCursor(Qt.PointingHandCursor)
        self.setAccessibleName(f"{voice.name}, {voice.note}")
        row = QHBoxLayout(self)
        row.setContentsMargins(12, 8, 6, 8)
        row.setSpacing(2)
        words = QVBoxLayout()
        words.setSpacing(1)
        name = QLabel(voice.name)
        name.setStyleSheet("font-weight: 600;")
        note = QLabel(voice.note)
        note.setObjectName("muted")
        note.setWordWrap(True)
        note.setStyleSheet(f"font-size: 12px; color: {MUTED};")
        words.addWidget(name)
        words.addWidget(note)
        self._note = note
        self._bar = QProgressBar()
        self._bar.setTextVisible(False)
        self._bar.setFixedHeight(4)
        self._bar.setRange(0, 1000)
        words.addWidget(self._bar)
        self.show_training()
        row.addLayout(words, 1)
        self.play_button = self._button("play", f"Listen to {voice.name}", self.play)
        row.addWidget(self.play_button)
        if not voice.builtin:
            row.addWidget(self._button("add", f"Add more recordings of {voice.name}", self.extend))
            row.addWidget(self._button("remove", f"Remove {voice.name}", self.remove))

    def _button(self, icon: str, tip: str, signal) -> QToolButton:
        button = QToolButton()
        button.setIcon(glyph(icon))
        button.setIconSize(QSize(16, 16))
        button.setToolTip(tip)
        button.setAccessibleName(tip)
        button.clicked.connect(lambda: signal.emit(self.voice))
        return button

    def show_training(self) -> None:
        text, done = training_text(self.voice)
        self._note.setText(text)
        self.setAccessibleName(f"{self.voice.name}, {text}")
        self._bar.setVisible(done is not None)
        self._bar.setValue(int((done or 0) * 1000))

    def set_chosen(self, chosen: bool) -> None:
        self.setProperty("chosen", "true" if chosen else "false")
        self.style().unpolish(self)
        self.style().polish(self)

    def mousePressEvent(self, event) -> None:
        self.chosen.emit(self.voice)

    def keyPressEvent(self, event) -> None:
        if event.key() in (Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space):
            self.chosen.emit(self.voice)
        else:
            super().keyPressEvent(event)


class AddVoiceDialog(QDialog):
    def __init__(self, parent: QWidget, sources: list[Path], more_of: voices.Voice | None = None):
        super().__init__(parent)
        self.sources, self.voice, self.more_of = sources, None, more_of
        source = sources[0]
        self.setWindowTitle(f"Add recordings of {more_of.name}" if more_of else "Upload a voice")
        self.setMinimumWidth(440)
        box = QVBoxLayout(self)
        box.setContentsMargins(22, 20, 22, 20)
        box.setSpacing(12)
        box.addWidget(QLabel(f"Recording: {source.name}" if len(sources) == 1 else f"{len(sources)} recordings"))
        box.addWidget(QLabel("Name"))
        self.name = QLineEdit(more_of.name if more_of else source.stem.replace("_", " ")[:40])
        self.name.setReadOnly(more_of is not None)
        self.name.setMaxLength(40)
        self.name.selectAll()
        box.addWidget(self.name)
        tip = QLabel(f"You can use the voice right away. With {voices.LEAST_TRAINING_SECONDS:.0f} seconds of talking or more, "
                     "the app also trains itself on it and gets closer. The more talking the closer: 5 minutes is best. "
                     "Avoid music and noise; other people in the recording are left out.")
        tip.setObjectName("muted")
        tip.setWordWrap(True)
        box.addWidget(tip)
        self.allowed = Check("I have this person's permission to use their voice")
        box.addWidget(self.allowed)
        self.message = QLabel()
        self.message.setWordWrap(True)
        self.message.setObjectName("muted")
        if not voices.encoder_ready():
            self.message.setText("The first voice you add needs a one-time 353 MB download.")
        box.addWidget(self.message)
        self.bar = QProgressBar()
        self.bar.setTextVisible(False)
        self.bar.hide()
        box.addWidget(self.bar)
        buttons = QHBoxLayout()
        buttons.addStretch()
        self.cancel = QPushButton("Cancel")
        self.cancel.clicked.connect(self.reject)
        self.add = QPushButton("Add recordings" if more_of else "Add voice")
        self.add.setObjectName("primary")
        self.add.setDefault(True)
        self.add.clicked.connect(self._start)
        buttons.addWidget(self.cancel)
        buttons.addWidget(self.add)
        box.addLayout(buttons)
        self.allowed.toggled.connect(self._refresh)
        self.name.textChanged.connect(self._refresh)
        self._busy = False
        self._refresh()

    def _refresh(self) -> None:
        self.add.setEnabled(not self._busy and self.allowed.isChecked() and bool(self.name.text().strip()))

    def _say(self, text: str, error: bool = False) -> None:
        self.message.setStyleSheet(f"color: {BAD if error else MUTED};")
        self.message.setText(text)

    def _start(self) -> None:
        self._busy = True
        self._refresh()
        self.name.setEnabled(False)
        self.allowed.setEnabled(False)
        self.bar.show()
        name = self.name.text().strip()

        def work():
            if not voices.encoder_ready():
                voices.download_encoder(self.task.progress.emit)
            self.task.progress.emit(-1)
            if self.more_of:
                return voices.add_recordings(self.more_of, self.sources)
            return voices.add_voice(self.sources, name)

        self.task = Background(self, work)
        self.task.progress.connect(self._progress)
        self.task.done.connect(self._finished)
        self.task.failed.connect(self._failed)
        self.task.start()

    def _progress(self, part: float) -> None:
        if part < 0:
            self.bar.setRange(0, 0)
            self._say("Learning the voice…")
        else:
            self.bar.setRange(0, 1000)
            self.bar.setValue(int(part * 1000))
            self._say(f"Downloading the voice-analysis model: {part * 353:.0f} of 353 MB. Only needed once.")

    def _finished(self, voice) -> None:
        self.voice = voice
        self.accept()

    def _failed(self, message: str) -> None:
        self._busy = False
        self.bar.hide()
        self.name.setEnabled(True)
        self.allowed.setEnabled(True)
        self._refresh()
        self._say(message, error=True)


class Window(QWidget):
    toggled_by_key = Signal()

    def __init__(self, settings: Settings):
        super().__init__()
        self.settings = settings
        self.controls = Controls()
        self.engine = None              # the converter in use: a VoiceEngine or an rvc_live.StudioEngine
        self._engine_key: tuple[str, str] | None = None
        self._engines: dict[str, tuple[str, object]] = {}       # kind -> (preset, engine)
        self._card_trouble = False      # the graphics card let us down; stay with the light converter
        self.session: LiveSession | None = None
        self.hotkey: windows.Hotkey | None = None
        self.trainer = Trainer(self)
        self.trainer.changed.connect(self._training_moved)
        self.voices: list[voices.Voice] = []
        self.rows: list[VoiceRow] = []
        self.playing: VoiceRow | None = None
        self._loading: tuple[str, str] | None = None
        self.is_default = False         # is our microphone the Windows default right now?
        self.setObjectName("root")
        self.setAttribute(Qt.WA_StyledBackground)
        self.setWindowTitle(paths.APP_NAME)
        self.setAcceptDrops(True)
        self.resize(940, 700)
        self.setMinimumSize(820, 600)
        self._build()
        self._load_voices()
        self._find_devices()
        self._apply_controls()
        self._set_hotkey()
        self._load_engine()
        self.toggled_by_key.connect(self._flip)
        self.timer = QTimer(self)
        self.timer.timeout.connect(self._tick)
        self.timer.start(50)

    # -- layout --------------------------------------------------------------------------

    def _build(self) -> None:
        outer = QHBoxLayout(self)
        outer.setContentsMargins(16, 16, 16, 16)
        outer.setSpacing(14)
        outer.addWidget(self._build_voices())
        right = QVBoxLayout()
        right.setSpacing(14)
        self.notice = self._build_notice()
        right.addWidget(self.notice)
        self.card_notice = self._build_card_notice()
        right.addWidget(self.card_notice)
        right.addWidget(self._build_main())
        right.addWidget(self._build_options(), 1)
        outer.addLayout(right, 1)

    def _build_voices(self) -> QWidget:
        panel = QFrame(objectName="panel")
        panel.setFixedWidth(276)
        box = QVBoxLayout(panel)
        box.setContentsMargins(12, 14, 12, 12)
        title = QLabel("Voices", objectName="title")
        title.setContentsMargins(6, 0, 0, 2)
        box.addWidget(title)
        area = QScrollArea()
        area.setWidgetResizable(True)
        area.setHorizontalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        holder = QWidget()
        self.voice_box = QVBoxLayout(holder)
        self.voice_box.setContentsMargins(0, 0, 4, 0)
        self.voice_box.setSpacing(3)
        self.voice_box.addStretch()
        area.setWidget(holder)
        box.addWidget(area, 1)
        add = QPushButton("Upload a voice")
        add.clicked.connect(lambda: self._pick_file())
        box.addWidget(add)
        return panel

    def _build_notice(self) -> QWidget:
        panel = QFrame(objectName="notice")
        box = QVBoxLayout(panel)
        box.setContentsMargins(18, 14, 18, 14)
        title = QLabel("One-time setup: install the virtual microphone")
        title.setStyleSheet("font-weight: 600;")
        box.addWidget(title)
        self.notice_text = QLabel(
            "Games need a microphone to listen to. VB-CABLE is a free driver that provides one. "
            "Press Install, choose “Install Driver” in the window that opens, then restart your PC."
        )
        self.notice_text.setWordWrap(True)
        box.addWidget(self.notice_text)
        row = QHBoxLayout()
        self.install = QPushButton("Install VB-CABLE", objectName="primary")
        self.install.clicked.connect(self._install_cable)
        page = QPushButton("Open its website")
        page.clicked.connect(lambda: QDesktopServices.openUrl(QUrl(windows.CABLE_PAGE)))
        again = QPushButton("Check again")
        again.clicked.connect(self._recheck)
        for button in (self.install, page, again):
            row.addWidget(button)
        row.addStretch()
        box.addLayout(row)
        return panel

    def _build_card_notice(self) -> QWidget:
        """Offers the one-time setup for the graphics card. Shown once a suitable card is found."""
        panel = QFrame(objectName="notice")
        box = QVBoxLayout(panel)
        box.setContentsMargins(18, 14, 18, 14)
        self.card_title = QLabel()
        self.card_title.setStyleSheet("font-weight: 600;")
        self.card_text = QLabel()
        self.card_text.setWordWrap(True)
        self.card_bar = QProgressBar()
        self.card_bar.setTextVisible(False)
        self.card_bar.setRange(0, 1000)
        self.card_bar.hide()
        row = QHBoxLayout()
        self.card_go = QPushButton("Set it up", objectName="primary")
        self.card_go.clicked.connect(self._set_up_card)
        self.card_later = QPushButton("Not now")
        self.card_later.clicked.connect(panel.hide)
        row.addWidget(self.card_go)
        row.addWidget(self.card_later)
        row.addStretch()
        for item in (self.card_title, self.card_text, self.card_bar):
            box.addWidget(item)
        box.addLayout(row)
        panel.hide()
        if not gpu.ready():
            self.card_task = Background(self, gpu.card)
            self.card_task.done.connect(self._offer_card)
            self.card_task.start()
        return panel

    def _offer_card(self, card) -> None:
        if card is None:
            return
        self.card_title.setText(f"Your {card.name} can train better voices")
        size = gpu.download_bytes() / 1e9
        self.card_text.setText(card.problem or (
            f"One-time setup: a {size:.1f} GB download from PyTorch, NVIDIA and Hugging Face. After that, the app "
            "trains every uploaded voice on your graphics card by itself. Words come out clearer and the sound is fuller."))
        self.card_go.setVisible(not card.problem)
        self.card_notice.show()

    def _set_up_card(self) -> None:
        self.card_go.setEnabled(False)
        self.card_later.hide()
        self.card_bar.show()
        task = self.card_task = Background(self, lambda: gpu.install(self.card_task.progress.emit))

        def progress(part: float) -> None:
            self.card_bar.setValue(int(part * 1000))
            size = gpu.download_bytes() / 1e9
            self.card_text.setText(f"Downloading: {part / 0.9 * size:.1f} of {size:.1f} GB. You can keep using the app."
                                   if part < 0.9 else "Unpacking…")

        def failed(message: str) -> None:
            self.card_go.setEnabled(True)
            self.card_go.setText("Try again")
            self.card_bar.hide()
            self.card_text.setText(message)

        def done(_) -> None:
            self.card_bar.hide()
            self.card_go.hide()
            self.card_title.setText("Your graphics card is ready")
            self.card_text.setText("Voices you upload are now trained on it. Voices you already have get trained again, one by one.")
            self.card_later.setText("OK")
            self.card_later.show()

        task.progress.connect(progress)
        task.failed.connect(failed)
        task.done.connect(done)
        task.start()

    def _build_main(self) -> QWidget:
        panel = QFrame(objectName="panel")
        box = QVBoxLayout(panel)
        box.setContentsMargins(22, 18, 22, 20)
        box.setSpacing(12)
        top = QHBoxLayout()
        words = QVBoxLayout()
        words.setSpacing(2)
        self.state = QLabel("Off", objectName="state")
        self.detail = QLabel(objectName="muted")
        self.detail.setWordWrap(True)
        words.addWidget(self.state)
        words.addWidget(self.detail)
        top.addLayout(words, 1)
        self.power = QPushButton("Turn on", objectName="power")
        self.power.clicked.connect(self._toggle_power)
        top.addWidget(self.power, 0, Qt.AlignTop)
        box.addLayout(top)

        meters = QGridLayout()
        meters.setHorizontalSpacing(14)
        self.meter_in, self.meter_out = Meter("Your microphone level"), Meter("Converted voice level")
        for row, (name, meter) in enumerate((("You", self.meter_in), ("Your game hears", self.meter_out))):
            label = QLabel(name, objectName="muted")
            meters.addWidget(label, row, 0)
            meters.addWidget(meter, row, 1)
        meters.setColumnStretch(1, 1)
        box.addLayout(meters)

        switch = QHBoxLayout()
        switch.setSpacing(0)
        self.use_changed = QPushButton("Changed voice", objectName="left", checkable=True, checked=True)
        self.use_real = QPushButton("My real voice", objectName="right", checkable=True)
        self.use_changed.clicked.connect(lambda: self._set_changed(True))
        self.use_real.clicked.connect(lambda: self._set_changed(False))
        switch.addWidget(self.use_changed)
        switch.addWidget(self.use_real)
        self.key_hint = QLabel(objectName="muted")
        self.key_hint.setContentsMargins(14, 0, 0, 0)
        switch.addWidget(self.key_hint)
        switch.addStretch()
        box.addLayout(switch)
        return panel

    def _build_options(self) -> QWidget:
        panel = QFrame(objectName="panel")
        grid = QGridLayout(panel)
        grid.setContentsMargins(22, 18, 22, 18)
        grid.setHorizontalSpacing(16)
        grid.setVerticalSpacing(11)
        grid.setColumnStretch(1, 1)
        self._grid_row = 0

        def add(label: str, widget: QWidget, value: QLabel | None = None):
            name = QLabel(label)
            name.setBuddy(widget)
            widget.setAccessibleName(label)
            grid.addWidget(name, self._grid_row, 0)
            grid.addWidget(widget, self._grid_row, 1, 1, 1 if value else 2)
            if value:
                value.setMinimumWidth(92)
                value.setAlignment(Qt.AlignRight | Qt.AlignVCenter)
                grid.addWidget(value, self._grid_row, 2)
            self._grid_row += 1

        def slider(low: int, high: int, value: int, step: int) -> QSlider:
            bar = QSlider(Qt.Horizontal)
            bar.setRange(low, high)
            bar.setValue(value)
            bar.setSingleStep(step)
            bar.setPageStep(step * 2)
            return bar

        s = self.settings
        self.mic = Combo()
        self.mic.activated.connect(self._mic_chosen)
        add("Microphone", self.mic)
        self.mode = Combo()
        for key, text in MODES:
            self.mode.addItem(text, key)
        self.mode.setCurrentIndex(max(0, self.mode.findData(s.preset)))
        self.mode.activated.connect(self._mode_chosen)
        add("Speed", self.mode)
        self.pitch, self.pitch_value = slider(-6, 6, s.pitch, 1), QLabel(objectName="muted")
        self.pitch.valueChanged.connect(self._sliders_moved)
        add("Voice pitch", self.pitch, self.pitch_value)
        self.volume, self.volume_value = slider(20, 200, s.volume, 5), QLabel(objectName="muted")
        self.volume.valueChanged.connect(self._sliders_moved)
        add("Volume in game", self.volume, self.volume_value)
        self.threshold, self.threshold_value = slider(-70, -20, s.threshold_db, 1), QLabel(objectName="muted")
        self.threshold.setToolTip("Sounds quieter than this are not sent. Move right if your keyboard or fan gets through.")
        self.threshold.valueChanged.connect(self._sliders_moved)
        add("Ignore noise below", self.threshold, self.threshold_value)
        self.key = Combo()
        self.key.addItems([*windows.HOTKEYS, "None"])
        self.key.setCurrentText(s.hotkey)
        self.key.activated.connect(self._key_chosen)
        add("Voice switch key", self.key)

        listen = QHBoxLayout()
        self.hear = Check("Hear myself in")
        self.hear.setChecked(s.hear_myself)
        self.hear.toggled.connect(self._hear_toggled)
        self.phones = Combo()
        self.phones.setAccessibleName("Headphones")
        self.phones.activated.connect(self._phones_chosen)
        listen.setSpacing(12)
        listen.addWidget(self.hear)
        listen.addWidget(self.phones, 1)
        grid.addLayout(listen, self._grid_row, 0, 1, 3)
        self._grid_row += 1
        self.take_over = Check("Use this as the Windows microphone while it is on")
        self.take_over.setToolTip("Games set to the default microphone then pick it up by themselves. "
                                  "Your own microphone is put back when you turn this off.")
        self.take_over.setChecked(s.take_over_mic)
        self.take_over.toggled.connect(self._take_over_toggled)
        grid.addWidget(self.take_over, self._grid_row, 0, 1, 3)
        grid.setRowStretch(self._grid_row + 1, 1)
        return panel

    # -- voices --------------------------------------------------------------------------

    def _load_voices(self) -> None:
        for row in self.rows:
            row.setParent(None)
            row.deleteLater()
        self.voices, self.rows, self.playing = voices.load_all(), [], None
        for i, voice in enumerate(self.voices):
            row = VoiceRow(voice)
            row.chosen.connect(self._choose_voice)
            row.play.connect(self._play_sample)
            row.remove.connect(self._remove_voice)
            row.extend.connect(self._pick_file)
            self.voice_box.insertWidget(i, row)
            self.rows.append(row)
        self._choose_voice(self.voice)

    @property
    def voice(self) -> voices.Voice | None:
        return next((v for v in self.voices if v.id == self.settings.voice), self.voices[0] if self.voices else None)

    def _choose_voice(self, voice: voices.Voice | None) -> None:
        if voice is None:
            return
        self.settings.voice = voice.id
        for row in self.rows:
            row.set_chosen(row.voice.id == voice.id)
        if self.engine and (self._engine_key == self._wanted_engine() or self._engine_key[0] == "light"):
            self._load_voice_into_engine(voice)     # the light converter bridges the time until the other is loaded
        self._load_engine()
        self._show_state()

    def _load_voice_into_engine(self, voice: voices.Voice) -> None:
        if self._engine_key[0] == "studio":
            stamp = (id(self.engine), voice.id, voice.studio.stat().st_mtime)
            if stamp != self._in_engine:
                self.engine.set_voice(voice.studio)
                self._in_engine = stamp
            return
        trained = voice.trained(self.engine.p.decoder)
        stamp = (id(self.engine), voice.id, trained.stat().st_mtime if trained else None)
        if stamp == self._in_engine:
            return
        try:
            self.engine.set_voice(voice.embedding, trained)
        except Exception as error:      # a damaged file must not cost the user the voice
            log.error("trained voice could not be loaded: %s", error)
            self.engine.set_voice(voice.embedding)
        self._in_engine = stamp

    _in_engine = None

    def _show_training(self) -> None:
        for row in self.rows:
            row.show_training()

    def _training_moved(self, voice_id: str) -> None:
        self._show_training()
        if self.engine and self.voice and self.voice.id == voice_id:
            self._choose_voice(self.voice)      # switches by itself once training is done

    def _play_sample(self, voice: voices.Voice) -> None:
        import sounddevice as sd
        import soundfile as sf

        row = next(r for r in self.rows if r.voice.id == voice.id)
        was = self.playing
        self._stop_sample()
        if was is row:
            return
        try:
            audio, rate = sf.read(voice.sample, dtype="float32")
            device = self.phones.currentData()
            extra = sd.WasapiSettings(auto_convert=True) if windows.IS_WINDOWS and device is not None else None
            sd.play(audio, rate, device=device, extra_settings=extra)
        except Exception as error:
            log.error("sample playback failed: %s", error)
            self._warn(f"The sample could not be played: {error}")
            return
        self.playing = row
        row.play_button.setIcon(glyph("stop"))
        QTimer.singleShot(int(len(audio) / rate * 1000) + 200, lambda: self.playing is row and self._stop_sample())

    def _stop_sample(self) -> None:
        import sounddevice as sd

        if self.playing:
            sd.stop()
            self.playing.play_button.setIcon(glyph("play"))
            self.playing = None

    def _pick_file(self, more_of: voices.Voice | None = None) -> None:
        kinds = " ".join(f"*.{ending}" for ending in voices.AUDIO_TYPES)
        found, _ = QFileDialog.getOpenFileNames(
            self, "Choose one or more recordings of the same person", "", f"Audio and video ({kinds});;All files (*)")
        if found:
            self._add_voice([Path(path) for path in found], more_of)

    def _add_voice(self, sources: list[Path], more_of: voices.Voice | None = None) -> None:
        if more_of:
            self.trainer.skip = more_of.id
            if self.trainer.voice and self.trainer.voice.id == more_of.id:
                self.trainer.stop()     # it would be learning from an outdated recording
        dialog = AddVoiceDialog(self, sources, more_of)
        if dialog.exec() == QDialog.Accepted and dialog.voice:
            self.settings.voice = dialog.voice.id
            self._load_voices()
        self.trainer.skip = ""

    def _remove_voice(self, voice: voices.Voice) -> None:
        answer = QMessageBox.question(self, "Remove voice", f"Remove “{voice.name}” from this PC?")
        if answer == QMessageBox.Yes:
            self._stop_sample()
            if self.trainer.voice and self.trainer.voice.id == voice.id:
                self.trainer.stop()
            voices.remove_voice(voice)
            self._load_voices()

    def dragEnterEvent(self, event) -> None:
        if any(url.isLocalFile() for url in event.mimeData().urls()):
            event.acceptProposedAction()

    def dropEvent(self, event) -> None:
        sources = [Path(url.toLocalFile()) for url in event.mimeData().urls() if url.isLocalFile()]
        QTimer.singleShot(0, lambda: self._add_voice(sources))

    # -- devices -------------------------------------------------------------------------

    def _find_devices(self) -> None:
        for box, found, name in ((self.mic, devices.microphones(), self.settings.microphone),
                                 (self.phones, devices.headphones(), self.settings.headphones)):
            box.clear()
            for device in found:
                box.addItem(device.name, device.index)
            chosen = devices.choose(found, name)
            if chosen:
                box.setCurrentIndex(found.index(chosen))
            else:
                box.addItem("None found", None)
        self.cable = devices.cable()
        self.notice.setVisible(self.cable is None)
        self._show_state()

    def _recheck(self) -> None:
        self._stop_sample()
        running = self.session is not None
        self._turn_off()
        devices.refresh()
        self._find_devices()
        if self.cable is None:
            self.notice_text.setText("VB-CABLE was not found yet. If you just installed it, restart your PC and open this app again.")
        elif running:
            self._turn_on()

    def _install_cable(self) -> None:
        self.install.setEnabled(False)
        self.notice_text.setText("Downloading VB-CABLE from vb-audio.com…")
        self.install_task = Background(self, windows.install_cable)

        def finish(text: str):
            self.install.setEnabled(True)
            self.notice_text.setText(text)

        self.install_task.done.connect(lambda _: finish(
            "Choose “Install Driver” in the VB-CABLE window. When it says it is done, restart your PC."))
        self.install_task.failed.connect(lambda message: finish(f"{message} You can also get it from its website."))
        self.install_task.start()

    # -- engine and session --------------------------------------------------------------

    def _wanted_engine(self) -> tuple[str, str]:
        voice = self.voice
        studio = voice is not None and voice.studio is not None and gpu.ready() and not self._card_trouble
        return "studio" if studio else "light", self.settings.preset

    def _load_engine(self) -> None:
        """Get the converter that the chosen voice and speed need. The current one keeps running until then."""
        key = kind, preset = self._wanted_engine()
        if key in (self._engine_key, self._loading):
            return
        if self._engines.get(kind, ("",))[0] == preset:
            self._use_engine(key, self._engines[kind][1])
            return
        self._loading = key
        self._show_state()
        voice = self.voice

        def work():
            if kind == "light":
                engine = VoiceEngine(paths.models_dir(), preset)
            else:
                card = gpu.device()
                if card is None:
                    raise RuntimeError("PyTorch cannot use the graphics card")
                from .rvc_live import StudioEngine
                from .rvc_training import Listener

                old = self._engines.get("studio")
                engine = StudioEngine(old[1]._listener if old else Listener(gpu.models(), card), preset)
                engine.set_voice(voice.studio)
            engine.warm_up()
            return key, engine

        task = self.engine_task = Background(self, work)
        task.done.connect(lambda result: self._engine_ready(*result))
        task.failed.connect(lambda message: self._engine_failed(kind, message))
        task.start()

    def _engine_ready(self, key: tuple[str, str], engine) -> None:
        self._loading = None
        self._engines[key[0]] = key[1], engine
        if key == self._wanted_engine():
            self._use_engine(key, engine)
        else:
            self._load_engine()     # voice or speed was changed again while this one was loading

    def _use_engine(self, key: tuple[str, str], engine) -> None:
        live = self.session is not None
        if live:
            self._turn_off()
        self.engine, self._engine_key, self._in_engine = engine, key, None
        engine.set_pitch(self.settings.pitch)
        if key[0] == "studio" and self.settings.usual_pitch:
            engine.habit = type(engine.habit)(self.settings.usual_pitch)
        self._load_voice_into_engine(self.voice)
        if live or self._restart_after_load:
            self._restart_after_load = False
            self._turn_on()
        self._show_state()

    _restart_after_load = False

    def _engine_failed(self, kind: str, message: str) -> None:
        self._loading = None
        if kind == "studio":
            self._leave_card(message)
        else:
            self._warn(f"The voice model could not be loaded. Reinstalling the app usually fixes this.\n\n{message}")

    def _leave_card(self, message: str) -> None:
        log.error("graphics-card voice stopped: %s", message)
        self._card_trouble = True
        self._warn("The graphics card could not run this voice, so the app switched to the lighter version. "
                   f"Closing programs that use the card and restarting the app usually brings it back.\n\n{message}")
        self._load_engine()

    def _toggle_power(self) -> None:
        if self.session:
            self._turn_off()
        else:
            self._turn_on()

    def _turn_on(self) -> None:
        if self.engine is None or self.session:
            return
        if self.cable is None and not self.settings.hear_myself:
            self._warn("Install the virtual microphone first, or tick “Hear myself” to try the voice in your headphones.")
            return
        if self.mic.currentData() is None:
            self._warn("No microphone was found. Plug one in and press “Check again”, or restart the app.")
            return
        self._stop_sample()
        try:
            self.session = LiveSession(
                self.engine, self.controls, self.mic.currentData(), self.cable.index if self.cable else None,
                self.phones.currentData() if self.settings.hear_myself else None, self.settings.speech_level_db)
        except Exception as error:
            log.error("could not start\n%s", traceback.format_exc())
            if windows.microphone_blocked():
                self._warn("Windows is blocking the microphone. Open Settings, Privacy & security, Microphone, and turn on "
                           "“Microphone access” and “Let desktop apps access your microphone”.")
                return
            self._warn(f"The microphone or headphones could not be opened. Another app may be using them.\n\n{error}")
            return
        if self.cable and self.settings.take_over_mic:
            self._take_microphone()
        self.trainer.wait(True)
        self._show_training()
        self._show_state()

    def _turn_off(self) -> None:
        self.trainer.wait(False)
        self._show_training()
        if self.session:
            self.session.stop()
            self.settings.speech_level_db = self.session.speech_level_db
            if self._engine_key[0] == "studio":
                self.settings.usual_pitch = round(float(self.engine.habit.usual), 1)
            self.session = None
        self._give_back()
        self.settings.save()
        self._show_state()

    def _restart(self) -> None:
        if self.session:
            self._turn_off()
            self._turn_on()

    def _give_back(self) -> None:
        self.is_default = False
        give_back_microphone(self.settings)

    def _take_microphone(self) -> None:
        try:
            before = windows.default_microphones()
            ours = windows.microphone_id(devices.CABLE_MICROPHONE)
            if before and ours:
                self.is_default = True
                if any(device != ours for device in before):
                    self.settings.restore_mics = before
                    self.settings.save()        # on disk first, so a crash can still be undone
                    windows.set_default_microphones([ours] * len(before))
        except Exception as error:
            self.is_default = False
            log.error("could not change the default microphone: %s", error)
            self._warn(f"Windows did not allow changing the default microphone. Choose “{devices.CABLE_MICROPHONE}” "
                       "as the microphone in your game instead.")

    # -- options -------------------------------------------------------------------------

    def _mic_chosen(self) -> None:
        self.settings.microphone = self.mic.currentText()
        self.settings.speech_level_db = None
        if self.session:
            self.session._converter.gain.level_db = None
        self._restart()

    def _phones_chosen(self) -> None:
        self.settings.headphones = self.phones.currentText()
        if self.settings.hear_myself:
            self._restart()

    def _hear_toggled(self, on: bool) -> None:
        self.settings.hear_myself = on
        self._apply_controls()
        self._restart()

    def _take_over_toggled(self, on: bool) -> None:
        self.settings.take_over_mic = on
        if self.session and self.cable:
            self._take_microphone() if on else self._give_back()
        self._show_state()

    def _mode_chosen(self) -> None:
        self.settings.preset = self.mode.currentData()
        self._load_engine()

    def _sliders_moved(self) -> None:
        self.settings.pitch = self.pitch.value()
        self.settings.volume = self.volume.value()
        self.settings.threshold_db = self.threshold.value()
        self._apply_controls()

    def _apply_controls(self) -> None:
        s = self.settings
        self.controls.volume = s.volume / 100
        self.controls.threshold_db = s.threshold_db
        self.controls.hear_myself = s.hear_myself
        if self.engine:
            self.engine.set_pitch(s.pitch)
        self.pitch_value.setText("Closest match" if s.pitch == 0 else f"{s.pitch:+d}")
        self.volume_value.setText(f"{s.volume}%")
        self.threshold_value.setText(f"{s.threshold_db} dB")

    def _key_chosen(self) -> None:
        self.settings.hotkey = self.key.currentText()
        self._set_hotkey()

    def _set_hotkey(self) -> None:
        if self.hotkey:
            self.hotkey.close()
        name = self.settings.hotkey
        self.hotkey = windows.Hotkey(name, self.toggled_by_key.emit)
        if name == "None":
            self.key_hint.setText("")
        elif self.hotkey.ok or not windows.IS_WINDOWS:
            self.key_hint.setText(f"{name} switches, even in a game")
        else:
            self.key_hint.setText(f"{name} is used by another app. Choose a different key below")

    def _flip(self) -> None:
        self._set_changed(not self.controls.changed)

    def _set_changed(self, changed: bool) -> None:
        self.controls.changed = changed
        self.use_changed.setChecked(changed)
        self.use_real.setChecked(not changed)
        self._show_state()

    # -- status --------------------------------------------------------------------------

    def _show_state(self) -> None:
        on = self.session is not None
        self.power.setText("Turn off" if on else "Turn on")
        self.power.setEnabled(on or self.engine is not None)
        self.power.setProperty("primary", not on)
        self.power.setStyleSheet("" if on or self.engine is None else
                                 f"background: {ACCENT}; color: {ACCENT_TEXT}; border-color: {ACCENT};")
        name = self.voice.name if self.voice else "no voice"
        if self.engine is None:
            self.state.setText("Loading…")
            self.detail.setText("Getting the voice model ready.")
        elif not on:
            self.state.setText("Off")
            self.detail.setText(f"Ready to turn you into {name}.")
        elif not self.controls.changed:
            self.state.setText("Real voice")
            self.detail.setText("Your own voice is going through unchanged.")
        else:
            self.state.setText(f"You sound like {name}")
            self._show_delay()

    def _show_delay(self) -> None:
        status = self.session.status
        if self.cable is None:
            text = "Only in your headphones. Install the virtual microphone to use it in games."
        elif self.is_default:
            text = "Games that use the default microphone hear this voice."
        else:
            text = f"In your game, choose “{devices.CABLE_MICROPHONE}” as the microphone."
        if status.load > 0.85:
            text = "This PC is too busy to keep up. Close other programs or lower the game's settings."
        elif status.delay:
            text += f" {status.delay:.2f} s behind you."
        if text != self.detail.text():
            self.detail.setText(text)

    def _tick(self) -> None:
        if not self.session:
            self.meter_in.show_level(-80, self.settings.threshold_db)
            self.meter_out.show_level(-80)
            return
        if self.session.error:
            message, engine_failed = self.session.error, self.session.engine_failed
            log.error("session stopped: %s", message)
            self._turn_off()
            if engine_failed and self._engine_key[0] == "studio":
                self._restart_after_load = True     # keep talking with the lighter version
                self._leave_card(message)
            else:
                self._warn(message)
            return
        status = self.session.status
        self.meter_in.show_level(status.input_db, self.settings.threshold_db)
        self.meter_out.show_level(status.output_db)
        self._ticks = getattr(self, "_ticks", 0) + 1
        if self._ticks % 20 == 0 and self.controls.changed:
            self._show_delay()

    def _warn(self, message: str) -> None:
        box = QMessageBox(QMessageBox.Warning, paths.APP_NAME, message, QMessageBox.Ok, self)
        box.setAttribute(Qt.WA_DeleteOnClose)
        box.open()

    def closeEvent(self, event) -> None:
        self.timer.stop()
        self.trainer.stop()
        self._stop_sample()
        self._turn_off()
        if self.hotkey:
            self.hotkey.close()
        event.accept()


def give_back_microphone(settings: Settings) -> None:
    """Undo `_take_microphone`, including after a crash."""
    if settings.restore_mics:
        try:
            windows.set_default_microphones(settings.restore_mics)
        except Exception as error:      # for example, that microphone is no longer plugged in
            log.error("could not restore the default microphone: %s", error)
        settings.restore_mics = []
        settings.save()


def run() -> int:
    logging.basicConfig(filename=paths.data_dir() / "log.txt", filemode="w", level=logging.INFO,
                        format="%(asctime)s %(levelname)s %(message)s")
    sys.excepthook = lambda *error: log.error("".join(traceback.format_exception(*error)))
    windows.stay_responsive()
    app = QApplication(sys.argv[:1])
    app.setApplicationName(paths.APP_NAME)
    app.setStyle("Fusion")
    app.setPalette(dark_palette())
    app.setStyleSheet(STYLE)
    app.setWindowIcon(app_icon())
    lock = QLockFile(str(paths.data_dir() / "running.lock"))
    if not lock.tryLock(100):
        QMessageBox.information(None, paths.APP_NAME, "The app is already open.")
        return 0
    settings = Settings.load()
    give_back_microphone(settings)
    window = Window(settings)
    window.show()
    return app.exec()
