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

1. decoded and analysed locally (mobile: background isolate; web: main thread);
2. uploaded once for speech-to-text, then discarded by the backend.

No second recording and no server-side voice analysis are involved.

## Mobile and web

The model and feature extractor are platform-agnostic Dart: the same asset is
loaded and the same inference runs on Android, iOS and Flutter web.

- Mobile keeps recordings as files in app documents and journal rows in
  SQLite; the delivery readout is stored locally with the row.
- Web records WAV via `record_web`, analyses the in-memory bytes (nothing is
  sent anywhere), keeps journal metadata in `localStorage`, and does not
  persist the audio itself. A saved web entry can be read and shared, but not
  replayed, re-transcribed or re-analysed.
- Playback and the delivery readout are only ever populated from on-device
  data; neither is written to Firestore or shared with a therapist.

## What is measured

81 deterministic statistics per recording, computed from 25 ms / 10 ms frames:

- energy, zero-crossing rate, spectral centroid, rolloff, flatness, flux
- 13 MFCCs (26 mel filters, orthonormal DCT-II)
- pitch via autocorrelation (80–400 Hz), voicing strength
- speech ratio, voiced-run length, runs/second, longest pause
- an energy-envelope peak rate as a rough articulation-rate proxy
- dynamics: frame-to-frame MFCC change (mean absolute and std), energy change,
  the fraction of the clip that is genuinely pitched, and pitch percentiles
  (p10 / p50 / p90)

Aggregation is mean + std over voiced frames, plus the whole-recording
statistics and the dynamics block. A frame is "voiced" only if it is within
25 dB of the loud frames **and** above an absolute floor, so a silent file is
never scored as calm.

## Labels

| Label | Meaning |
|---|---|
| `calm` | even, relaxed delivery |
| `animated` | lively, high-energy delivery |
| `tense` | strained / agitated delivery |
| `low` | flat, low-energy delivery |

Model (`vocal-delivery-v1.1.0`): L1-regularised logistic regression
(C = 0.3, balanced class weights, one-vs-rest) over standardised features.
Inference is a handful of multiplications, so the JSON asset is ~10 KB.
Reported confidence is a softmax over the linear scores (the same argmax as
the classifier's `predict`), not a calibrated probability.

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
| Accuracy | 0.7208 |
| Macro F1 | 0.6763 |
| Weighted F1 | 0.7135 |
| Test rows | 240 (60 per held-out actor) |
| 6-fold grouped CV accuracy | 0.6493 ± 0.0626 |
| 6-fold grouped CV macro F1 | 0.6171 ± 0.0635 |

Confusion matrix (rows = truth, columns = animated/calm/low/tense):

```
[[45,  3,  3, 13],
 [ 0, 41,  3,  4],
 [ 5, 10, 12,  5],
 [13,  5,  3, 75]]
```

`low` is still the weakest class (F1 0.45; sad clips are often read as calm).
This is an acted-speech corpus and English-only, so treat the numbers as a
sanity check for a research/demo build, not as clinical validity.

### How v1.1 was chosen

The previous release (`v1.0.0`) used 49 features and an unregularised
multinomial logistic regression: 0.6875 accuracy / 0.6519 macro F1 on the
held-out actors, and 0.5861 macro F1 under 6-fold grouped cross-validation.

Experiments compared logistic regression (L1/L2, several C values), RBF SVM,
extra trees and gradient boosting, plus three feature extensions: MFCC
deltas/prosody, second-order MFCC deltas, and jitter/shimmer/spectral-slope
voice-quality measures. Feature selection and L1 sparsity were also tried.
The chosen model adds the MFCC/energy-dynamics block and uses L1 with C = 0.3:
it improves both the fixed speaker split and grouped CV, and keeps inference
to one dot product per label. The extra jitter/shimmer/slope features and the
tree models did not beat this on grouped CV, so they were left out.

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

The fixture test compares **all 81 features** and the softmax probabilities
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
