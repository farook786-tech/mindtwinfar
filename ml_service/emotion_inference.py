"""Shared inference helpers for the journal emotion model."""

from __future__ import annotations

from typing import Dict, List

from emotion_taxonomy import EMOTION_MODEL_VERSION, EMOTIONS, LABELS

# The model is the primary signal. Cues are a high-precision multilingual
# prior (journal-domain vocabulary). An even blend keeps explicit words such as
# "tense" or "udaas" from being overridden by the classifier's calm/neutral
# prior on short, out-of-domain entries.
MODEL_WEIGHT = 0.5
CUE_WEIGHT = 0.5


def _normalise(scores: Dict[str, float]) -> Dict[str, float]:
    total = sum(max(0.0, v) for v in scores.values())
    if total <= 0:
        return {}
    return {k: max(0.0, v) / total for k, v in scores.items()}


def combine(
    model_probs: Dict[str, float], cue_scores: Dict[str, float]
) -> Dict[str, float]:
    probs = _normalise({label: float(model_probs.get(label, 0.0)) for label in LABELS})
    if not cue_scores:
        return probs
    cues = _normalise({label: float(cue_scores.get(label, 0.0)) for label in LABELS})
    fused = {
        label: MODEL_WEIGHT * probs.get(label, 0.0) + CUE_WEIGHT * cues.get(label, 0.0)
        for label in LABELS
    }
    return _normalise(fused)


def build_result(probs: Dict[str, float]) -> dict:
    ranked = sorted(
        ((label, max(0.0, float(score))) for label, score in probs.items()),
        key=lambda item: item[1],
        reverse=True,
    )
    if not ranked:
        ranked = [("neutral", 1.0)]

    primary, confidence = ranked[0]
    top_two = ranked[:2]
    second_label, second_score = top_two[1] if len(top_two) > 1 else (None, 0.0)

    mixed = False
    if second_label is not None and second_score >= 0.25:
        gap = abs(
            EMOTIONS[primary]["valence"] - EMOTIONS[second_label]["valence"]
        )
        mixed = gap >= 0.7

    valence = sum(
        score * EMOTIONS.get(label, EMOTIONS["neutral"])["valence"]
        for label, score in ranked
    )
    arousal = sum(
        score * EMOTIONS.get(label, EMOTIONS["neutral"])["arousal"]
        for label, score in ranked
    )

    emotions = [
        {"label": label, "score": round(score, 4)}
        for label, score in ranked[:5]
        if score >= 0.03
    ]

    return {
        "primary": primary,
        "confidence": round(confidence, 4),
        "valence": round(max(-1.0, min(1.0, valence)), 4),
        "arousal": round(max(0.0, min(1.0, arousal)), 4),
        "mixed": mixed,
        "emotions": emotions,
        "model_version": EMOTION_MODEL_VERSION,
    }
