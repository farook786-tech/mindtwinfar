# Emotion model data

The journal emotion model is trained on a combination of:

1. **GoEmotions** (Google Research, arXiv:2005.00547) — ~58k Reddit comments
   labelled with 27 fine-grained emotions. We map a subset onto MindTwin's ten
   journal emotions. The raw TSV files are **not committed**; fetch them with
   `tools/prepare_emotion_data.py`. See the upstream repository for the dataset's
   own licence and citation requirements.
2. **Curated journal seed** (`emotion_seed.jsonl`) — 221 short sentences in
   English, Hinglish and Devanagari covering everyday mental-health journaling,
   including negation ("I am not sad", "tension nahi hai"). Written for this
   project.
3. **High-precision cues** (`../emotion_cues.py`) — a small multilingual lexicon
   blended with the classifier as a 50% prior. This is what makes short
   Hinglish/Devanagari entries usable when the English-trained model has little
   data for them. Cues can never fire on a negated mood word ("not sad",
   "udaas nahi").

## Evaluation

Reported by `tools/train_emotion_model.py` and stored in
`../emotion_metrics.json`:

| Set | What it is | Fused macro-F1 | Model-only macro-F1 |
|---|---|---|---|
| GoEmotions test | English Reddit comments mapped to 10 labels | ~0.44 | ~0.45 |
| Multilingual dev | 60 curated journal sentences used for tuning | ~0.97 | ~0.31 |
| Multilingual test | 50 fresh sentences **never used for tuning** | **~0.69** | ~0.34 |

The fused score is the number that matters for the app: short journal entries,
especially code-mixed ones, are carried by the multilingual cue prior. GoEmotions
is a noisy proxy for a therapy journal (sarcasm, memes, Reddit in-jokes) and is
used mainly to give the classifier broad English vocabulary.

This is a **descriptive tone estimate, not a diagnostic instrument**. It is not
validated for clinical decision-making, and the app never uses it to escalate a
crisis. Explicit risk language is handled separately by the crisis rules in
`crisis_lexicon.json`.

## Reproducing

```bash
cd ml_service
python -m venv .venv
.venv/Scripts/pip install -r requirements.txt
.venv/Scripts/python tools/prepare_emotion_data.py   # downloads GoEmotions
.venv/Scripts/python tools/train_emotion_model.py
```

Artifacts written to `ml_service/`:

- `emotion_classifier.pkl` (LogisticRegression)
- `emotion_vectorizer.pkl` (word 1–2 grams + char 3–5 grams TF-IDF)
- `emotion_labels.json`
- `emotion_metrics.json`

`data/emotion_train.jsonl`, `data/emotion_eval.jsonl` and
`data/_goemotions/` are generated and git-ignored.
