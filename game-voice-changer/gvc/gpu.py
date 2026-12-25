"""Graphics-card support: finding the card, and the one-time download it needs.

The app itself carries the small processor-only PyTorch. The version for NVIDIA cards and the base
models for graphics-card voices are 2.8 GB, so they are fetched only on a PC that can use them.
Everything comes from its maker (pytorch.org, NVIDIA's packages on pypi.org, and RVC's models on
huggingface.co) at fixed versions, listed with their hashes in gpu_pack.json.
"""

from __future__ import annotations

import hashlib
import json
import logging
import os
import shutil
import subprocess
import sys
import urllib.request
import zipfile
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from typing import Callable

from . import paths
from .voices import VoiceError
from .windows import IS_WINDOWS

log = logging.getLogger("gvc")

LEAST_MEMORY_MB = 5500
LEAST_DRIVER = 580          # the oldest NVIDIA driver that runs CUDA 13
UNPACKED_BYTES = 6_500_000_000


@dataclass(frozen=True)
class Card:
    name: str
    memory_mb: int
    driver: int

    @property
    def problem(self) -> str:
        """Why this card cannot be used, or ""."""
        if self.memory_mb < LEAST_MEMORY_MB:
            return f"Your {self.name} has too little memory for this. It needs 6 GB."
        if self.driver < LEAST_DRIVER:
            return f"Update your NVIDIA driver first (yours is {self.driver}, it needs {LEAST_DRIVER} or newer)."
        return ""


@lru_cache(maxsize=1)
def card() -> Card | None:
    """The best NVIDIA card in this PC."""
    program = shutil.which("nvidia-smi")
    if program is None:
        return None
    try:
        done = subprocess.run(
            [program, "--query-gpu=name,memory.total,driver_version", "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=15, creationflags=0x08000000 if IS_WINDOWS else 0)
        cards = []
        for line in done.stdout.strip().splitlines():
            name, memory, driver = (part.strip() for part in line.split(","))
            cards.append(Card(name.replace("NVIDIA ", "").replace("GeForce ", ""), int(float(memory)), int(driver.split(".")[0])))
        return max(cards, key=lambda c: c.memory_mb, default=None)
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        log.error("nvidia-smi: %s", error)
        return None


def _plan() -> dict:
    return json.loads((Path(__file__).parent / "gpu_pack.json").read_text("utf-8"))


def folder() -> Path:
    return paths.data_dir() / "graphics"


def models() -> Path:
    return folder() / "models"


def ready() -> bool:
    if "GVC_CARD" in os.environ and models().exists():      # for tests: use this device instead of a card
        return True
    try:
        return json.loads((folder() / "ready.json").read_text("utf-8")).get("version") == _plan()["version"]
    except (OSError, ValueError):
        return False


def download_bytes() -> int:
    plan = _plan()
    return sum(item["bytes"] for item in plan["packages"] + plan["models"])


def _fetch(item: dict, target: Path, got: Callable[[int], None]) -> None:
    """Download one file, continuing an earlier attempt, and check its hash."""
    if target.exists() and target.stat().st_size == item["bytes"]:
        got(item["bytes"])
        return
    part = target.with_name(target.name + ".part")
    have = part.stat().st_size if part.exists() else 0
    if have > item["bytes"]:
        part.unlink()
        have = 0
    got(have)
    if have < item["bytes"]:
        request = urllib.request.Request(item["url"], headers={"User-Agent": "voice-changer"})
        if have:
            request.add_header("Range", f"bytes={have}-")
        try:
            with urllib.request.urlopen(request, timeout=30) as source:
                if have and source.status != 206:
                    got(-have)
                    have = 0
                with open(part, "ab" if have else "wb") as file:
                    while chunk := source.read(1 << 20):
                        file.write(chunk)
                        got(len(chunk))
        except OSError as error:
            raise VoiceError("The download was interrupted. Try again and it continues where it stopped.") from error
    digest = hashlib.sha256()
    with open(part, "rb") as file:
        while chunk := file.read(1 << 22):
            digest.update(chunk)
    if digest.hexdigest() != item["sha256"]:
        part.unlink()
        raise VoiceError(f"{item['name']} was damaged on the way. Please try again.")
    part.replace(target)


def install(progress: Callable[[float], None] = lambda _: None) -> None:
    """Download and unpack everything. Can be repeated after an interruption."""
    plan, base = _plan(), folder()
    base.mkdir(exist_ok=True)
    total, done = download_bytes(), 0
    if shutil.disk_usage(base).free < UNPACKED_BYTES + total:
        raise VoiceError(f"Not enough free disk space. This needs about {(UNPACKED_BYTES + total) / 1e9:.0f} GB while installing.")

    def got(count: int) -> None:
        nonlocal done
        done += count
        progress(0.9 * done / total)

    downloads = base / "downloads"
    downloads.mkdir(exist_ok=True)
    models().mkdir(exist_ok=True)
    for item in plan["models"]:
        _fetch(item, models() / item["name"], got)
    for item in plan["packages"]:
        _fetch(item, downloads / item["name"], got)
    library = base / "library"
    shutil.rmtree(library, ignore_errors=True)
    for i, item in enumerate(plan["packages"], 1):
        with zipfile.ZipFile(downloads / item["name"]) as wheel:
            wheel.extractall(library)
        # Files outside the package folder proper, such as NVIDIA's DLLs, belong next to it.
        for data in library.glob("*.data"):
            for kind in ("purelib", "platlib"):
                if (data / kind).exists():
                    shutil.copytree(data / kind, library, dirs_exist_ok=True)
            shutil.rmtree(data)
        progress(0.9 + 0.1 * i / len(plan["packages"]))
    shutil.rmtree(downloads)
    (base / "ready.json").write_text(json.dumps({"version": plan["version"]}), "utf-8")


def activate() -> bool:
    """Make `import torch` load the graphics-card version. Must run before anything imports torch."""
    if not ready() or "GVC_NO_CARD" in os.environ:
        return False
    library = folder() / "library"
    if not library.exists():        # only in tests: they use the regular version
        return True
    if "torch" in sys.modules:
        return str(library) in str(getattr(sys.modules["torch"], "__file__", ""))
    sys.path.insert(0, str(library))
    if IS_WINDOWS:
        _show_libraries(library)
    return True


def _show_libraries(library: Path) -> None:
    """Tell Windows and NVIDIA's own loader where the card's libraries are.

    PyTorch expects them where Python packages are normally installed, which this app does not have.
    """
    import site

    site.getsitepackages = lambda prefixes=None: [str(library)]
    site.ENABLE_USER_SITE = False
    folders = sorted({str(file.parent) for file in (library / "nvidia").rglob("*.dll")})
    for path in folders:
        os.add_dll_directory(path)
    os.environ["PATH"] = os.pathsep.join([*folders, os.environ.get("PATH", "")])     # some load others by name only


def train_without(voice: Path) -> int:
    """Train without the pack, in a new process: a PyTorch that failed to load cannot be replaced in this one."""
    command = [*paths.command(), "--train", str(voice), "--parent", str(os.getpid())]
    return subprocess.call(
        command, env={**os.environ, "GVC_NO_CARD": "1"}, stdin=subprocess.DEVNULL,
        stdout=sys.stdout or subprocess.DEVNULL, stderr=sys.stderr or subprocess.DEVNULL,
        creationflags=0x08000000 if IS_WINDOWS else 0)


def device():
    """The card as a torch device, or None if PyTorch cannot use it."""
    if not activate():
        return None
    try:
        import torch

        if "GVC_CARD" in os.environ:
            return torch.device(os.environ["GVC_CARD"])
        if torch.cuda.is_available():
            return torch.device("cuda")
        log.error("PyTorch %s does not see a graphics card", torch.__version__)
    except (ImportError, OSError, RuntimeError) as error:
        log.error("graphics-card PyTorch does not load: %s", error)
    return None
