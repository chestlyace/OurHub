# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

OurHub is a couples-focused app: a Flutter client (`lib/`) talking to a Python FastAPI backend (`server/`). The server uses raw SQL via `asyncpg` — no ORM.

## Commands

### Flutter client
```bash
flutter pub get                    # install deps
flutter analyze                    # lint + static analysis
flutter test                       # run all tests
flutter test test/features/goals/domain/goal_test.dart   # run a single test file
flutter run --dart-define=API_BASE_URL=http://localhost:8080
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080  # Android emulator (loopback is not localhost)
```

### Python server
```bash
cd server
pip install -r requirements.txt    # install deps
python -m pytest tests/ -v                       # run all tests
python -m pytest tests/test_prayer.py -v          # run a single test file
python -m pytest tests/test_prayer.py::test_name -v  # run a single test
python -m uvicorn main:app --host 0.0.0.0 --port 8080  # starts on :8080, auto-migrates schema on startup
```

### Verification order
Server: `python -m pytest tests/ -v`. Client: `flutter analyze` then `flutter test`.

## Architecture

### Client (`lib/`)
- **State management**: Riverpod (`flutter_riverpod`), app wrapped in `ProviderScope`.
- **Routing**: `lib/routing/app_router.dart` — single `go_router` `GoRouter` provider with all routes declared in one place.
- **API**: `lib/core/network/api_client.dart` (Dio HTTP client) + `lib/core/network/auth_interceptor.dart` (auth/refresh interceptor) + `lib/core/network/api_client_provider.dart`.
- **Config**: `lib/core/config/app_config.dart` — `apiBaseUrl` is a compile-time `String.fromEnvironment('API_BASE_URL', ...)`, set via `--dart-define` (see commands above). For a physical device, use the machine's LAN IP with the server bound to `0.0.0.0`.
- **Feature structure**: `lib/features/<feature>/` split into `data/` (repository + Riverpod providers), `domain/` (models), `presentation/` (screens/widgets). Present in most features; not every feature has all three.
- **Features**: `auth`, `calendar`, `couples`, `goals`, `journal`, `quiz`, `settings`, `spiritual_life`, `streaks`, `users`. Note: `spiritual_life` is the current home for prayer + reading UI (prayer tab, reading tab, prayer points/schedules, reading plans with shared per-day chapter notes). The older `features/prayer/` and `features/reading/` directories are mostly vestigial — `features/prayer/presentation/reflections_plans_screen.dart` is still wired to the `/reflections` route, but new prayer/reading work goes in `spiritual_life`.
- **Core** (`lib/core/`): `network/` (API client, interceptors, exceptions), `config/` (app config), `error/` (`Failure` types), `models/` (shared value types like UUID), `providers/` (cross-feature Riverpod providers, e.g. auth/couple state), `services/` (Google Calendar sync, media caching, local notifications/reminders).
- **Shared** (`lib/shared/`): `theme/` for app theming, `widgets/` for cross-feature widgets, `models/` for cross-feature domain types.

### Server (`server/`)
- **Framework**: FastAPI + `asyncpg`, no ORM — SQL is written by hand in each router.
- **Pattern per feature**: `server/<feature>/router.py` holds both endpoints and their SQL; shared Pydantic schemas live in `server/models.py`. Feature routers: `auth`, `calendars`, `couples`, `goals`, `journal`, `prayer`, `reading`. All are wired into `app` in `server/main.py`, including a `/ws/journal` WebSocket for live journal updates (backed by a Postgres `LISTEN/NOTIFY` trigger — see `notify_journal_entry()` in `server/db/migrate.py`).
- **DB migrations**: One idempotent `CREATE TABLE IF NOT EXISTS` / `CREATE OR REPLACE` script in `server/db/migrate.py`, run automatically in the `lifespan` startup hook of every `uvicorn main:app` invocation — there is no separate migration-runner command or versioned migration chain.
- **Config**: `server/config.py` (`pydantic-settings`) loads `server/.env` — required keys include `database_url`, `jwt_secret`; optional Cloudinary keys for media upload.
- **Auth**: JWT (access + refresh tokens) via `python-jose`, bcrypt password hashing via `passlib`. Couples pair via an invite code and share a PIN (hashed) for local app lock.
- **Data model shape**: users belong to `couples` via `couple_members` (couple_id + user_id, with role/name/color). Nearly every feature table (journal entries, goals, prayer points, reading plans, calendar events) is scoped by `couple_id` and attributed to an `author_id`/`user_id` — most endpoints implicitly operate on "the current user's couple."

## Key Gotchas

- **Android emulator loopback**: use `10.0.2.2`, not `localhost`, to reach the host server from the emulator.
- **Server auto-migrates on startup**: every `uvicorn main:app` run executes the full schema DDL against `database_url`; there's no separate migrate step to remember.
- **Test DB**: server tests run against a separate `ourhub_test` database that is dropped/recreated per test session (`server/tests/conftest.py`); this requires local Postgres with a `postgres` admin role and an `ourhub` role able to own that database.
- **pytest-asyncio**: server tests use `asyncio_mode = "auto"` with session-scoped event loops (`server/pyproject.toml`).
- **Analyzer excludes**: `flutter analyze` (via `analysis_options.yaml`) excludes `build/`, `android/`, `ios/`, `web/`, `windows/`, `macos/`, `linux/`.
