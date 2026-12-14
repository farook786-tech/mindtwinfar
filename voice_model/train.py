"""Train the on-device vocal-delivery model and write the Flutter asset.

    cd voice_model
    python prepare_ravdess.py            # download + unzip RAVDESS (208 MB)
    python train.py

Output: ``assets/models/vocal_delivery_model.json``

The model is deliberately tiny — a regularised logistic regression over 81
hand-built acoustic statistics (means/std of frame features plus clip-level
dynamics). It is applied on the phone after the app extracts those statistics
locally; no audio and no features leave the device.

Labels describe *delivery*, not diagnosis:

    calm      even, relaxed delivery
    animated  lively, high-energy delivery
    tense     strained / agitated delivery
    low       flat, low-energy delivery

Dataset: RAVDESS (Livingstone & Russo, 2018), CC BY-NC-SA 4.0. It is used here
for a research/demo build; see voice_model/README.md for licensing notes and
how to retrain on a commercially licensed or consented corpus.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import sys

import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    f1_score,
)
from sklearn.model_selection import GroupKFold
from sklearn.preprocessing import StandardScaler

import features
import wavio

BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(BASE)
DEFAULT_DATA = os.path.join(BASE, "data")
OUT_PATH = os.path.join(ROOT, "assets", "models", "vocal_delivery_model.json")

MODEL_VERSION = "vocal-delivery-v1.1.0"
CLASSES = ["calm", "animated", "tense", "low"]
CV_FOLDS = 6

# RAVDESS emotion code -> delivery label.
RAVDESS_LABELS = {
    1: "calm",  # neutral
    2: "calm",  # calm
    3: "animated",  # happy
    4: "low",  # sad
    5: "tense",  # angry
    6: "tense",  # fearful
    7: "tense",  # disgust
    8: "animated",  # surprised
}

# Speaker-independent split: actors 21-24 are never seen during training.
TEST_ACTORS = {21, 22, 23, 24}


def parse_row(path: str):
    stem = os.path.splitext(os.path.basename(path))[0]
    parts = stem.split("-")
    if len(parts) != 7:
        return None
    try:
        emotion = int(parts[2])
        actor = int(parts[6])
    except ValueError:
        return None
    label = RAVDESS_LABELS.get(emotion)
    if label is None:
        return None
    return label, actor


def load_dataset(data_dir: str):
    paths = sorted(glob.glob(os.path.join(data_dir, "**", "*.wav"), recursive=True))
    if not paths:
        raise SystemExit(
            f"No WAV files under {data_dir}. Run voice_model/prepare_ravdess.py first."
        )
    rows = []
    skipped = 0
    for index, path in enumerate(paths):
        parsed = parse_row(path)
        if parsed is None:
            skipped += 1
            continue
        label, actor = parsed
        samples, rate = wavio.read_wav(path)
        samples = wavio.resample(samples, rate, features.SAMPLE_RATE)
        vector, _ = features.analyse(samples)
        rows.append((vector, label, actor, path))
        if (index + 1) % 200 == 0:
            print(f"  extracted {index + 1}/{len(paths)}", flush=True)
    if not rows:
        raise SystemExit("No usable RAVDESS rows found.")
    print(f"loaded {len(rows)} clips ({skipped} skipped)")
    return rows


def to_matrix(rows):
    x = np.vstack([row[0] for row in rows])
    y = np.array([row[1] for row in rows])
    actors = np.array([row[2] for row in rows])
    return x, y, actors


def new_model(args):
    """Regularised linear classifier.

    L1 (liblinear, one-vs-rest) won on grouped cross-validation: it discards
    noisy features and generalises across speakers better than the previous
    unregularised multinomial fit. The app still turns the linear scores into a
    normalised confidence with a softmax, and argmax is unchanged, so the
    shipped inference stays a few multiplications.
    """
    return LogisticRegression(
        C=args.c,
        penalty=args.penalty,
        solver=args.solver,
        class_weight="balanced",
        max_iter=3000,
    )


def grouped_cv(x, y, actors, args):
    """Speaker-independent cross-validation over every actor."""
    accuracies, macros = [], []
    for train_idx, test_idx in GroupKFold(n_splits=CV_FOLDS).split(
        x, y, groups=actors
    ):
        scaler = StandardScaler().fit(x[train_idx])
        model = new_model(args)
        model.fit(scaler.transform(x[train_idx]), y[train_idx])
        predicted = model.predict(scaler.transform(x[test_idx]))
        accuracies.append(float(accuracy_score(y[test_idx], predicted)))
        macros.append(float(f1_score(y[test_idx], predicted, average="macro")))
    return accuracies, macros


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data-dir", default=DEFAULT_DATA)
    parser.add_argument("--out", default=OUT_PATH)
    parser.add_argument("--c", type=float, default=0.3)
    parser.add_argument("--penalty", default="l1")
    parser.add_argument("--solver", default="liblinear")
    args = parser.parse_args()

    rows = load_dataset(args.data_dir)
    x, y, actors = to_matrix(rows)
    train_mask = ~np.isin(actors, list(TEST_ACTORS))
    test_mask = ~train_mask

    scaler = StandardScaler().fit(x[train_mask])
    xt = scaler.transform(x[train_mask])
    xv = scaler.transform(x[test_mask])

    model = new_model(args)
    model.fit(xt, y[train_mask])
    predicted = model.predict(xv)

    cv_accuracies, cv_macros = grouped_cv(x, y, actors, args)
    cv_accuracy = float(np.mean(cv_accuracies))
    cv_macro = float(np.mean(cv_macros))

    accuracy = float(accuracy_score(y[test_mask], predicted))
    macro_f1 = float(f1_score(y[test_mask], predicted, average="macro"))
    weighted_f1 = float(f1_score(y[test_mask], predicted, average="weighted"))
    labels = list(model.classes_)
    matrix = confusion_matrix(y[test_mask], predicted, labels=labels).tolist()
    report = classification_report(
        y[test_mask], predicted, labels=labels, output_dict=True, zero_division=0
    )

    print(f"\nSpeaker-independent test (actors {sorted(TEST_ACTORS)}):")
    print(f"  accuracy   {accuracy:.4f}")
    print(f"  macro F1   {macro_f1:.4f}")
    print(f"  weighted   {weighted_f1:.4f}")
    print(f"  confusion  {labels} -> {matrix}")
    print(f"\n{sorted(TEST_ACTORS)} held-out actors + {CV_FOLDS}-fold grouped CV:")
    print(f"  cv accuracy {cv_accuracy:.4f} (+/- {np.std(cv_accuracies):.4f})")
    print(f"  cv macro F1 {cv_macro:.4f} (+/- {np.std(cv_macros):.4f})")

    # Refit on every speaker for the shipped model.
    scaler_all = StandardScaler().fit(x)
    model_all = new_model(args)
    model_all.fit(scaler_all.transform(x), y)

    payload = {
        "model_version": MODEL_VERSION,
        "kind": "vocal_delivery",
        "trained_on": "2026-12-14",
        "dataset": "RAVDESS (CC BY-NC-SA 4.0)",
        "note": (
            "Descriptive delivery estimate from acoustic statistics only. "
            "No speaker identification, no voiceprint, no diagnosis."
        ),
        "inference": (
            "confidence is a softmax over standardised one-vs-rest linear "
            "scores; not a calibrated probability"
        ),
        "hyperparameters": {
            "model": "logistic_regression",
            "penalty": args.penalty,
            "solver": args.solver,
            "C": args.c,
            "classWeight": "balanced",
        },
        "labels": list(model_all.classes_),
        "constants": {
            "sampleRate": features.SAMPLE_RATE,
            "window": features.WINDOW,
            "hop": features.HOP,
            "nfft": features.NFFT,
            "nMels": features.N_MELS,
            "nMfcc": features.N_MFCC,
            "fmin": features.FMIN,
            "fmax": features.FMAX,
            "pitchLagMin": features.PITCH_LAG_MIN,
            "pitchLagMax": features.PITCH_LAG_MAX,
            "voicingFloor": features.VOICING_FLOOR,
        },
        "featureNames": features.FEATURE_NAMES,
        "mean": [round(float(v), 6) for v in scaler_all.mean_],
        "scale": [round(float(v), 6) for v in scaler_all.scale_],
        "coef": [
            [round(float(v), 6) for v in row] for row in model_all.coef_
        ],
        "intercept": [round(float(v), 6) for v in model_all.intercept_],
        "quality": {
            "noisySnrDb": 10.0,
            "quietPeakDbfs": -30.0,
            "clippedRatio": 0.001,
            "silentSpeechRatio": 0.12,
            "shortSeconds": 3.0,
            "slowSyllablesPerSecond": 2.5,
            "briskSyllablesPerSecond": 5.5,
            "longPauseSeconds": 2.5,
        },
        "metrics": {
            "test_actors": sorted(TEST_ACTORS),
            "train_rows": int(train_mask.sum()),
            "test_rows": int(test_mask.sum()),
            "feature_count": int(x.shape[1]),
            "accuracy": round(accuracy, 4),
            "macro_f1": round(macro_f1, 4),
            "weighted_f1": round(weighted_f1, 4),
            "grouped_cv_folds": CV_FOLDS,
            "grouped_cv_accuracy": round(cv_accuracy, 4),
            "grouped_cv_macro_f1": round(cv_macro, 4),
            "labels": labels,
            "confusion_matrix": matrix,
            "per_label": {
                label: {
                    "precision": round(report[label]["precision"], 4),
                    "recall": round(report[label]["recall"], 4),
                    "f1": round(report[label]["f1-score"], 4),
                    "support": int(report[label]["support"]),
                }
                for label in labels
            },
        },
    }

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as handle:
        json.dump(payload, handle, indent=1)
        handle.write("\n")
    print(f"\nwrote {args.out} ({os.path.getsize(args.out) / 1024:.1f} KB)")


if __name__ == "__main__":
    sys.exit(main())
