"""Prepare GoEmotions splits for the journal emotion model.

Downloads the public GoEmotions simplified TSV files (if not cached), maps the
28 fine-grained labels onto MindTwin's 10 journal emotions, and writes compact
JSONL files. The raw dataset is NOT committed; only the trained model and the
small curated seed/holdout files are.

Usage:
    python tools/prepare_emotion_data.py
    python tools/prepare_emotion_data.py --force
"""

from __future__ import annotations

import argparse
import csv
import html
import json
import os
import re
import sys
import urllib.request

BASE_URL = (
    "https://raw.githubusercontent.com/google-research/google-research/"
    "master/goemotions/data"
)
FILES = ("train.tsv", "dev.tsv", "test.tsv", "emotions.txt")

# GoEmotions fine-grained label -> MindTwin journal emotion.
LABEL_MAP = {
    "joy": "happy",
    "amusement": "happy",
    "excitement": "happy",
    "love": "happy",
    "gratitude": "happy",
    "admiration": "happy",
    "approval": "happy",
    "pride": "happy",
    "optimism": "hopeful",
    "relief": "calm",
    "sadness": "sad",
    "grief": "sad",
    "disappointment": "sad",
    "remorse": "ashamed",
    "embarrassment": "ashamed",
    "nervousness": "anxious",
    "fear": "anxious",
    "anger": "angry",
    "annoyance": "angry",
    "disapproval": "angry",
    "disgust": "angry",
    "neutral": "neutral",
}
# Labels we deliberately drop: they are mostly conversational acts, not tone.
DROPPED = {
    "caring",
    "desire",
    "realization",
    "surprise",
    "curiosity",
    "confusion",
}

URL_RE = re.compile(r"https?://\S+|www\.\S+")
MENTION_RE = re.compile(r"@\w+")
SPACE_RE = re.compile(r"\s+")


def download(cache_dir: str, force: bool = False) -> None:
    os.makedirs(cache_dir, exist_ok=True)
    for name in FILES:
        path = os.path.join(cache_dir, name)
        if os.path.exists(path) and not force:
            continue
        url = f"{BASE_URL}/{name}"
        print(f"Downloading {url}")
        urllib.request.urlretrieve(url, path)


def load_label_names(cache_dir: str) -> list[str]:
    with open(os.path.join(cache_dir, "emotions.txt"), "r", encoding="utf-8") as fh:
        return [line.strip() for line in fh if line.strip()]


def clean_text(raw: str) -> str:
    text = html.unescape(raw or "")
    text = text.replace("\u200b", " ").replace("\ufeff", " ")
    text = URL_RE.sub(" ", text)
    text = MENTION_RE.sub(" ", text)
    text = text.replace("&gt;", " ").replace("&lt;", " ")
    text = SPACE_RE.sub(" ", text).strip()
    # Drop Reddit quote markers and leading punctuation noise.
    text = text.lstrip("> ").strip()
    return text[:500]


def target_label(raw_ids: str, names: list[str]) -> str | None:
    targets = set()
    for part in raw_ids.split(","):
        part = part.strip()
        if not part.isdigit():
            continue
        idx = int(part)
        if idx < 0 or idx >= len(names):
            continue
        name = names[idx]
        if name in LABEL_MAP:
            targets.add(LABEL_MAP[name])
    # Multi-label comments that disagree on the broad tone are ambiguous: drop.
    return targets.pop() if len(targets) == 1 else None


def read_rows(path: str, names: list[str], seen: set[str], blocked: set[str]):
    with open(path, "r", encoding="utf-8", newline="") as fh:
        for row in csv.reader(fh, delimiter="\t"):
            if len(row) < 2:
                continue
            text = clean_text(row[0])
            if len(text) < 3 or not any(ch.isalpha() for ch in text):
                continue
            key = text.lower()
            if key in seen or key in blocked:
                continue
            label = target_label(row[1], names)
            if label is None:
                continue
            seen.add(key)
            yield text, label


def write_jsonl(path: str, rows: list[dict]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        for row in rows:
            fh.write(json.dumps(row, ensure_ascii=False) + "\n")
    print(f"Wrote {len(rows)} rows -> {path}")


def cap_per_class(rows: list[dict], cap: int, seed: int = 7) -> list[dict]:
    """Deterministically interleave classes so each class is equally weighted."""
    import random

    rng = random.Random(seed)
    by_label: dict[str, list[dict]] = {}
    for row in rows:
        by_label.setdefault(row["label"], []).append(row)
    out: list[dict] = []
    for label in sorted(by_label):
        bucket = by_label[label]
        rng.shuffle(bucket)
        out.extend(bucket[:cap])
    rng.shuffle(out)
    return out


def load_texts(path: str) -> set[str]:
    if not os.path.exists(path):
        return set()
    texts = set()
    with open(path, "r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            try:
                texts.add(json.loads(line)["text"].strip().lower())
            except (ValueError, KeyError):
                continue
    return texts


def main() -> int:
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser = argparse.ArgumentParser()
    parser.add_argument("--cache-dir", default=os.path.join(here, "data", "_goemotions"))
    parser.add_argument("--out-dir", default=os.path.join(here, "data"))
    parser.add_argument("--max-per-class", type=int, default=2500)
    parser.add_argument("--eval-max-per-class", type=int, default=400)
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()

    download(args.cache_dir, force=args.force)
    names = load_label_names(args.cache_dir)

    blocked = load_texts(os.path.join(here, "data", "emotion_seed.jsonl"))
    blocked |= load_texts(os.path.join(here, "data", "emotion_holdout.jsonl"))

    seen: set[str] = set()
    train_rows = [
        {"text": text, "label": label, "source": "goemotions"}
        for text, label in read_rows(
            os.path.join(args.cache_dir, "train.tsv"), names, seen, blocked
        )
    ]
    # dev.tsv adds a little more training variety; test.tsv stays unseen.
    train_rows += [
        {"text": text, "label": label, "source": "goemotions"}
        for text, label in read_rows(
            os.path.join(args.cache_dir, "dev.tsv"), names, seen, blocked
        )
    ]
    eval_seen = set(blocked)
    eval_rows = [
        {"text": text, "label": label, "source": "goemotions"}
        for text, label in read_rows(
            os.path.join(args.cache_dir, "test.tsv"), names, eval_seen, blocked
        )
    ]

    train_rows = cap_per_class(train_rows, args.max_per_class)
    eval_rows = cap_per_class(eval_rows, args.eval_max_per_class, seed=11)

    write_jsonl(os.path.join(args.out_dir, "emotion_train.jsonl"), train_rows)
    write_jsonl(os.path.join(args.out_dir, "emotion_eval.jsonl"), eval_rows)

    counts: dict[str, int] = {}
    for row in train_rows:
        counts[row["label"]] = counts.get(row["label"], 0) + 1
    print("Training class counts:", json.dumps(counts, sort_keys=True))
    missing = sorted(set(LABEL_MAP.values()) - set(counts))
    if missing:
        print(f"WARNING: no GoEmotions rows for {missing}; the curated seed covers them.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
