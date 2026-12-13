"""Journal emotion inference: trained classifier + multilingual cue prior."""

from __future__ import annotations

import os
import pickle
from typing import Any, Dict

from emotion_cues import rule_scores
from emotion_inference import build_result, combine
from emotion_taxonomy import EMOTION_MODEL_VERSION, LABELS

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
MODEL_PATH = os.path.join(BASE_DIR, "emotion_classifier.pkl")
VECTORIZER_PATH = os.path.join(BASE_DIR, "emotion_vectorizer.pkl")

MAX_INPUT_CHARS = 10000

model: Any = None
vectorizer: Any = None

if os.path.exists(MODEL_PATH) and os.path.exists(VECTORIZER_PATH):
    with open(MODEL_PATH, "rb") as fh:
        model = pickle.load(fh)
    with open(VECTORIZER_PATH, "rb") as fh:
        vectorizer = pickle.load(fh)
    print("Emotion model loaded: emotion_classifier.pkl + emotion_vectorizer.pkl")
else:
    print(
        "WARNING: emotion model files missing. /emotion will return 503 so the "
        "Node bridge falls back to the transcript model's own tone signal."
    )


class EmotionError(Exception):
    def __init__(self, message: str, *, status: int = 503, code: str = "emotion_unavailable"):
        super().__init__(message)
        self.status = status
        self.code = code


def emotion_model_ready() -> bool:
    return model is not None and vectorizer is not None


def analyze_text(text: str) -> Dict[str, Any]:
    if not emotion_model_ready():
        raise EmotionError(
            "Emotion model is not available on this server.",
            status=503,
            code="emotion_unavailable",
        )

    cleaned = (text or "").strip()[:MAX_INPUT_CHARS]
    if not cleaned:
        # An empty entry has no tone to estimate: neutral with zero confidence.
        result = build_result({"neutral": 1.0})
        result["confidence"] = 0.0
        return result

    try:
        matrix = vectorizer.transform([cleaned])
        probabilities = model.predict_proba(matrix)[0]
    except Exception as exc:  # never answer with a guessed label on failure
        print(f"ERROR: emotion model inference failed: {exc}")
        raise EmotionError(
            "Emotion analysis failed.",
            status=503,
            code="emotion_inference_failed",
        ) from exc

    classes = list(model.classes_)
    model_probs = {
        label: float(probabilities[classes.index(label)]) if label in classes else 0.0
        for label in LABELS
    }
    combined = combine(model_probs, rule_scores(cleaned))
    return build_result(combined)
