# AGENTS.md

## Project Overview

OurHub is a couples-focused app: Flutter client (`lib/`) + Python FastAPI backend (`server/`). The server uses raw SQL with asyncpg, no ORM.

## Commands

### Flutter client
```bash
flutter pub get                    # install deps
flutter analyze                    # lint + static analysis
flutter test                       # run tests
flutter run --dart-define=API_BASE_URL=http://localhost:8080
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080  # Android emulator
```

### Python server
```bash
cd server
pip install -r requirements.txt    # install deps
python -m pytest tests/ -v         # run tests
python -m uvicorn main:app --host 0.0.0.0 --port 8080  # starts on :8080, auto-migrates
```

### Verification order
`python -m pytest tests/ -v` for server. `flutter analyze` → `flutter test` for client.

## Architecture

### Client (`lib/`)
- **State management**: Riverpod (`flutter_riverpod`). Wrap widgets in `ProviderScope`.
- **API**: `lib/services/api_client.dart` — Dio HTTP client with auth/refresh interceptors.
- **Config**: `API_BASE_URL` is a compile-time `--dart-define`, read via `.env` or `BASE_URL` env var.
- **Features**: `lib/features/{calendar,couples,goals,journal,prayer,quiz,reading,streaks,tasks,users}/` — each has a `domain/` subdirectory with its model.
- **Shared**: `lib/shared/theme/` for theming. `lib/core/` for cross-cutting (network, config, error types, UUID).

### Server (`server/`)
- **Framework**: FastAPI + asyncpg (raw SQL, no ORM).
- **Pattern per feature**: `server/<feature>/router.py` (endpoints) + `server/models.py` (Pydantic schemas).
- **DB migrations**: Idempotent `CREATE TABLE IF NOT EXISTS` in `server/db/migrate.py`. Runs on startup.
- **Config**: `.env` file loaded by `pydantic-settings`.
- **Auth**: JWT (access + refresh tokens), bcrypt password hashing.

## Key Gotchas

- **Android emulator loopback**: use `10.0.2.2`, not `localhost`, to reach the host server.
- **Server auto-migrates on startup**: every `uvicorn main:app` runs the full schema DDL.
- **Test DB**: Tests use a separate `ourhub_test` database, created/dropped automatically.
- **pytest-asyncio**: All tests use `asyncio_mode = "auto"` with session-scoped loops.
