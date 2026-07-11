"""Audio front-end: wake-word detection + speech capture + transcription.

Heavy/hardware deps (sounddevice, openwakeword, faster-whisper) are imported
lazily so that `--text` mode runs on any machine with zero audio setup.

The important idea: *we* run the wake word locally, so every utterance after it
goes to *our* brain by default. That is the thing Amazon never lets a skill do.
"""
from __future__ import annotations

import logging

import numpy as np

from config import Config

log = logging.getLogger("audio")

SAMPLE_RATE = 16000
FRAME_MS = 80
FRAME_SAMPLES = SAMPLE_RATE * FRAME_MS // 1000


class Ears:
    def __init__(self, cfg: Config):
        self.cfg = cfg
        self._sd = None
        self._oww = None
        self._whisper = None

    # --- lazy backends -----------------------------------------------------
    def _audio(self):
        if self._sd is None:
            import sounddevice as sd  # noqa: PLC0415

            self._sd = sd
        return self._sd

    def _wakeword(self):
        if self._oww is None:
            from openwakeword.model import Model  # noqa: PLC0415

            self._oww = Model(wakeword_models=[self.cfg.wake_word])
        return self._oww

    def _stt(self):
        if self._whisper is None:
            from faster_whisper import WhisperModel  # noqa: PLC0415

            self._whisper = WhisperModel(self.cfg.whisper_model, compute_type="int8")
        return self._whisper

    # --- pipeline ----------------------------------------------------------
    def wait_for_wake(self) -> None:
        """Block until the local wake word fires."""
        oww = self._wakeword()
        sd = self._audio()
        log.info("Listening for wake word %r ...", self.cfg.wake_word)
        with sd.InputStream(
            samplerate=SAMPLE_RATE, channels=1, dtype="int16", blocksize=FRAME_SAMPLES
        ) as stream:
            while True:
                frame, _ = stream.read(FRAME_SAMPLES)
                scores = oww.predict(frame.flatten())
                if any(s >= self.cfg.wake_threshold for s in scores.values()):
                    oww.reset()
                    log.info("Wake word detected.")
                    return

    def capture_utterance(self) -> np.ndarray:
        """Record until a short trailing silence, then return the raw audio."""
        sd = self._audio()
        silence_frames = int(self.cfg.utterance_silence * 1000 / FRAME_MS)
        max_frames = int(self.cfg.max_utterance * 1000 / FRAME_MS)
        collected: list[np.ndarray] = []
        quiet = 0
        with sd.InputStream(
            samplerate=SAMPLE_RATE, channels=1, dtype="int16", blocksize=FRAME_SAMPLES
        ) as stream:
            for _ in range(max_frames):
                frame, _ = stream.read(FRAME_SAMPLES)
                collected.append(frame.copy())
                # Simple energy-based end-of-speech detection.
                rms = np.sqrt(np.mean(frame.astype(np.float32) ** 2))
                if rms < 500:
                    quiet += 1
                    if quiet >= silence_frames and len(collected) > silence_frames:
                        break
                else:
                    quiet = 0
        return np.concatenate(collected).flatten()

    def transcribe(self, audio: np.ndarray) -> str:
        model = self._stt()
        pcm = audio.astype(np.float32) / 32768.0
        segments, _ = model.transcribe(pcm, language="en")
        return " ".join(seg.text for seg in segments).strip()
