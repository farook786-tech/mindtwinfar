"""Acoustic features for the on-device vocal-delivery model.

This module is the *reference* implementation. The app re-implements the exact
same pipeline in Dart (``lib/services/voice/vocal_features.dart``) so that a
model trained here can run on the phone without sending audio or features
anywhere. ``voice_model/make_parity_fixture.py`` writes a small WAV plus the
feature vector produced here; a Flutter test asserts the Dart port matches.

Design constraints, in order:

1. Deterministic and dependency-light (numpy only at inference time).
2. Cheap enough to run in a Dart isolate for a few minutes of 16 kHz audio.
3. Descriptive, not diagnostic: the output describes how something was said
   (calm / animated / tense / low energy) and how clean the recording is.

Only numeric features are produced. No speaker embedding, no voiceprint, and
nothing that could identify a person is computed or stored.
"""

from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Dict, List, Tuple

import numpy as np

SAMPLE_RATE = 16000
WINDOW = 400  # 25 ms
HOP = 160  # 10 ms
NFFT = 512
MAX_ANALYSIS_SECONDS = 120

N_MELS = 26
N_MFCC = 13
FMIN = 80.0
FMAX = 7600.0

PITCH_LAG_MIN = 40  # 400 Hz
PITCH_LAG_MAX = 200  # 80 Hz
VOICING_FLOOR = 0.35

# Frames quieter than this are never treated as speech, so a silent recording
# cannot be scored as if it were a calm one. -7 is log10(mean square), about
# -70 dBFS RMS.
ABSOLUTE_ENERGY_FLOOR = -7.0

# Per-frame vector: 7 prosodic/spectral scalars + 13 MFCCs.
FRAME_DIM = 7 + N_MFCC

FRAME_NAMES: List[str] = [
    "log_energy",
    "zcr",
    "centroid",
    "rolloff",
    "flatness",
    "flux",
    "voicing",
] + [f"mfcc{i}" for i in range(N_MFCC)]

FEATURE_NAMES: List[str] = (
    [f"{name}_mean" for name in FRAME_NAMES]
    + [f"{name}_std" for name in FRAME_NAMES]
    + [
        "f0_mean",
        "f0_std",
        "f0_range",
        "energy_range_db",
        "speech_ratio",
        "mean_voiced_run_s",
        "runs_per_second",
        "longest_pause_s",
        "syllable_rate",
    ]
    # Dynamics block (added in v1.1): how fast the spectrum and energy move,
    # how much of the clip is genuinely pitched, and where the pitch sits.
    + [f"mfcc{i}_delta_abs_mean" for i in range(N_MFCC)]
    + [f"mfcc{i}_delta_std" for i in range(N_MFCC)]
    + [
        "energy_delta_abs_mean",
        "energy_delta_std",
        "voiced_pitch_fraction",
        "f0_p10",
        "f0_p50",
        "f0_p90",
    ]
)


def hz_to_mel(f: float) -> float:
    return 2595.0 * math.log10(1.0 + f / 700.0)


def mel_to_hz(m: float) -> float:
    return 700.0 * (10.0 ** (m / 2595.0) - 1.0)


def mel_filterbank() -> np.ndarray:
    """(N_MELS, NFFT//2 + 1) triangular filters with integer bins."""
    mel_points = np.linspace(hz_to_mel(FMIN), hz_to_mel(FMAX), N_MELS + 2)
    hz_points = np.array([mel_to_hz(m) for m in mel_points])
    bins = np.clip(
        np.floor((NFFT + 1) * hz_points / SAMPLE_RATE).astype(int),
        0,
        NFFT // 2,
    )
    fb = np.zeros((N_MELS, NFFT // 2 + 1), dtype=np.float64)
    for m in range(1, N_MELS + 1):
        left, centre, right = int(bins[m - 1]), int(bins[m]), int(bins[m + 1])
        if centre > left:
            for k in range(left, centre):
                fb[m - 1, k] = (k - left) / (centre - left)
        if right > centre:
            for k in range(centre, right):
                fb[m - 1, k] = (right - k) / (right - centre)
    return fb


def dct_matrix() -> np.ndarray:
    """Orthonormal DCT-II matrix, (N_MFCC, N_MELS)."""
    out = np.zeros((N_MFCC, N_MELS), dtype=np.float64)
    for k in range(N_MFCC):
        scale = math.sqrt(1.0 / N_MELS) if k == 0 else math.sqrt(2.0 / N_MELS)
        for n in range(N_MELS):
            out[k, n] = scale * math.cos(math.pi * k * (2 * n + 1) / (2 * N_MELS))
    return out


MEL_FB = mel_filterbank()
DCT = dct_matrix()
HANN = np.hanning(WINDOW)


def frames_of(samples: np.ndarray) -> np.ndarray:
    """(n_frames, WINDOW) matrix, truncated to MAX_ANALYSIS_SECONDS."""
    max_samples = SAMPLE_RATE * MAX_ANALYSIS_SECONDS
    if samples.size > max_samples:
        samples = samples[:max_samples]
    if samples.size < WINDOW:
        padded = np.zeros(WINDOW, dtype=np.float64)
        padded[: samples.size] = samples
        return padded.reshape(1, WINDOW)
    n = 1 + (samples.size - WINDOW) // HOP
    idx = np.arange(WINDOW)[None, :] + HOP * np.arange(n)[:, None]
    return samples[idx]


def frame_features(
    samples: np.ndarray,
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Return (per-frame matrix, log-energy, f0) for float samples in [-1, 1]."""
    frames = frames_of(samples)
    n = frames.shape[0]
    log_energy = np.log10(np.mean(frames ** 2, axis=1) + 1e-10)
    zcr = np.mean(
        np.abs(np.diff(np.signbit(frames).astype(np.int8), axis=1)), axis=1
    )

    windowed = frames * HANN[None, :]
    spec = np.fft.rfft(windowed, n=NFFT, axis=1)
    power = spec.real ** 2 + spec.imag ** 2
    mag = np.sqrt(power)
    freqs = np.arange(NFFT // 2 + 1) * (SAMPLE_RATE / NFFT)

    mag_sum = np.sum(mag, axis=1) + 1e-12
    centroid = np.sum(mag * freqs[None, :], axis=1) / mag_sum
    cumulative = np.cumsum(power, axis=1)
    rolloff_idx = np.argmax(cumulative >= 0.85 * (cumulative[:, -1:] + 1e-12), axis=1)
    rolloff = freqs[rolloff_idx] / (SAMPLE_RATE / 2.0)

    flat_power = power[:, 1:] + 1e-12
    flatness = np.exp(np.mean(np.log(flat_power), axis=1)) / (
        np.mean(flat_power, axis=1) + 1e-12
    )

    flux = np.zeros(n, dtype=np.float64)
    if n > 1:
        delta = np.diff(mag, axis=0)
        flux[1:] = np.sqrt(np.sum(delta ** 2, axis=1)) / (
            np.sum(mag[1:], axis=1) + 1e-12
        )

    # Circular autocorrelation from the same spectrum: cheap pitch estimate.
    ac = np.fft.irfft(power, n=NFFT, axis=1)
    norm_ac = ac / (ac[:, :1] + 1e-12)
    lags = np.arange(PITCH_LAG_MIN, PITCH_LAG_MAX + 1)
    candidates = norm_ac[:, lags]
    best = np.argmax(candidates, axis=1)
    voicing = np.clip(candidates[np.arange(n), best], 0.0, 1.0)
    f0 = np.where(voicing >= VOICING_FLOOR, SAMPLE_RATE / lags[best], 0.0)

    mel = np.log(power @ MEL_FB.T + 1e-10)
    mfcc = mel @ DCT.T

    matrix = np.concatenate(
        [
            np.stack(
                [log_energy, zcr, centroid, rolloff, flatness, flux, voicing],
                axis=1,
            ),
            mfcc,
        ],
        axis=1,
    )
    return matrix, log_energy, f0


def percentile(values: np.ndarray, p: float) -> float:
    """Same definition as numpy.percentile(..., method='linear')."""
    if values.size == 0:
        return 0.0
    ordered = np.sort(values)
    if ordered.size == 1:
        return float(ordered[0])
    pos = (p / 100.0) * (ordered.size - 1)
    lo = int(math.floor(pos))
    hi = min(lo + 1, ordered.size - 1)
    frac = pos - lo
    return float(ordered[lo] * (1.0 - frac) + ordered[hi] * frac)


def _smooth(values: np.ndarray, radius: int = 2) -> np.ndarray:
    out = np.empty_like(values)
    n = values.size
    for i in range(n):
        lo = max(0, i - radius)
        hi = min(n, i + radius + 1)
        out[i] = float(np.mean(values[lo:hi]))
    return out


def _runs(mask: np.ndarray) -> Tuple[List[int], List[int]]:
    """Lengths of True runs and False runs (in frames)."""
    true_runs: List[int] = []
    false_runs: List[int] = []
    if mask.size == 0:
        return true_runs, false_runs
    current = bool(mask[0])
    length = 1
    for value in mask[1:]:
        value = bool(value)
        if value == current:
            length += 1
        else:
            (true_runs if current else false_runs).append(length)
            current = value
            length = 1
    (true_runs if current else false_runs).append(length)
    return true_runs, false_runs


def _syllable_rate(log_energy: np.ndarray, threshold: float) -> float:
    """Energy-envelope peak rate, a rough articulation-rate proxy."""
    if log_energy.size < 3:
        return 0.0
    smooth = _smooth(log_energy)
    peaks = 0
    last_peak = -10**9
    for i in range(2, smooth.size - 2):
        value = float(smooth[i])
        if value < threshold + 1.0:
            continue
        if value < smooth[i - 1] or value < smooth[i + 1]:
            continue
        lo = max(0, i - 5)
        hi = min(smooth.size, i + 6)
        if value - float(np.min(smooth[lo:hi])) < 1.0:
            continue
        if i - last_peak < 10:
            continue
        peaks += 1
        last_peak = i
    speech_seconds = max(0.5, smooth.size * HOP / SAMPLE_RATE)
    return peaks / speech_seconds


@dataclass
class VocalStats:
    """Raw, human-interpretable measurements kept for the quality coach."""

    duration_seconds: float
    speech_ratio: float
    snr_db: float
    peak_dbfs: float
    clipping_ratio: float
    mean_pitch_hz: float
    pitch_std_hz: float
    syllable_rate: float
    longest_pause_s: float
    frames: int = 0

    def as_dict(self) -> Dict[str, float]:
        return {
            "durationSeconds": self.duration_seconds,
            "speechRatio": self.speech_ratio,
            "snrDb": self.snr_db,
            "peakDbfs": self.peak_dbfs,
            "clippingRatio": self.clipping_ratio,
            "meanPitchHz": self.mean_pitch_hz,
            "pitchStdHz": self.pitch_std_hz,
            "syllableRate": self.syllable_rate,
            "longestPauseSeconds": self.longest_pause_s,
        }


def _dynamic_features(
    matrix: np.ndarray,
    log_energy: np.ndarray,
    f0_all: np.ndarray,
    voiced: np.ndarray,
    mask: np.ndarray,
) -> np.ndarray:
    """Clip-level dynamics: frame-to-frame change in MFCC and energy.

    These separate deliveries that share a similar average spectrum (for
    example a slow, flat ``low`` reading and a steady ``calm`` one) but move
    differently over time.
    """
    n = matrix.shape[0]
    mfcc = matrix[:, 7:]
    delta = np.zeros_like(mfcc)
    if n > 1:
        delta[1:] = mfcc[1:] - mfcc[:-1]
    selected = delta[mask]
    if selected.size:
        abs_d_mean = np.mean(np.abs(selected), axis=0)
        d_std = np.std(selected, axis=0)
    else:
        abs_d_mean = np.zeros(N_MFCC, dtype=np.float64)
        d_std = np.zeros(N_MFCC, dtype=np.float64)

    d_energy = np.zeros_like(log_energy)
    if n > 1:
        d_energy[1:] = log_energy[1:] - log_energy[:-1]
    energy_selected = d_energy[mask]
    energy_abs = float(np.mean(np.abs(energy_selected))) if energy_selected.size else 0.0
    energy_std = float(np.std(energy_selected)) if energy_selected.size else 0.0

    usable = voiced & (matrix[:, 6] >= VOICING_FLOOR) & (f0_all > 0)
    fraction = float(np.sum(usable) / n) if n else 0.0
    if int(np.sum(usable)) > 0:
        pitch = f0_all[usable]
        p10 = percentile(pitch, 10)
        p50 = percentile(pitch, 50)
        p90 = percentile(pitch, 90)
    else:
        p10 = p50 = p90 = 0.0

    return np.concatenate(
        [
            abs_d_mean,
            d_std,
            [energy_abs, energy_std, fraction, p10, p50, p90],
        ]
    )


def analyse(samples: np.ndarray) -> Tuple[np.ndarray, VocalStats]:
    """Full feature vector + quality stats for mono float samples at 16 kHz."""
    if samples.ndim != 1:
        samples = samples.reshape(-1)
    matrix, log_energy, f0_all = frame_features(samples)
    n = matrix.shape[0]
    duration = max(n * HOP / SAMPLE_RATE, WINDOW / SAMPLE_RATE)

    threshold = percentile(log_energy, 95) - 2.5
    voiced = (log_energy > threshold) & (log_energy > ABSOLUTE_ENERGY_FLOOR)
    speech_ratio = float(np.mean(voiced)) if n else 0.0

    mask = voiced if int(np.sum(voiced)) >= 3 else np.ones(n, dtype=bool)
    means = np.mean(matrix[mask], axis=0)
    stds = np.std(matrix[mask], axis=0)

    voicing = matrix[:, 6]
    usable = voiced & (voicing >= VOICING_FLOOR) & (f0_all > 0)
    if int(np.sum(usable)) > 0:
        pitch = f0_all[usable]
        f0_mean = float(np.mean(pitch))
        f0_std = float(np.std(pitch))
        f0_range = percentile(pitch, 90) - percentile(pitch, 10)
    else:
        f0_mean = f0_std = f0_range = 0.0

    energy_range = 10.0 * (percentile(log_energy, 90) - percentile(log_energy, 10))

    true_runs, false_runs = _runs(voiced)
    frame_seconds = HOP / SAMPLE_RATE
    mean_run = float(np.mean(true_runs)) * frame_seconds if true_runs else 0.0
    runs_per_second = len(true_runs) / duration if duration > 0 else 0.0
    longest_pause = float(np.max(false_runs)) * frame_seconds if false_runs else 0.0
    syllable_rate = _syllable_rate(log_energy, threshold)

    noise_db = 10.0 * percentile(log_energy, 10)
    speech_db = 10.0 * percentile(log_energy, 90)
    snr = 0.0 if speech_ratio < 0.05 else float(
        np.clip(speech_db - noise_db, 0.0, 60.0)
    )

    peak = float(np.max(np.abs(samples))) if samples.size else 0.0
    peak_dbfs = 20.0 * math.log10(peak) if peak > 1e-6 else -120.0
    clipping = (
        float(np.mean(np.abs(samples) >= 32760.0 / 32768.0)) if samples.size else 0.0
    )

    features = np.concatenate(
        [
            means,
            stds,
            [
                f0_mean,
                f0_std,
                f0_range,
                energy_range,
                speech_ratio,
                mean_run,
                runs_per_second,
                longest_pause,
                syllable_rate,
            ],
            _dynamic_features(matrix, log_energy, f0_all, voiced, mask),
        ]
    )
    stats = VocalStats(
        duration_seconds=float(samples.size / SAMPLE_RATE) if samples.size else 0.0,
        speech_ratio=speech_ratio,
        snr_db=snr,
        peak_dbfs=float(peak_dbfs),
        clipping_ratio=clipping,
        mean_pitch_hz=f0_mean,
        pitch_std_hz=f0_std,
        syllable_rate=syllable_rate,
        longest_pause_s=longest_pause,
        frames=n,
    )
    return features, stats
