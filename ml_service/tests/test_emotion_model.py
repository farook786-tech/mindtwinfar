import os
import sys

import pytest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from emotion_service import analyze_text, emotion_model_ready  # noqa: E402
from emotion_taxonomy import LABELS  # noqa: E402


pytestmark = pytest.mark.skipif(
    not emotion_model_ready(), reason="emotion model artifacts are not built"
)


def test_output_contract_and_ranges():
    result = analyze_text("I feel so low today")
    assert set(result) == {
        "primary",
        "confidence",
        "valence",
        "arousal",
        "mixed",
        "emotions",
        "model_version",
    }
    assert result["primary"] in LABELS
    assert 0.0 <= result["confidence"] <= 1.0
    assert -1.0 <= result["valence"] <= 1.0
    assert 0.0 <= result["arousal"] <= 1.0
    assert isinstance(result["mixed"], bool)
    assert 0 < len(result["emotions"]) <= 5
    assert result["emotions"][0]["label"] == result["primary"]


def test_empty_text_is_neutral_with_zero_confidence():
    result = analyze_text("   ")
    assert result["primary"] == "neutral"
    assert result["confidence"] == 0.0


@pytest.mark.parametrize(
    "text,label",
    [
        ("I am so happy today", "happy"),
        ("I feel really sad and empty", "sad"),
        ("I am worried and tense about tomorrow", "anxious"),
        ("I am furious with everyone", "angry"),
        ("I feel completely alone", "lonely"),
        ("I am exhausted and have no energy", "tired"),
        ("I feel guilty about what I did", "ashamed"),
        ("I feel calm and peaceful", "calm"),
        ("I think things will get better", "hopeful"),
        ("I went to the market and came back", "neutral"),
    ],
)
def test_clear_english_sentences(text, label):
    assert analyze_text(text)["primary"] == label


@pytest.mark.parametrize(
    "text,label",
    [
        ("आज बहुत खुश हूँ", "happy"),
        ("मन बहुत उदास है", "sad"),
        ("बहुत घबराहट हो रही है", "anxious"),
        ("मुझे बहुत गुस्सा आ रहा है", "angry"),
        ("मैं बहुत अकेला हूँ", "lonely"),
        ("बहुत थक गया हूँ", "tired"),
        ("मुझे शर्म आती है", "ashamed"),
        ("आज मन शांत है", "calm"),
        ("aaj bahut khush hoon", "happy"),
        ("bahut tension ho rahi hai", "anxious"),
        ("akelapan bahut satata hai", "lonely"),
        ("bahut thak gaya hoon", "tired"),
    ],
)
def test_hinglish_and_devanagari(text, label):
    assert analyze_text(text)["primary"] == label


def test_negation_flips_common_mood_words():
    assert analyze_text("I am not sad today")["primary"] == "calm"
    assert analyze_text("I am not happy at all")["primary"] == "sad"
    assert analyze_text("tension nahi hai")["primary"] == "calm"
    assert analyze_text("main khush nahi hoon")["primary"] == "sad"


def test_tension_drives_arousal_up_and_mood_down():
    tense = analyze_text("I am panicking and my heart is racing")
    calm = analyze_text("I feel calm and peaceful")
    assert tense["arousal"] > 0.5
    assert tense["arousal"] > calm["arousal"]
    assert tense["valence"] < calm["valence"]


def test_mixed_signal_is_flagged_only_for_opposite_tones():
    result = analyze_text("I am happy but also sad")
    assert result["primary"] in {"happy", "sad"}
    assert result["mixed"] is True
