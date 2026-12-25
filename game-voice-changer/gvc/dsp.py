"""Small signal helpers: low-delay resampling, speech gate, automatic gain, limiter."""

from __future__ import annotations

import math

import numpy as np

EPS = 1e-9


def rms_db(x: np.ndarray) -> float:
    return 10 * math.log10(float(np.mean(np.square(x, dtype=np.float64))) + 1e-12) if len(x) else -120.0


class StreamResampler:
    """Windowed-sinc rate converter with well under 1 ms of delay at 48 kHz."""

    def __init__(self, rate_in: int, rate_out: int, zeros: int = 12):
        self.rate_in, self.rate_out = int(rate_in), int(rate_out)
        g = math.gcd(self.rate_in, self.rate_out)
        self._up, self._down = self.rate_out // g, self.rate_in // g
        cutoff = 0.92 * min(1.0, self.rate_out / self.rate_in)
        self._half = math.ceil(zeros / min(1.0, self.rate_out / self.rate_in))
        offsets = np.arange(-self._half + 1, self._half + 1)[None, :] - np.arange(self._up)[:, None] / self._up
        window = np.i0(8.0 * np.sqrt(np.maximum(0, 1 - (offsets / self._half) ** 2))) / np.i0(8.0)
        table = cutoff * np.sinc(cutoff * offsets) * window
        self._table = (table / table.sum(axis=1, keepdims=True)).astype(np.float32)
        self.reset()

    def reset(self) -> None:
        self._buffer = np.zeros(self._half - 1, np.float32)
        self._position = 0      # next output sample, in 1/up input samples from the buffer start

    def process(self, x: np.ndarray) -> np.ndarray:
        x = np.asarray(x, np.float32)
        if self.rate_in == self.rate_out:
            return x
        self._buffer = np.concatenate([self._buffer, x])
        usable = len(self._buffer) - 2 * self._half + 1      # input positions with a full window
        count = max(0, -(-(usable * self._up - self._position) // self._down))
        if count == 0:
            return np.zeros(0, np.float32)
        position = self._position + self._down * np.arange(count)
        start, phase = position // self._up, position % self._up
        windows = np.lib.stride_tricks.sliding_window_view(self._buffer, 2 * self._half)[start]
        out = np.einsum("ij,ij->i", windows, self._table[phase])
        self._position += self._down * count
        consumed = min(self._position // self._up, len(self._buffer))
        self._buffer = self._buffer[consumed:]
        self._position -= consumed * self._up
        return out.astype(np.float32)


def resample(x: np.ndarray, rate_in: int, rate_out: int) -> np.ndarray:
    """Whole-signal conversion."""
    if rate_in == rate_out:
        return np.asarray(x, np.float32)
    r = StreamResampler(rate_in, rate_out, zeros=24)
    padded = np.concatenate([x, np.zeros(2 * r._half, np.float32)])
    # Piece by piece: a long recording in one go would take gigabytes.
    parts = [r.process(padded[i : i + rate_in]) for i in range(0, len(padded), rate_in)]
    return np.concatenate(parts)[: round(len(x) * rate_out / rate_in)]


class SpeechGate:
    """Decides when someone is talking, so silence is never converted (or paid for in CPU).

    `process` returns (audio to convert, how many of its first samples are pre-roll).
    """

    BLOCK = 160

    def __init__(self, threshold_db: float = -50.0, hold: float = 0.6, preroll: float = 0.09):
        self.threshold_db = threshold_db
        self._hold_blocks = round(hold * 100)
        self._preroll = round(preroll * 16000)
        self.reset()

    def reset(self) -> None:
        self.open = False
        self._quiet = 0
        self._partial = np.zeros(0, np.float32)
        self._history = np.zeros(0, np.float32)

    def process(self, x: np.ndarray) -> tuple[np.ndarray, int]:
        x = np.concatenate([self._partial, x])
        whole = len(x) // self.BLOCK * self.BLOCK
        self._partial = x[whole:]
        out, preroll = [], 0
        for i in range(0, whole, self.BLOCK):
            block = x[i : i + self.BLOCK]
            loud = rms_db(block) >= self.threshold_db
            if loud:
                if not self.open and not out:
                    preroll = len(self._history)
                    out.append(self._history)
                self.open = True
                self._quiet = 0
            elif self.open:
                self._quiet += 1
                if self._quiet > self._hold_blocks:
                    self.open = False
                    self._history = np.zeros(0, np.float32)
            if self.open:
                out.append(block)
            else:
                self._history = np.concatenate([self._history, block])[-self._preroll :]
        return (np.concatenate(out) if out else np.zeros(0, np.float32)), preroll


class AutoGain:
    """Brings quiet and loud microphones to the level the model works best at."""

    def __init__(self, target_db: float = -23.0, level_db: float | None = None):
        self.target_db = target_db
        self.level_db = level_db
        self._gain = None

    def process(self, x: np.ndarray, floor_db: float) -> np.ndarray:
        for i in range(0, len(x), 160):
            db = rms_db(x[i : i + 160])
            if db > floor_db:
                if self.level_db is None:
                    self.level_db = db
                # Follow loud parts quickly and quiet parts slowly: that tracks speech, not pauses.
                self.level_db += (db - self.level_db) * (0.03 if db > self.level_db else 0.004)
        if not len(x):
            return x
        level = self.level_db if self.level_db is not None else self.target_db
        gain = 10 ** (np.clip(self.target_db - level, -18, 30) / 20)
        ramp = np.linspace(self._gain if self._gain is not None else gain, gain, len(x), dtype=np.float32)
        self._gain = gain
        return np.clip(x * ramp, -1, 1)


def limit(x: np.ndarray, knee: float = 0.8) -> np.ndarray:
    """Leave normal levels alone and round off peaks instead of clipping them."""
    size = np.abs(x)
    over = size > knee
    if not over.any():
        return x
    y = x.copy()
    y[over] = np.sign(x[over]) * (knee + (1 - knee) * np.tanh((size[over] - knee) / (1 - knee)))
    return y
