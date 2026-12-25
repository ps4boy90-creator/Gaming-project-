"""The live path: microphone -> gate -> converter -> virtual microphone (and headphones)."""

from __future__ import annotations

import queue
import threading
import time
from dataclasses import dataclass, field

import numpy as np

from . import windows
from .dsp import AutoGain, SpeechGate, StreamResampler, limit, rms_db
from .engine import SAMPLE_RATE, VoiceEngine

BASE_GUARD = 0.030      # spare audio kept ready to hide small hiccups
AUDIBLE_DB = -50.0      # a gap after anything quieter than this cannot be heard
CATCH_UP = 0.060        # running this much later than planned means: skip ahead
MAX_GUARD = 0.120
WAKE_SECONDS = 12.0     # Bluetooth headsets and sleeping devices need a while before the first sound
CABLE_DELAY = 0.055     # what VB-CABLE itself adds, measured on Windows
LOST_SECONDS = 3.0      # after that, this much nothing means the microphone is gone


@dataclass
class Controls:
    """Knobs the window may turn at any time while the session runs."""

    changed: bool = True            # False = let the real voice through
    threshold_db: float = -50.0     # quieter than this counts as silence
    volume: float = 1.0
    hear_myself: bool = False


@dataclass
class Status:
    input_db: float = -120.0
    output_db: float = -120.0
    talking: bool = False
    load: float = 0.0               # compute time / audio time; must stay well below 1
    dropouts: int = 0
    dropout_times: list = field(default_factory=list)       # seconds since the session started
    delay: float = 0.0              # seconds from mouth to virtual microphone


class EngineError(RuntimeError):
    """The converter itself failed, as opposed to a sound device."""


class Playout:
    """Audio waiting to be played by one output device."""

    def __init__(self, rate: int):
        self.rate = rate
        self._resampler: StreamResampler | None = None
        self._buffer = np.zeros(0, np.float32)
        self._lock = threading.Lock()
        self._playing = False
        self.more_coming = False    # speech is still being converted: running dry is a dropout
        self.dropouts = 0
        self.ran_dry_db: list[int] = []     # how loud it was each time, for the self-test
        self._last = np.zeros(0, np.float32)

    def push(self, audio: np.ndarray, rate: int, delay: float) -> None:
        """Queue audio whose first sample should be heard `delay` seconds from now."""
        if self._resampler is None or self._resampler.rate_in != rate:
            self._resampler = StreamResampler(rate, self.rate)
        audio = self._resampler.process(audio)
        if not len(audio):
            return
        wait = int(max(0.0, delay) * self.rate)
        fade = self.rate // 200
        with self._lock:
            if self._playing:
                late = len(self._buffer) - wait
                if late > CATCH_UP * self.rate and len(self._buffer) >= late + fade:
                    # Sound piled up, for example while a device woke up, or the two devices'
                    # clocks drifted apart. Jump over the surplus instead of lagging for good.
                    ramp = np.linspace(0, 1, fade, dtype=np.float32)
                    joined = self._buffer[:fade] * (1 - ramp) + self._buffer[late : late + fade] * ramp
                    self._buffer = np.concatenate([joined, self._buffer[late + fade :]])
            else:
                fade = min(len(audio), fade)
                audio = audio.copy()
                audio[:fade] *= np.linspace(0, 1, fade, dtype=np.float32)
                audio = np.concatenate([np.zeros(wait, np.float32), audio])
                self._playing = True
            self._buffer = np.concatenate([self._buffer, audio])

    def read(self, count: int) -> np.ndarray:
        with self._lock:
            out = self._buffer[:count]
            self._buffer = self._buffer[count:]
            if len(out) == count:
                self._last = out[-self.rate // 100 :]
                return out
            if self._playing:
                self._playing = False
                # Running dry between two sentences is normal; in the middle of a sound it is not.
                before = np.concatenate([self._last, out])[-self.rate // 100 :]
                if self.more_coming:
                    self.ran_dry_db.append(round(rms_db(before)))
                    self.dropouts += rms_db(before) > AUDIBLE_DB
                fade = min(len(out), self.rate // 200)
                out = out.copy()
                if fade:
                    out[-fade:] *= np.linspace(1, 0, fade, dtype=np.float32)
        return np.concatenate([out, np.zeros(count - len(out), np.float32)])

    def clear(self) -> None:
        with self._lock:
            self._buffer = self._buffer[: self.rate // 200] * np.linspace(
                1, 0, len(self._buffer[: self.rate // 200]), dtype=np.float32
            )
            self._playing = False
            self.more_coming = False


class Converter:
    """Everything between the microphone samples and the output samples, without any devices."""

    def __init__(self, engine: VoiceEngine, controls: Controls, input_rate: int, speech_level_db: float | None = None):
        self.engine = engine
        self.controls = controls
        self.input_rate = input_rate
        self.guard = BASE_GUARD
        # Longest recent conversion, seconds; playback must allow for it.
        self.slowest = max(0.030, 1.25 * engine.slowest)
        self.load = 0.0
        self.gate = SpeechGate(controls.threshold_db)
        self.gain = AutoGain(level_db=speech_level_db)
        self._down = StreamResampler(input_rate, SAMPLE_RATE)
        self._skip = 0.0        # seconds of converted sound to leave out
        self._was_changed = controls.changed

    @property
    def delay(self) -> float:
        """Seconds from a sound reaching `feed` to it being played."""
        return self.guard + (self.engine.delay + self.slowest if self.controls.changed else 0.0)

    def feed(self, mic: np.ndarray) -> tuple[np.ndarray, int, float]:
        """Returns (audio, its sample rate, seconds from now until it should be heard)."""
        controls = self.controls
        switched = controls.changed != self._was_changed
        self._was_changed = controls.changed
        if switched:
            self.gate.reset()
            self.engine.reset()
            self._skip = 0.0
        self.gate.threshold_db = controls.threshold_db
        speech, preroll = self.gate.process(self._down.process(mic))
        if not controls.changed:
            return limit(mic * controls.volume), self.input_rate, self.guard
        if not len(speech):
            return speech, SAMPLE_RATE, 0.0
        self._skip += preroll / SAMPLE_RATE
        started = time.perf_counter()
        out = self.engine.process(self.gain.process(speech, controls.threshold_db))
        spent = time.perf_counter() - started
        self.load += (spent * SAMPLE_RATE / len(speech) - self.load) * min(1.0, len(speech) / SAMPLE_RATE)
        if len(out):
            self.slowest = max(spent, self.slowest + (spent - self.slowest) * 0.01)
        # The first samples after a pause are the pause itself; dropping as many as the
        # pre-roll added keeps the total delay constant.
        rate = self.engine.rate
        dropped = min(round(self._skip * rate), len(out))
        self._skip = max(0.0, self._skip - dropped / rate)
        out = out[dropped:]
        age = self.engine.pending + len(out) / rate
        return limit(out * controls.volume), rate, self.delay - age - spent


class LiveSession:
    """Opens the devices and runs a Converter between them on its own thread.

    `output` is the virtual cable; without one the voice can still be tried in the headphones.
    """

    def __init__(self, engine: VoiceEngine, controls: Controls, microphone, output, headphones=None,
                 speech_level_db: float | None = None):
        import sounddevice as sd

        self.status = Status()
        self.error: str | None = None
        self.engine_failed = False
        self._controls = controls
        self._blocks: queue.SimpleQueue = queue.SimpleQueue()
        self._running = True
        self._heard_microphone = False
        self._started = time.perf_counter()
        self._streams = []

        extra = sd.WasapiSettings(auto_convert=True) if windows.IS_WINDOWS else None
        mic_info = sd.query_devices(microphone, "input")
        mic_rate = int(mic_info["default_samplerate"])
        self._converter = Converter(engine, controls, mic_rate, speech_level_db)

        def on_mic(data, frames, when, flags):
            self._blocks.put(data.mean(axis=1) if data.shape[1] > 1 else data[:, 0].copy())

        def open_output(device) -> Playout:
            info = sd.query_devices(device, "output")
            playout = Playout(int(info["default_samplerate"]))

            def on_play(data, frames, when, flags):
                data[:] = playout.read(frames)[:, None]

            self._streams.append(sd.OutputStream(
                device=device, samplerate=playout.rate, channels=min(2, info["max_output_channels"]),
                dtype="float32", latency=0.02, callback=on_play, extra_settings=extra))
            return playout

        try:
            self._cable = open_output(output) if output is not None else None
            self._headphones = open_output(headphones) if headphones is not None else None
            self._main = self._cable or self._headphones
            if self._main is None:
                raise ValueError("nothing to play to")
            self._streams.append(sd.InputStream(
                device=microphone, samplerate=mic_rate, channels=min(2, mic_info["max_input_channels"]),
                dtype="float32", latency=0.02, callback=on_mic, extra_settings=extra))
            engine.reset()
            for stream in self._streams:
                stream.start()
        except Exception:
            self._close_streams()
            raise
        self._device_delay = float(self._streams[0].latency) + float(self._streams[-1].latency)
        if self._cable and windows.IS_WINDOWS:
            self._device_delay += CABLE_DELAY
        self._thread = threading.Thread(target=self._run, name="voice", daemon=True)
        self._thread.start()

    @property
    def speech_level_db(self) -> float | None:
        return self._converter.gain.level_db

    def stop(self) -> None:
        self._running = False
        self._blocks.put(None)
        self._thread.join(timeout=3)
        self._close_streams()

    def _close_streams(self) -> None:
        for stream in self._streams:
            try:
                stream.close()
            except Exception:
                pass
        self._streams = []

    def _run(self) -> None:
        windows.raise_audio_thread_priority()
        try:
            while self._running:
                self._step()
        except Exception as error:
            self.engine_failed = isinstance(error, EngineError)
            self.error = str(error) or type(error).__name__

    def _step(self) -> None:
        try:
            blocks = [self._blocks.get(timeout=LOST_SECONDS if self._heard_microphone else WAKE_SECONDS)]
        except queue.Empty:
            raise RuntimeError(
                "The microphone stopped sending sound. Was it unplugged?" if self._heard_microphone else
                "The microphone is not sending any sound. Try another one, or check that Windows lets apps use it."
            ) from None
        self._heard_microphone = True
        while not self._blocks.empty():
            blocks.append(self._blocks.get())
        if blocks[-1] is None:
            return
        mic = np.concatenate(blocks)
        converter, status, controls = self._converter, self.status, self._controls
        status.input_db = max(rms_db(mic), status.input_db - 1.5)

        was_changed = converter._was_changed
        try:
            audio, rate, delay = converter.feed(mic)
        except Exception as error:
            raise EngineError(str(error)) from error
        playouts = [p for p in (self._cable, self._headphones) if p is not None]
        if was_changed != controls.changed:
            for playout in playouts:
                playout.clear()
        talking = converter.gate.open or not controls.changed
        for playout in playouts:
            quiet = playout is self._headphones and not controls.hear_myself
            if len(audio):
                playout.push(audio * 0 if quiet else audio, rate, delay)
            playout.more_coming = talking

        if self._main.dropouts != status.dropouts:
            status.dropouts = self._main.dropouts
            status.dropout_times.append(round(time.perf_counter() - self._started, 2))
            converter.guard = min(MAX_GUARD, converter.guard + 0.015)
        status.talking = converter.gate.open
        status.load = converter.load
        status.delay = converter.delay + self._device_delay
        level = rms_db(audio) if len(audio) else status.output_db - 1.0
        status.output_db = max(level, status.output_db - 1.0)
