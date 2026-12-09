# Upstage (`cce106_upstage`)

A local-first Flutter rehearsal and live pacing HUD app for speakers. Upstage listens on-device via `sherpa_onnx`, calculates real-time Words Per Minute (WPM) and pause telemetry, and helps speakers practice against customizable target pacing profiles.

---

## Features

- **Live Rehearsal HUD:** Real-time WPM pacing spectrum, pause detection, and on-device speech-to-text transcript using `sherpa_onnx` and 16 kHz PCM audio streaming (`record`).
- **Speech Profiles:** Create, edit, duplicate, switch, and delete target pacing profiles (min/max WPM, rush threshold, and target duration), seeded with a default **Capstone Defense** profile.
- **Session History & Telemetry:** Persists rehearsal summaries (duration, total words, average WPM, pause count, pace consistency score, reflection notes) and per-second telemetry points.
- **Local-First Storage + Supabase Cloud Sync:**
  - Instant, offline-safe persistence via `sqflite` (`DbHelper`) and `SharedPreferences`.
  - Zero-friction Supabase anonymous authentication, optional Email & Password account linking (with `io.supabase.upstage://login-callback` deep-link support), and background two-way sync (`SyncService`) protected by Postgres Row Level Security (RLS).
- **Appearance & Stage Mode:** Light, Dark, and System themes plus a dedicated Dark Stage HUD mode.

---

## Project Structure

```text
lib/
├── core/
│   ├── constants/        # Asset paths
│   ├── database/         # SQLite schema (tables.dart) and DbHelper
│   ├── models/           # Shared domain models
│   ├── providers/        # App preferences & Supabase auth providers
│   ├── services/         # Local-first SyncService
│   ├── theme/            # Light/Dark themes and HUD color tokens
│   └── widgets/          # Pacing spectrum bar & pulsing hero FAB
├── features/
│   ├── home/             # Main shell & home screen
│   ├── hud/              # Sherpa ONNX loader, worker isolate, telemetry & HUD
│   ├── me/               # Speaker stats & session history
│   ├── profiles/         # Speech profiles CRUD & providers
│   ├── sessions/         # RehearsalSession & TelemetryPoint models/providers
│   └── settings/         # Appearance, speaker name, & Account/Backup UI
└── screens/
    ├── splash_screen.dart
    └── onboarding/       # 3-step onboarding flow
supabase/
└── migrations/
    └── 0001_initial_schema.sql
```

---

## Getting Started

### 1. Install Dependencies
```bash
flutter pub get
```

### 2. Place the ONNX Encoder Model
`assets/models/encoder.onnx` (~249 MB) is git-ignored to stay within GitHub's 100 MB file limit. Ensure `encoder.onnx` is present in `assets/models/` alongside `decoder.onnx`, `joiner.onnx`, and `tokens.txt` before running or building.

### 3. Configure Supabase (Optional — Required for Cloud Sync)
1. Create a `.env` file in the project root (already git-ignored):
   ```env
   SUPABASE_URL=https://your-project-ref.supabase.co
   SUPABASE_ANON_KEY=your-publishable-or-anon-key
   SUPABASE_REDIRECT_URL=io.supabase.upstage://login-callback
   ```
2. Run `supabase/migrations/0001_initial_schema.sql` in **Supabase Dashboard → SQL Editor**.
3. In **Supabase Dashboard → Authentication**:
   - Enable **Anonymous Sign-Ins** under **Providers**.
   - Add `io.supabase.upstage://login-callback` under **URL Configuration → Redirect URLs**.

### 4. Run the App
With Supabase cloud sync enabled:
```bash
flutter run --dart-define-from-file=.env
```
Or run without `.env` for local-only offline mode:
```bash
flutter run
```

---

## Analysis & Tests

```bash
flutter analyze
flutter test
```

---

## Credits

- **Predefined User Avatars:** [alohe/avatars](https://github.com/alohe/avatars) (`assets/user_avatars/`)
