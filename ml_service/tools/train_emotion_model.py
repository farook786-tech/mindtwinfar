"""Train the journal emotion classifier and write the shipped artifacts.

Run from ml_service/:
    .venv/Scripts/python.exe tools/prepare_emotion_data.py
    .venv/Scripts/python.exe tools/train_emotion_model.py

Artifacts (committed, consumed by main.py):
    emotion_classifier.pkl
    emotion_vectorizer.pkl
    emotion_labels.json
    emotion_metrics.json

The raw GoEmotions text is not committed (see data/README.md); the small
curated seed + multilingual holdout are.
"""

from __future__ import annotations

import argparse
import json
import os
import pickle
import sys
from datetime import date

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, BASE_DIR)

from sklearn.feature_extraction.text import TfidfVectorizer  # noqa: E402
from sklearn.linear_model import LogisticRegression  # noqa: E402
from sklearn.metrics import accuracy_score, classification_report, f1_score  # noqa: E402
from sklearn.pipeline import FeatureUnion  # noqa: E402

from emotion_cues import rule_scores  # noqa: E402
from emotion_inference import build_result, combine  # noqa: E402
from emotion_taxonomy import EMOTION_MODEL_VERSION, LABELS  # noqa: E402


def read_jsonl(path: str) -> list[dict]:
    rows: list[dict] = []
    with open(path, "r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            row = json.loads(line)
            text = str(row.get("text", "")).strip()
            label = str(row.get("label", "")).strip()
            if text and label in LABELS:
                rows.append({"text": text, "label": label, "source": row.get("source", "seed")})
    return rows


def dedupe(rows: list[dict]) -> list[dict]:
    seen: set[str] = set()
    out: list[dict] = []
    for row in rows:
        key = row["text"].strip().lower()
        if key in seen:
            continue
        seen.add(key)
        out.append(row)
    return out


def build_vectorizer() -> FeatureUnion:
    return FeatureUnion(
        [
            (
                "word",
                TfidfVectorizer(
                    ngram_range=(1, 2),
                    min_df=1,
                    max_features=40000,
                    sublinear_tf=True,
                    strip_accents="unicode",
                    lowercase=True,
                ),
            ),
            (
                "char",
                TfidfVectorizer(
                    analyzer="char_wb",
                    ngram_range=(3, 5),
                    min_df=2,
                    max_features=30000,
                    sublinear_tf=True,
                    lowercase=True,
                ),
            ),
        ]
    )


def evaluate(rows: list[dict], model, vectorizer) -> dict:
    if not rows:
        return {"rows": 0}
    texts = [row["text"] for row in rows]
    truth = [row["label"] for row in rows]
    matrix = vectorizer.transform(texts)
    model_probs = model.predict_proba(matrix)
    classes = list(model.classes_)

    fused_pred: list[str] = []
    model_pred: list[str] = []
    for index, text in enumerate(texts):
        probs = {label: float(model_probs[index][classes.index(label)]) for label in classes}
        fused = combine(probs, rule_scores(text))
        fused_pred.append(build_result(fused)["primary"])
        model_pred.append(classes[int(model_probs[index].argmax())])

    report = classification_report(
        truth, fused_pred, labels=LABELS, zero_division=0, output_dict=True
    )
    model_report = classification_report(
        truth, model_pred, labels=LABELS, zero_division=0, output_dict=True
    )
    return {
        "rows": len(rows),
        "accuracy": round(accuracy_score(truth, fused_pred), 4),
        "macro_f1": round(f1_score(truth, fused_pred, labels=LABELS, average="macro", zero_division=0), 4),
        "weighted_f1": round(
            f1_score(truth, fused_pred, labels=LABELS, average="weighted", zero_division=0), 4
        ),
        "model_only": {
            "accuracy": round(accuracy_score(truth, model_pred), 4),
            "macro_f1": round(
                f1_score(truth, model_pred, labels=LABELS, average="macro", zero_division=0), 4
            ),
        },
        "per_label": {
            label: {
                "precision": round(report[label]["precision"], 4),
                "recall": round(report[label]["recall"], 4),
                "f1": round(report[label]["f1-score"], 4),
                "support": int(report[label]["support"]),
            }
            for label in LABELS
        },
        "model_only_per_label": {
            label: {
                "precision": round(model_report[label]["precision"], 4),
                "recall": round(model_report[label]["recall"], 4),
                "f1": round(model_report[label]["f1-score"], 4),
            }
            for label in LABELS
        },
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=BASE_DIR)
    parser.add_argument("--train", default=os.path.join(BASE_DIR, "data", "emotion_train.jsonl"))
    parser.add_argument("--eval", default=os.path.join(BASE_DIR, "data", "emotion_eval.jsonl"))
    parser.add_argument(
        "--seed", default=os.path.join(BASE_DIR, "data", "emotion_seed.jsonl")
    )
    parser.add_argument(
        "--holdout", default=os.path.join(BASE_DIR, "data", "emotion_holdout.jsonl")
    )
    parser.add_argument(
        "--test", default=os.path.join(BASE_DIR, "data", "emotion_final_test.jsonl")
    )
    args = parser.parse_args()

    if not os.path.exists(args.train):
        print(
            "Missing data/emotion_train.jsonl. Run tools/prepare_emotion_data.py first.",
            file=sys.stderr,
        )
        return 2

    goemotions = read_jsonl(args.train)
    seed = read_jsonl(args.seed)
    if not seed:
        print("Missing or empty data/emotion_seed.jsonl", file=sys.stderr)
        return 2
    train_rows = dedupe(seed + goemotions)
    print(f"Training rows: {len(train_rows)} ({len(seed)} curated, {len(goemotions)} GoEmotions)")

    texts = [row["text"] for row in train_rows]
    labels = [row["label"] for row in train_rows]

    vectorizer = build_vectorizer()
    matrix = vectorizer.fit_transform(texts)
    model = LogisticRegression(
        C=0.5,
        class_weight="balanced",
        max_iter=3000,
        solver="lbfgs",
        n_jobs=-1,
    )
    model.fit(matrix, labels)
    print(f"Vocabulary: word+char, {matrix.shape[1]} features")

    goemotions_eval = evaluate(read_jsonl(args.eval), model, vectorizer)
    holdout_eval = evaluate(read_jsonl(args.holdout), model, vectorizer)
    test_eval = evaluate(read_jsonl(args.test), model, vectorizer)

    metrics = {
        "model_version": EMOTION_MODEL_VERSION,
        "trained_on": date.today().isoformat(),
        "labels": LABELS,
        "train_rows": len(train_rows),
        "curated_seed_rows": len(seed),
        "goemotions_rows": len(goemotions),
        "goemotions_eval": goemotions_eval,
        "multilingual_dev": holdout_eval,
        "multilingual_test": test_eval,
    }

    with open(os.path.join(args.out_dir, "emotion_classifier.pkl"), "wb") as fh:
        pickle.dump(model, fh, protocol=4)
    with open(os.path.join(args.out_dir, "emotion_vectorizer.pkl"), "wb") as fh:
        pickle.dump(vectorizer, fh, protocol=4)
    with open(os.path.join(args.out_dir, "emotion_labels.json"), "w", encoding="utf-8") as fh:
        json.dump(
            {"labels": LABELS, "model_version": EMOTION_MODEL_VERSION},
            fh,
            indent=2,
        )
    with open(os.path.join(args.out_dir, "emotion_metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, indent=2)
        fh.write("\n")

    print("\nGoEmotions test split (English):")
    print(
        f"  fused macro-F1 {goemotions_eval['macro_f1']} | "
        f"model-only macro-F1 {goemotions_eval['model_only']['macro_f1']}"
    )
    print("Multilingual journal holdout:")
    print(
        f"  fused macro-F1 {holdout_eval['macro_f1']} | "
        f"model-only macro-F1 {holdout_eval['model_only']['macro_f1']}"
    )
    print("Held-out multilingual test (never used for tuning):")
    print(
        f"  fused macro-F1 {test_eval['macro_f1']} | "
        f"model-only macro-F1 {test_eval['model_only']['macro_f1']}"
    )
    print("Per-label F1 (held-out test):")
    for label in LABELS:
        row = test_eval["per_label"][label]
        print(
            f"  {label:8s} p={row['precision']:.2f} r={row['recall']:.2f} "
            f"f1={row['f1']:.2f} n={row['support']}"
        )
    print("\nArtifacts written to", args.out_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
