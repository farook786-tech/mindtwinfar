# MindTwin ML service

FastAPI service used by the Node backend. It exposes:

| Endpoint | Used by | Purpose |
|---|---|---|
| `POST /predict` | check-in risk | Crisis/risk model for free-text check-ins |
| `POST /emotion` | voice journal | Tone of the patient's **words** (sad / happy / tense …) |
| `GET /health` | ops | Readiness |

`/emotion` returns `primary`, `confidence`, `valence` (-1..1), `arousal`
(0..1 tension), `mixed`, the top emotions and `model_version`. It is a
descriptive estimate from text only — never speaker biometrics, never audio —
and it is not a diagnosis.

## Running it

```powershell
cd C:\mindtwin
npx pm2 start ml_service\ecosystem.config.js
npx pm2 save
```

The backend reads `ML_SERVICE_URL` from `backend/.env` (default
`http://127.0.0.1:8000`). If this service is down the backend falls back to the
transcript model's own tone, and the app keeps working.

## Tests

```powershell
cd C:\mindtwin
$env:PYTHONIOENCODING="utf-8"
ml_service\.venv\Scripts\python.exe -m pytest ml_service\tests -q
```

Model data, training and evaluation are documented in `data/README.md`.
