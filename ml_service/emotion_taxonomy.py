"""Single source of truth for the journal emotion model's label space.

The model predicts one of these labels from the *words* of a journal entry.
Valence (-1 unhappy .. +1 happy) and arousal (0 calm .. 1 tense) are used by the
app to draw the "mood" and "tension" meters. These are descriptive signals,
never a diagnosis.
"""

EMOTION_MODEL_VERSION = "emotion-v1.0.0"

# Order is stable: it is the class order used by the trained classifier and by
# emotion_labels.json. Do not reorder without retraining.
EMOTIONS = {
    "happy": {"valence": 0.85, "arousal": 0.60},
    "hopeful": {"valence": 0.55, "arousal": 0.45},
    "calm": {"valence": 0.40, "arousal": 0.15},
    "neutral": {"valence": 0.00, "arousal": 0.30},
    "sad": {"valence": -0.75, "arousal": 0.25},
    "lonely": {"valence": -0.70, "arousal": 0.25},
    "anxious": {"valence": -0.55, "arousal": 0.85},
    "angry": {"valence": -0.65, "arousal": 0.85},
    "tired": {"valence": -0.35, "arousal": 0.15},
    "ashamed": {"valence": -0.65, "arousal": 0.40},
}

LABELS = list(EMOTIONS.keys())

assert set(LABELS) == set(EMOTIONS.keys())
