# Watch / Live Heart-Rate — Session State

Last updated: 2026-12-14

## What is working

| Piece | State |
|---|---|
| Android toolchain | OK — SDK 36, licenses accepted |
| JDK used by Flutter | `C:\Users\Acer\tools\jdk21` (Temurin 21) — set via `flutter config --jdk-dir` |
| Flutter used for builds | `C:\Users\Acer\tools\flutter_3_41_2` (project's native version) |
| Firebase config | `google-services.json` in `android/app/`, `android/app/src/patient/`, `android/app/src/therapist/` — project `mindtwin-60879` |
| Firestore | Spark plan, `asia-south1`, rules deployed and working |
| Patient account | `irfankhan31047@gmail.com` (uid `YJX0U73b09UpkaEOInMorlPArMr1`) — claim `role=patient` |
| Therapist account | `irfankhanjaffer@gmail.com` (uid `6lpmK9qK99gHg9SWwqnhpYiZm0u2`) — claim `role=therapist`, 2 patients linked |
| Watch app (APK) | Built + installed on SM-R870 (Galaxy Watch4, API 36) |
| Watch-to-cloud HR | **Working** — watch writes `source: wear_os` to Firestore about once per minute; patient and therapist views verified |
| Watch permissions | `health.READ_HEART_RATE`, `health.READ_HEALTH_DATA_IN_BACKGROUND`, `POST_NOTIFICATIONS` granted via adb |
| Phone app | Built + installed (`com.mindtwin.patient`), patient signed in, Health Connect read allowed |

## Current status

The watch is bonded to the user's Nothing Phone (4a), not the Moto G37 test phone.
Do not reset or re-pair it. The direct watch-to-Firestore Wi-Fi lane is implemented
in the repo and was verified in a live session, so Data Layer pairing is not required
for the live feed.

- Watch app can upload `source: wear_os` heart-rate documents directly to Firestore
  (Wi-Fi) when provisioned with patient uid/refresh token/therapistId via adb.
- Phone Data Layer lane remains in code as a fallback path (same 1/min dedupe).
- Patient My Twin screen shows `Live via cloud` when a recent heart-rate reading exists.
- Patient Privacy & Ethics includes a `Share Live Heart Rate` consent toggle
  (`users/{uid}.settings.liveHeartRateConsent`, default ON).
- Therapist/caregiver heart-rate displays respect consent (vitals panel, roster,
  clinical status card, caregiver view).
- Builds must be re-verified on this machine after restoring these source changes
  (see commands below). Do not claim device verification unless it was run now.

## Build commands (verified working)

Phone (patient flavor):

```powershell
$env:JAVA_HOME="C:\Users\Acer\tools\jdk21"
cd "C:\Users\Acer\Documents\Default Project\mindtwinfar-main"
& "C:\Users\Acer\tools\flutter_3_41_2\bin\flutter.bat" build apk --debug `
  --flavor patient --dart-define=APP_MODE=patient
# output: build\app\outputs\flutter-apk\app-patient-debug.apk
```

Watch:

```powershell
$env:JAVA_HOME="C:\Users\Acer\tools\jdk21"
cd "C:\Users\Acer\Documents\Default Project\mindtwinfar-main\android"
.\gradlew.bat :wear:assembleDebug --no-daemon
# output: ..\build\wear\outputs\apk\debug\wear-debug.apk
# NOTE: build dir is redirected, so the APK is in the repo root build\ folder
```

## Watch ADB connection (Wi-Fi)

Watch: Settings -> About watch -> Software information -> tap "Software version" 5x,
then Settings -> Developer options -> enable ADB debugging + Wireless debugging.

```powershell
adb pair <watch-ip>:<pairing-port>     # then type the 6-digit code
adb mdns services                      # shows the connect port
adb connect <watch-ip>:<port>
adb install -r build\wear\outputs\apk\debug\wear-debug.apk
```

The watch drops Wi-Fi when the screen sleeps. Keep it on the charger during installs.

Grant permissions after install:

```powershell
adb shell pm grant com.mindtwin.patient android.permission.health.READ_HEART_RATE
adb shell pm grant com.mindtwin.patient android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND
adb shell pm grant com.mindtwin.patient android.permission.POST_NOTIFICATIONS
```

Launch and verify:

```powershell
adb shell am start -n com.mindtwin.patient/com.example.mindtwin.wear.MainActivity
adb logcat -s MindTwinWear
# expect: "Measure callback registered" then "Queued <bpm> BPM ... for phone"
```

## Live path actually in use: watch -> Firestore (no phone pairing)

The watch is bonded to a different phone (Nothing Phone (4a)), so the Wear OS
Data Layer to this Moto never existed. Instead the watch app uploads directly:

```
Watch app (signed in as the patient)
   -> Google securetoken (refresh token -> 1 h ID token)
   -> Firestore REST documents:commit (create vitals/<uid>_heart_rate_<ms>)
   -> patient app + therapist app read from Firestore
```

- `android/wear/.../LiveCloud.kt` holds the token exchange + write.
- `PhoneSync.sendHeartRate` still does its one-sample-per-minute dedupe and then
  calls `LiveCloud.push`, so both lanes stay available.
- Provisioning is one time and never types a password on the watch:

```powershell
adb shell am start -n com.mindtwin.patient/com.example.mindtwin.wear.MainActivity `
  --es live_uid <patientUid> --es live_refresh <refreshToken> --es live_therapist <therapistId>
```

- No Firestore rules change: the caller IS the patient, the document carries the
  patient's `therapistId`, and `createdAt` is set to request time.
- Watch UI shows `Cloud: synced <time>` when the upload lands.

## Consent (live heart rate)

- Patient: Privacy & Ethics -> "Share Live Heart Rate" writes
  `users/{uid}.settings.liveHeartRateConsent` (boolean). Default is on.
- Every therapist/caregiver surface that shows heart rate checks the same flag:
  - `PatientVitalsPanel(..., respectHeartRateConsent: true)` hides the BPM number/chart.
  - `patients_tab.dart` roster line becomes "Heart-rate sharing turned off by patient".
  - `clinical_status_card.dart` drops the heart-rate early-warning entry.
  - `caregiver_home_screen.dart` hides "Latest heart rate".
- `settings` is already writable by the patient owner in Firestore rules (`ownerWritableUserFields`), so no rules change is needed.
- The privacy card was corrected to remove unsupported claims (end-to-end encryption, local-first storage, HIPAA/GDPR compliance, security audits).

Trade-offs: the watch needs Wi-Fi for the direct cloud lane. When it reconnects to its own phone over Bluetooth, Wear OS may turn Wi-Fi off and the feed can pause until Wi-Fi is back.

## Known environment notes

- The project builds with Gradle 8.14 / AGP 8.11.1. Flutter 3.50+ refuses this
  combination, so builds must use Flutter 3.41.2 (see commands above).
- Android Studio's bundled JDK is 25, which Gradle 8.14 rejects -> use JDK 21.
- `android/local.properties` points `flutter.sdk` at the 3.41.2 checkout.
  A Flutter 3.50 build will rewrite it; re-fix if that happens.
- Windows Developer Mode is now enabled (`AllowDevelopmentWithoutDevLicense=1`),
  needed for plugin symlinks.

## Final verification and remaining limitations

- The patient banner reports cloud freshness for readings received in the last
  15 minutes; the therapist roster and shared patient vitals panel show the same feed.
- Consent is controlled by the patient in Privacy & Ethics. It was tested OFF and ON;
  OFF hides HR from therapist vitals, roster, and clinical status. Caregiver display
  also checks the same setting.
- The narrow-phone therapist dashboard no longer shows the observed Flutter overflow
  stripe at 720x1604, but some labels truncate and the navigation/content layout is
  still optimized for tablet widths. Further responsive redesign is optional polish.
- Watch uploads require Wi-Fi and the provisioned patient credential. If the watch
  turns Wi-Fi off while connected to its bonded phone, uploads pause until Wi-Fi
  returns.
- The direct Galaxy Watch4 lane is verified. Do not describe Health Connect as
  real-time (it can be delayed), and Apple Watch support is not implemented.
- Both debug APKs were rebuilt and installed on the Moto G37 during final verification.
