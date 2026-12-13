"""Small WAV helpers for the vocal-delivery training pipeline (stdlib + numpy)."""

from __future__ import annotations

import wave
from typing import Tuple

import numpy as np

try:  # scipy is already a scikit-learn dependency; used for high-quality resampling
    from scipy.signal import resample_poly
except Exception:  # pragma: no cover - fallback keeps the tool usable
    resample_poly = None


def read_wav(path: str) -> Tuple[np.ndarray, int]:
    """Read a PCM16 WAV file as mono float64 samples in [-1, 1]."""
    with wave.open(path, "rb") as handle:
        channels = handle.getnchannels()
        width = handle.getsampwidth()
        rate = handle.getframerate()
        raw = handle.readframes(handle.getnframes())
    if width != 2:
        raise ValueError(f"expected PCM16, got {width * 8}-bit: {path}")
    data = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    if channels > 1:
        data = data.reshape(-1, channels).mean(axis=1)
    return data, rate


def resample(samples: np.ndarray, rate: int, target: int = 16000) -> np.ndarray:
    if rate == target or samples.size == 0:
        return samples.astype(np.float64, copy=False)
    if resample_poly is not None:
        from math import gcd

        g = gcd(rate, target)
        return resample_poly(samples, target // g, rate // g).astype(np.float64)
    # Linear fallback (only used if scipy is missing).
    duration = samples.size / rate
    count = int(round(duration * target))
    src = np.linspace(0.0, duration, samples.size, endpoint=False)
    dst = np.linspace(0.0, duration, count, endpoint=False)
    return np.interp(dst, src, samples).astype(np.float64)


def write_wav(path: str, samples: np.ndarray, rate: int = 16000) -> None:
    clipped = np.clip(samples, -1.0, 1.0)
    pcm = np.round(clipped * 32767.0).astype("<i2")
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(rate)
        handle.writeframes(pcm.tobytes())
