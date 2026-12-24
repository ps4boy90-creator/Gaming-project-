from pathlib import Path

import numpy as np
import pytest
import soundfile as sf

from gvc import paths

DATA = Path(__file__).parent / "data"


@pytest.fixture(autouse=True)
def private_data_dir(tmp_path, monkeypatch):
    monkeypatch.setenv("GVC_DATA", str(tmp_path / "data"))


@pytest.fixture(scope="session")
def male() -> np.ndarray:
    return sf.read(DATA / "male.ogg", dtype="float32")[0]


@pytest.fixture(scope="session")
def models() -> Path:
    folder = paths.models_dir()
    assert (folder / "vocoder.onnx").exists(), "run tools/prepare_models.py --out models first"
    return folder

