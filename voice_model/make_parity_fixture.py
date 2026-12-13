"""Write a deterministic WAV + reference features for the Dart parity test.

    python voice_model/make_parity_fixture.py

Creates:
    test/fixtures/vocal_parity.wav
    test/fixtures/vocal_parity_features.json

The Flutter test decodes the same WAV and recomputes the vector with
``VocalFeatureExtractor``; any divergence between the Python training pipeline
and the on-device port fails CI. The signal is synthetic, so the fixture has no
dataset licence attached.
"""

from __future__ import annotations

import json
import os

import numpy as np

import features
import wavio

BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(BASE)
OUT_DIR = os.path.join(ROOT, "test", "fixtures")


def synth() -> np.ndarray:
    sr = features.SAMPLE_RATE
    seconds = 3.4
    t = np.arange(int(sr * seconds)) / sr

    def voice(start: float, end: float, f0: float, sweep: float) -> np.ndarray:
        out = np.zeros_like(t)
        mask = (t >= start) & (t < end)
        local = t[mask] - start
        pitch = f0 + sweep * (local / max(end - start, 1e-6))
        phase = 2.0 * np.pi * np.cumsum(pitch) / sr
        # Rough glottal source: fundamental + harmonics, decaying with index.
        tone = (
            np.sin(phase)
            + 0.45 * np.sin(2.0 * phase)
            + 0.25 * np.sin(3.0 * phase)
            + 0.12 * np.sin(4.0 * phase)
        )
        syllable = (0.55 + 0.45 * np.sin(2.0 * np.pi * 4.2 * local)) ** 2
        out[mask] = 0.32 * tone * syllable
        return out

    signal = voice(0.55, 1.25, 150.0, 60.0) + voice(1.75, 2.55, 205.0, -25.0)

    # Deterministic low-level "room noise" from a fixed 32-bit LCG.
    state = np.uint32(0x12345678)
    noise = np.empty(t.size, dtype=np.float64)
    for i in range(noise.size):
        state = np.uint32((np.uint64(state) * np.uint64(1664525) + np.uint64(1013904223)) & 0xFFFFFFFF)
        noise[i] = (int(state) / 4294967296.0) * 2.0 - 1.0
    signal += 0.004 * noise

    # A short clipped burst, so the quality coach's clipping path is exercised.
    signal[int(0.10 * sr) : int(0.16 * sr)] = 1.0
    return signal


def predict(model, vector):
    """Mirror of the Dart softmax inference, for the inference parity test."""
    import math

    mean = model["mean"]
    scale = model["scale"]
    z = [
        (value - mu) / (sc if abs(sc) > 1e-9 else 1.0)
        for value, mu, sc in zip(vector, mean, scale)
    ]
    logits = []
    for row, intercept in zip(model["coef"], model["intercept"]):
        logits.append(intercept + sum(w * value for w, value in zip(row, z)))
    top = max(logits)
    exp = [math.exp(value - top) for value in logits]
    total = sum(exp)
    return {
        label: float(value / total) for label, value in zip(model["labels"], exp)
    }


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    wav_path = os.path.join(OUT_DIR, "vocal_parity.wav")
    wavio.write_wav(wav_path, synth(), features.SAMPLE_RATE)

    samples, rate = wavio.read_wav(wav_path)
    assert rate == features.SAMPLE_RATE
    vector, stats = features.analyse(samples)

    payload = {
        "generator": "voice_model/make_parity_fixture.py",
        "constants": {
            "sampleRate": features.SAMPLE_RATE,
            "window": features.WINDOW,
            "hop": features.HOP,
            "nfft": features.NFFT,
            "nMels": features.N_MELS,
            "nMfcc": features.N_MFCC,
            "fmin": features.FMIN,
            "fmax": features.FMAX,
        },
        "featureNames": features.FEATURE_NAMES,
        "features": [float(v) for v in vector],
        "stats": stats.as_dict(),
    }

    model_path = os.path.join(ROOT, "assets", "models", "vocal_delivery_model.json")
    if os.path.exists(model_path):
        with open(model_path, "r", encoding="utf-8") as handle:
            model = json.load(handle)
        payload["modelProbabilities"] = predict(model, vector)

    json_path = os.path.join(OUT_DIR, "vocal_parity_features.json")
    with open(json_path, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, indent=2)
        handle.write("\n")
    print(f"wrote {wav_path} ({os.path.getsize(wav_path) / 1024:.1f} KB)")
    print(f"wrote {json_path} ({len(vector)} features)")


if __name__ == "__main__":
    main()
