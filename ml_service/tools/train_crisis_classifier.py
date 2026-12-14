"""Retrain the crisis triage model (TF-IDF + Logistic Regression).

The original classifier had low specificity (~0.30) on the 330-item eval set:
too many neutral / positive / idiom / Hinglish-neutral messages were escalated
above the model threshold. This script retrains it with:

  * the labelled eval set (safety-critical positives), and
  * an augmented set of neutral, positive, idiom, Hinglish-neutral and
    third-party examples (eval/crisis_train_augment.jsonl).

The augment file is training data only; the challenge and blind sets are never
used for fitting and are reported as held-out checks.

Usage (from repo root):
    ml_service/.venv/Scripts/python.exe -I ml_service/tools/train_crisis_classifier.py
    ml_service/.venv/Scripts/python.exe -I ml_service/tools/train_crisis_classifier.py --dry-run
"""
from __future__ import annotations

import argparse
import json
import os
import pickle
import sys
from typing import Iterable

from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.model_selection import GridSearchCV, StratifiedKFold
from sklearn.pipeline import Pipeline

HERE = os.path.dirname(os.path.abspath(__file__))
ML_DIR = os.path.dirname(HERE)
EVAL_DIR = os.path.join(ML_DIR, "eval")
sys.path.insert(0, ML_DIR)
sys.path.insert(0, EVAL_DIR)

import crisis_rules  # noqa: E402

TRAIN_FILES = ("crisis_eval_set.jsonl", "crisis_train_augment.jsonl")
HELD_OUT_FILES = ("crisis_challenge_set.jsonl", "crisis_blind_set.jsonl")
MODEL_PATH = os.path.join(ML_DIR, "crisis_classifier.pkl")
VECTORIZER_PATH = os.path.join(ML_DIR, "vectorizer.pkl")


def load_items(files: Iterable[str]) -> list[dict]:
    items: list[dict] = []
    for name in files:
        path = os.path.join(EVAL_DIR, name)
        with open(path, encoding="utf-8") as handle:
            for line in handle:
                if line.strip():
                    items.append(json.loads(line))
    return items


def metrics(model, vectorizer, items: list[dict], threshold: float) -> dict:
    tp = fp = fn = tn = 0
    for item in items:
        text = (item.get("t") or "").lower().strip()
        if not text:
            proba = 0.0
        else:
            proba = float(model.predict_proba(vectorizer.transform([text]))[0][1])
        predicted = proba >= threshold
        actual = item.get("y") == 1
        if predicted and actual:
            tp += 1
        elif predicted:
            fp += 1
        elif actual:
            fn += 1
        else:
            tn += 1
    return {
        "n": len(items),
        "tp": tp,
        "fp": fp,
        "fn": fn,
        "tn": tn,
        "recall": tp / max(1, tp + fn),
        "specificity": tn / max(1, tn + fp),
        "precision": tp / max(1, tp + fp),
    }


def fmt(label: str, result: dict, threshold: float) -> str:
    return (
        f"  {label:24s} @{threshold:.2f} recall={result['recall']:.3f} "
        f"specificity={result['specificity']:.3f} precision={result['precision']:.3f} "
        f"FP={result['fp']} FN={result['fn']}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true", help="train and report without writing pickles")
    parser.add_argument("--min-df", type=int, default=2, help="minimum document frequency (default: 2)")
    args = parser.parse_args()

    train_items = load_items(TRAIN_FILES)
    texts = [(item.get("t") or "").strip() for item in train_items]
    labels = [1 if item.get("y") == 1 else 0 for item in train_items]
    if len(texts) != len(labels) or not texts:
        raise SystemExit("training data is empty")

    pipeline = Pipeline([
        ("tfidf", TfidfVectorizer(
            lowercase=True,
            strip_accents="unicode",
            ngram_range=(1, 2),
            min_df=args.min_df,
            sublinear_tf=True,
            max_features=30000,
        )),
        ("clf", LogisticRegression(
            max_iter=3000,
            class_weight="balanced",
            solver="liblinear",
        )),
    ])

    # Pick regularization with 5-fold CV on the training pool only.
    # The upper bound is kept at 2.5: higher C starts memorising rare phrases
    # (in-sample recall hits 1.0) without improving held-out specificity.
    search = GridSearchCV(
        pipeline,
        {"clf__C": [0.1, 0.3, 1.0, 2.0, 2.5]},
        cv=StratifiedKFold(n_splits=5, shuffle=True, random_state=42),
        scoring="f1",
        n_jobs=1,
    )
    search.fit(texts, labels)
    model_pipeline = search.best_estimator_
    vectorizer = model_pipeline.named_steps["tfidf"]
    model = model_pipeline.named_steps["clf"]

    print(f"training examples: {len(texts)} (crisis={sum(labels)}, safe={len(labels) - sum(labels)})")
    print(f"best C={search.best_params_['clf__C']}  cv_f1={search.best_score_:.3f}")

    eval_items = load_items(("crisis_eval_set.jsonl",))
    for threshold in (crisis_rules.MODEL_THRESHOLD, 0.5):
        print(f"threshold {threshold:.2f}:")
        print(fmt("eval (train)", metrics(model, vectorizer, eval_items, threshold), threshold))
        for name in HELD_OUT_FILES:
            result = metrics(model, vectorizer, load_items((name,)), threshold)
            print(fmt(name.replace("crisis_", "").replace(".jsonl", ""), result, threshold))

    if args.dry_run:
        print("dry run: model files unchanged")
        return 0

    with open(MODEL_PATH, "wb") as handle:
        pickle.dump(model, handle)
    with open(VECTORIZER_PATH, "wb") as handle:
        pickle.dump(vectorizer, handle)
    print(f"wrote {MODEL_PATH}")
    print(f"wrote {VECTORIZER_PATH}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
