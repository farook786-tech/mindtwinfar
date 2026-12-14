import os
import pickle
import sys
from typing import List

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import crisis_rules  # noqa: E402  (shared lexicon: crisis_lexicon.json)
<<<<<<< HEAD
import emotion_service  # noqa: E402  (journal emotion model)
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)

from fastapi import FastAPI
from fastapi.responses import JSONResponse
from pydantic import BaseModel

MODEL_PATH = os.path.join(os.path.dirname(__file__), "crisis_classifier.pkl")
VECTORIZER_PATH = os.path.join(os.path.dirname(__file__), "vectorizer.pkl")
<<<<<<< HEAD
MODEL_VERSION = "v1.1.0"

app = FastAPI(
    title="MindTwin Clinical ML Service",
    description="TF-IDF + Logistic Regression crisis triage (crisis_classifier.pkl) "
    "and journal emotion scoring (emotion_classifier.pkl). Returns raw model "
    "output only; escalation and clinical decisions are made by the Node bridge.",
=======
MODEL_VERSION = "v1.0.0"

app = FastAPI(
    title="MindTwin Crisis Detection ML Service",
    description="TF-IDF + Logistic Regression crisis triage model. "
    "Returns raw model output only; escalation decisions are made by the Node bridge.",
>>>>>>> c33b9b9 (Add MindTwin prototype)
    version=MODEL_VERSION,
)

# The model artifacts are trained locally and shipped with the image. If they
# are missing, the service still boots but /predict returns 503 so the Node
# bridge falls back to local phrase detection instead of silently treating
# everything as safe (a false negative would be dangerous in this domain).
model = None
vectorizer = None
if os.path.exists(MODEL_PATH) and os.path.exists(VECTORIZER_PATH):
    with open(MODEL_PATH, "rb") as f:
        model = pickle.load(f)
    with open(VECTORIZER_PATH, "rb") as f:
        vectorizer = pickle.load(f)
    print("Crisis model loaded: crisis_classifier.pkl + vectorizer.pkl")
else:
    print(
        "WARNING: model files missing. /predict will return 503 so the Node "
        "bridge falls back to local detection."
    )


class TextPayload(BaseModel):
    text: str


class PredictResponse(BaseModel):
    crisis_detected: bool
    probability_crisis: float
    model_version: str
    # Shared rule layer (same lexicon as the Node bridge / Flutter fallback).
    # Decision support only: any escalation must be routed to a therapist.
    rule_escalate: bool = False
    rule_matches: List[str] = []
    lexicon_version: str = ""


<<<<<<< HEAD
class EmotionRequest(BaseModel):
    text: str


class EmotionScore(BaseModel):
    label: str
    score: float


class EmotionResponse(BaseModel):
    primary: str
    confidence: float
    valence: float
    arousal: float
    mixed: bool
    emotions: List[EmotionScore]
    model_version: str


@app.get("/")
def root():
    return {
        "service": "MindTwin Clinical ML Service",
        "status": "ok" if model is not None and emotion_service.emotion_model_ready() else "degraded",
=======
@app.get("/")
def root():
    return {
        "service": "MindTwin Crisis Detection ML Service",
        "status": "ok" if model is not None else "degraded",
>>>>>>> c33b9b9 (Add MindTwin prototype)
        "health": "/health",
        "docs": "/docs",
    }


@app.get("/health")
def health():
    return {
        "status": "ok" if model is not None else "degraded",
        "model_version": MODEL_VERSION,
        "model_loaded": model is not None,
<<<<<<< HEAD
        "emotion_model_loaded": emotion_service.emotion_model_ready(),
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
        "lexicon_version": crisis_rules.LEXICON["version"],
        "model_threshold": crisis_rules.MODEL_THRESHOLD,
    }


@app.post("/predict", response_model=PredictResponse)
def predict(payload: TextPayload):
    if model is None or vectorizer is None:
        return JSONResponse(
            status_code=503,
            content={"error": "crisis_model_unavailable", "model_version": MODEL_VERSION},
        )

    raw_text = payload.text or ""
    text = raw_text.lower().strip()
    rules = crisis_rules.decide(raw_text, None)
    rule_fields = {
        "rule_escalate": rules["escalate"],
        "rule_matches": rules["matched_phrases"],
        "lexicon_version": crisis_rules.LEXICON["version"],
    }
    if not text:
        return {
            "crisis_detected": False,
            "probability_crisis": 0.0,
            "model_version": MODEL_VERSION,
            **rule_fields,
        }

    try:
        features = vectorizer.transform([text])
        proba = model.predict_proba(features)[0]
    except Exception as exc:  # never answer "safe" when inference failed
        print(f"ERROR: crisis model inference failed: {exc}")
        return JSONResponse(
            status_code=503,
            content={"error": "crisis_model_inference_failed", "model_version": MODEL_VERSION, **rule_fields},
        )
    # Binary classes are sorted: [safe, crisis] -> proba[1] is the crisis probability.
    probability_crisis = float(proba[1])
    # Recall-oriented operating point (see docs/ML_SAFETY_EVALUATION.md);
    # the default 0.5 cut-off of model.predict() missed paraphrased ideation.
    crisis_detected = probability_crisis >= crisis_rules.MODEL_THRESHOLD

    return {
        "crisis_detected": crisis_detected,
        "probability_crisis": probability_crisis,
        "model_version": MODEL_VERSION,
        **rule_fields,
    }
<<<<<<< HEAD


@app.post("/emotion", response_model=EmotionResponse)
def emotion(payload: EmotionRequest):
    """Estimate the emotional tone of a journal transcript.

    Output is descriptive, not diagnostic: a label (sad / happy / tense ...),
    a valence (-1..1) and a tension/arousal score (0..1), plus the top labels.
    """
    try:
        return emotion_service.analyze_text(payload.text or "")
    except emotion_service.EmotionError as exc:
        return JSONResponse(
            status_code=exc.status,
            content={
                "error": exc.code,
                "message": str(exc),
                "model_version": emotion_service.EMOTION_MODEL_VERSION,
            },
        )
=======
>>>>>>> c33b9b9 (Add MindTwin prototype)
