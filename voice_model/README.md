# On-device vocal delivery model

A small acoustic model that describes **how** a voice-journal entry was spoken
(calm / animated / tense / low energy) and how clean the recording is. It runs
entirely on the phone.

This is **not** speaker recognition and not a voiceprint. No embedding of the
person is computed, no audio is uploaded, and the output is descriptive, never
diagnostic. That is why the app can keep its promise that a voice journal's
audio never leaves the device.

## Where it lives

| Piece | Path |
|---|---|
| Training / reference features | `voice_model/features.py` |
| Trainer | `voice_model/train.py` |
| Shipped weights | `assets/models/vocal_delivery_model.json` |
| Dart port (runs on phone) | `lib/services/voice/vocal_features.dart` |
| WAV reader | `lib/services/voice/wav_decoder.dart` |
| Inference + quality coach | `lib/services/voice/vocal_delivery_service.dart` |
| Result model | `lib/models/vocal_delivery.dart` |
| Parity fixture | `test/fixtures/vocal_parity.*` |
| Journalling UI | `lib/screens/patient/voice_journal_screen.dart` |

The journal records **16 kHz mono WAV**. The same samples are used twice:

1. decoded and analysed locally in a background isolate;
2. uploaded once for speech-to-text, then discarded by the backend.

No second recording and no server-side voice analysis are involved.

## What is measured

49 deterministic statistics per recording, computed from 25 ms / 10 ms frames:

- energy, zero-crossing rate, spectral centroid, rolloff, flatness, flux
- 13 MFCCs (26 mel filters, orthonormal DCT-II)
- pitch via autocorrelation (80–400 Hz), voicing strength
- speech ratio, voiced-run length, runs/second, longest pause
- an energy-envelope peak rate as a rough articulation-rate proxy

Aggregation is mean + std over voiced frames, plus the whole-recording
statistics. A frame is "voiced" only if it is within 25 dB of the loud frames
**and** above an absolute floor, so a silent file is never scored as calm.

## Labels

| Label | Meaning |
|---|---|
| `calm` | even, relaxed delivery |
| `animated` | lively, high-energy delivery |
| `tense` | strained / agitated delivery |
| `low` | flat, low-energy delivery |

Model: multinomial logistic regression over standardised features. Inference
is a handful of multiplications, so the JSON asset is ~7 KB.

The recording-quality coach is heuristic (not learned): signal-to-noise, peak
level, clipping, speech ratio, long pauses, and a clarity score, plus short
non-judgemental tips ("there is background noise…").

## Dataset and measured performance

Training data: [RAVDESS](https://doi.org/10.5281/zenodo.1188976) emotional
speech (Livingstone & Russo, 2018), 1,440 clips from 24 actors, mapped to the
four delivery labels (neutral/calm→calm, happy/surprised→animated,
angry/fearful/disgust→tense, sad→low).

Speaker-independent evaluation — actors 21–24 are never seen in training:

| Metric | Value |
|---|---|
| Accuracy | 0.6875 |
| Macro F1 | 0.6519 |
| Weighted F1 | 0.6814 |
| Test rows | 288 (32 per original emotion) |

Confusion matrix (rows = truth, columns = animated/calm/low/tense):

```
[[49,  2,  2, 11],
 [ 0, 41,  5,  2],
 [ 5, 11, 12,  4],
 [23,  7,  3, 63]]
```

`low` is the weakest class (sad clips are often read as calm). This is an
acted-speech corpus and English-only, so treat the numbers as a sanity check
for a research/demo build, not as clinical validity.

## Licensing before a commercial release

RAVDESS is **CC BY-NC-SA 4.0**, i.e. non-commercial. The shipped JSON is a
derived model trained on it and is included here for a research/demo build.
Before shipping commercially, either:

- retrain on a commercially licensed speech-emotion corpus, or
- collect consented recordings from users (with explicit on-device-only terms)
  and retrain, or
- replace the learned label with the heuristic quality coach only.

The Dart feature extractor and the quality coach contain no dataset-derived
material and are unaffected by this choice.

## Retraining

```powershell
cd voice_model
python prepare_ravdess.py          # downloads 208 MB, extracts data/
# any Python with numpy, scipy, scikit-learn (the ml_service .venv works):
..\ml_service\.venv\Scripts\python.exe train.py
```

`train.py` writes `assets/models/vocal_delivery_model.json` and prints the
speaker-independent metrics. Then regenerate the parity fixture:

```powershell
..\ml_service\.venv\Scripts\python.exe make_parity_fixture.py
cd ..
flutter test test\vocal_features_test.dart
```

The fixture test compares **all 49 features** and the softmax probabilities
between the Python reference and the Dart port. If the two pipelines drift
apart, CI fails — that is the main protection against a model that behaves
differently on a phone than in training.

## Limitations

- Acted emotion, not spontaneous journaling; expect lower accuracy in real use.
- English corpus; Hinglish/Devanagari delivery is not represented.
- Short or noisy clips produce unreliable labels; the UI shows clarity and
  coaching instead of hiding that.
- The model describes delivery, not mood, and must never be used to diagnose
  or to trigger a crisis escalation. Crisis language is handled separately by
  the text pipeline and always shows a non-blocking helpline banner.
