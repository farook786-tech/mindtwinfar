# Legacy SQLite → Firestore migration assessment (P2)

Status: **assessed, not executed.** This document records the current state, the
blockers, and a concrete phased plan so the migration can be finished safely
rather than rushed.

Date: 2026-12-09

## 1. Headline finding

**Firestore is already the real source of truth.** The Flutter apps read and
write `users`, `daily_logs`, `clinical_assessments`, `crisis_events`, `vitals`,
`chats`, `appointments`, `medications`, `safety_plans`, `caregiver_links`,
`journal_entries`, `fcm_tokens` and `reminders` directly via
`FirebaseFirestore.instance` (see `docs/DATA_MODEL.md` and `firestore.rules`).

The legacy Express stack in `backend/src/routes/{patients,alerts,messages,realtime,sync}.js`
is a **partly-dead parallel stack** backed by SQLite. Most of `patients.js`,
`alerts.js` and `messages.js` is superseded by direct Firestore writes plus the
listener runner in `backend/src/firebase/`. Rewriting those handlers verbatim to
Firestore would add risk with little product value.

The SQLite dependencies that are still genuinely live are:

| Area | Endpoint(s) | Consumer |
|---|---|---|
| Clinic-code federation | `/api/sync/public/*` (`shared_*` tables) | `architecture/federated_tab.dart`, `treatment_plan_screen.dart`, appointment booking |
| Engagement + reminder stats | `/api/realtime/reminders/*`, `/api/clinical/engagement/*` | `engagement_*` screens |
| PDF reports | `/api/realtime/reports/*` | `treatment_report_screen.dart` |
| SOS / legacy alerts | `/api/alerts/sos` | `backend_api_service.sendSosAlert` (no caller; real SOS goes through Firestore `patient_crisis_reporter.dart`) |

## 2. Why this was not executed in this change

* **No test harness.** The Firestore emulator requires Java (`java -version`
  fails here) and `firebase-tools` is not installed. Neither is available, so a
  Firestore-backed rewrite cannot be run against a real database/security-rules
  environment in this workspace.
* **Data-model incompatibility, not a drop-in swap.** SQLite uses two IDs
  (`patients.id` uuid + `users.id`), while Firestore has **no `patients`
  collection** — `users/{uid}` *is* the patient doc and `patientId == auth.uid`.
  Clinic-code tables (`shared_*`) have **no Firestore schema at all**.
* **Security rules constrain writes.** `PUT /patients` (scores / therapist
  reassignment) and `PATCH /alerts` (severity / description) cannot be
  replicated by a client and would need Admin-SDK callables or rules changes.
* **Risk to a clinical product.** A rushed, untested rewrite of the data layer
  for a mental-health app is not acceptable. The 180 backend tests currently
  exercise the SQLite handlers; replacing them without emulator coverage would
  remove that safety net.

## 3. Target mapping (Firestore = canonical)

Collection-name constants already exist in
`functions/src/logic/constants.js`. The backend currently uses string literals;
a migration should import/duplicate that map (`backend/src/firebase/` is the
right home) instead of re-typing names.

| Legacy SQLite | Firestore |
|---|---|
| `patients p JOIN users u` | `users/{uid}` (`uid == patientId`, `role == 'patient'`, `therapistId`) |
| `patients.therapist_id` | `users/{patientId}.therapistId` (canonical, per `firestore.rules`) |
| `daily_logs` | `daily_logs/{autoId}` (`patientId`, `therapistId`, `timestamp`, camelCase fields) |
| `crisis_alerts` / `clinical_alerts` | `crisis_events/{autoId}` (`eventType`, text `severity`, `acknowledged`, `timestamp`) |
| `conversations` + `messages` | `chats/{sortedUidPair}__` + `chats/{chatId}/messages/{msgId}` |
| `wearable_*` | `vitals` / `vitals_daily` |
| `device_tokens` | `fcm_tokens/{token}` |
| `phq9_assessments` | `clinical_assessments` |
| AI chat `chat_messages` | (stays in SQLite or move to a per-user `chats` doc; low priority) |
| `shared_checkins` / `shared_appointments` / `shared_treatment_plans` / `shared_messages` | **No equivalent** — needs a new clinic-code Firestore model + rules, or retirement |

## 4. Phased plan

1. **Tooling first (prerequisite).** Add `firebase-tools` as a dev dependency in
   `backend/` and require the Firestore emulator in CI (a Java-enabled runner).
   The existing `npm run test:emulator` script
   (`backend/package.json`) already targets
   `backend/tests/emulator/firebase.smoke.json`.
2. **Introduce a data-access layer.** `backend/src/data/repository.js` with
   `getPatient`, `listTherapistPatients`, `listDailyLogs`, `addDailyLog`,
   `listCrisisEvents`, `addCrisisEvent`, `acknowledgeCrisisEvent`,
   `listChatsForUser`, `listChatMessages`, `sendChatMessage`. One Firestore
   implementation (Admin SDK, bypasses rules) + keep the SQLite implementation
   behind `DATA_BACKEND=sqlite|firestore` (default `sqlite`).
3. **Migrate read + create routes** (`patients` reads, `daily-logs`,
   `crisis_events`, `chats`) to the repository and run the emulator suite.
4. **Decide the clinic-code (`sync.js`) and engagement/reports** features: either
   model them in Firestore (new collections + rules + index) or retire them once
   clients move to the direct-Firestore features.
5. **Remove SQLite** only after every live endpoint is on Firestore and the
   emulator suite covers cross-patient / cross-therapist denials.

## 5. Interim safety already in place

* The P0 authorization fixes (`backend/src/middleware/auth.js`,
  `backend/src/routes/{patients,alerts,messages,chat}.js`) apply regardless of
  backing store and are covered by `backend/tests/authorization.test.js`.
* `backend/src/routes/sessionBrief.js` is the reference pattern for bounded
  Admin-SDK reads and should be copied for new Firestore routes.
