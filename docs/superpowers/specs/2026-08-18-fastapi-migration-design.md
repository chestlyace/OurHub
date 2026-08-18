# FastAPI Migration Design

## Overview

Replace the Serverpod (Dart) backend with a Python FastAPI server. Migrate the Flutter client from Serverpod's generated SDK to standard HTTP calls via Dio. Fresh database, clean break from Serverpod.

## Server Architecture

### Project Structure

```
server/
  main.py                 # FastAPI app, CORS, lifespan (startup/shutdown)
  config.py               # pydantic-settings: DATABASE_URL, JWT_SECRET, etc.
  database.py             # asyncpg pool, get_db() dependency
  models.py               # Pydantic request/response schemas
  auth/
    __init__.py
    router.py             # /auth/register, /auth/login, /auth/refresh
    security.py           # bcrypt hashing, JWT create/verify, get_current_user dep
  couples/
    __init__.py
    router.py             # /couples, /couples/join, /couples/me
  db/
    migrate.py            # CREATE TABLE IF NOT EXISTS, run on startup
  requirements.txt
  tests/
    conftest.py
    test_auth.py
    test_couples.py
  docker-compose.yaml
  .env
```

### Dependencies

- `fastapi` — web framework
- `uvicorn[standard]` — ASGI server
- `asyncpg` — async PostgreSQL driver (raw SQL, no ORM)
- `pydantic` — request/response validation
- `pydantic-settings` — env-based config
- `python-jose[cryptography]` — JWT tokens
- `passlib[bcrypt]` — password hashing
- `python-multipart` — form data support

### Server Lifecycle

- **Startup**: Create asyncpg connection pool, run migrations
- **Shutdown**: Close connection pool
- **Port**: 8080 (same as current)
- **CORS**: Allow Flutter client origins

## Database Schema

Fresh database with 3 tables:

```sql
CREATE TABLE IF NOT EXISTS users (
    id            BIGSERIAL PRIMARY KEY,
    email         TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS couples (
    id           BIGSERIAL PRIMARY KEY,
    invite_code  TEXT NOT NULL UNIQUE,
    accent_color TEXT NOT NULL,
    pin_hash     TEXT NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS couple_members (
    id             BIGSERIAL PRIMARY KEY,
    couple_id      BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    user_id        BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name           TEXT NOT NULL,
    role           TEXT NOT NULL,
    favorite_color TEXT,
    UNIQUE(couple_id, user_id)
);
```

### Schema Changes from Serverpod

- `our_users` → `couple_members` (clearer name, direct `user_id` FK instead of `authUserId`)
- `couples.inviteCode` → `invite_code` (snake_case throughout)
- ~20 `serverpod_auth_*` tables → single `users` table
- `created_at` timestamps added
- `ON DELETE CASCADE` on couple_members

### Migrations

`db/migrate.py` runs `CREATE TABLE IF NOT EXISTS` on startup — idempotent pattern. No Alembic needed for 3 tables.

## Auth System

### Password Hashing

- `passlib` with bcrypt scheme
- `hash_password(password: str) -> str`
- `verify_password(plain: str, hashed: str) -> bool`

### JWT Tokens

- **Access token**: 30 min expiry, `{"sub": user_id, "exp": ...}`, HS256
- **Refresh token**: 7 days expiry, same payload, stateless validation
- Both signed with `JWT_SECRET` from env

### Endpoints

| Method | Path | Body | Response |
|--------|------|------|----------|
| POST | `/auth/register` | `{email, password}` | `{user_id, access_token, refresh_token}` |
| POST | `/auth/login` | `{email, password}` | `{user_id, access_token, refresh_token}` |
| POST | `/auth/refresh` | `{refresh_token}` | `{access_token, refresh_token}` |

### Registration Flow

1. Check email not taken → 409 if exists
2. Hash password with bcrypt
3. Insert into `users` table
4. Return tokens immediately (no email verification)

### Login Flow

1. Look up user by email → 401 if not found
2. Verify password hash → 401 if wrong
3. Return tokens

### Refresh Flow

1. Decode refresh token, validate signature + expiry
2. Issue new access + refresh token pair (rotation)

### Authentication Dependency

`get_current_user` FastAPI dependency:
- Reads `Authorization: Bearer <token>` header
- Decodes access token, extracts `user_id`
- Raises 401 if missing/invalid/expired
- Injected into protected routes as `user_id: int = Depends(get_current_user)`

## API Endpoints

### Auth (public)

| Method | Path | Body | Response |
|--------|------|------|----------|
| POST | `/auth/register` | `{email, password}` | `{user_id, access_token, refresh_token}` |
| POST | `/auth/login` | `{email, password}` | `{user_id, access_token, refresh_token}` |
| POST | `/auth/refresh` | `{refresh_token}` | `{access_token, refresh_token}` |

### Couples (protected)

| Method | Path | Body | Response |
|--------|------|------|----------|
| POST | `/couples` | `{name, accent_color, pin_hash}` | `CoupleResponse` |
| POST | `/couples/join` | `{invite_code, name}` | `CoupleResponse` |
| GET | `/couples/me` | — | `CoupleWithUserResponse` |

### Pydantic Schemas

```python
# Auth
class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8)

class LoginRequest(BaseModel):
    email: EmailStr
    password: str

class RefreshRequest(BaseModel):
    refresh_token: str

class TokenResponse(BaseModel):
    user_id: int
    access_token: str
    refresh_token: str

# Couples
class CreateCoupleRequest(BaseModel):
    name: str
    accent_color: str
    pin_hash: str

class JoinCoupleRequest(BaseModel):
    invite_code: str
    name: str

class CoupleResponse(BaseModel):
    id: int
    invite_code: str
    accent_color: str
    created_at: datetime

class UserResponse(BaseModel):
    id: int
    name: str
    role: str
    favorite_color: str | None

class CoupleWithUserResponse(BaseModel):
    couple: CoupleResponse
    user: UserResponse
```

### Error Responses

Standard HTTP status codes with JSON body:
```python
{"detail": "error message"}
```

- `400` — bad input (validation fails)
- `401` — not authenticated / invalid credentials
- `404` — resource not found
- `409` — conflict (email taken, already joined a couple)

### Business Logic

**POST /couples** (create):
1. Generate 6-char invite code (alphanumeric, no ambiguous chars: `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`)
2. Insert couple row
3. Insert couple_member with `role='owner'`
4. Return couple

**POST /couples/join**:
1. Look up couple by invite_code → 404 if not found
2. Check user isn't already in any couple → 409 if yes
3. Insert couple_member with `role='partner'`
4. Return couple

**GET /couples/me**:
1. Find couple_member by user_id → 404 if not in a couple
2. Fetch couple by couple_id
3. Return both

## Flutter Client Migration

### Remove Dependencies

- `serverpod_flutter`
- `serverpod_auth_idp_flutter`
- `serverpod_auth_core_flutter`
- `ourhub_client` (delete entire package)

### Add Dependencies

- `dio` — HTTP client with interceptors
- `shared_preferences` — token storage

### New Client Structure

```
lib/
  core/
    network/
      api_client.dart      # Dio instance, base URL, interceptors
      auth_interceptor.dart # Attach Bearer token, handle 401 → refresh
    config/
      app_config.dart      # API_BASE_URL (unchanged)
    providers/
      auth_provider.dart   # Riverpod: auth state, tokens in SharedPreferences
      couple_provider.dart # Riverpod: couple data from API
  features/
    auth/
      data/
        auth_repository.dart    # login(), register(), refresh()
        couple_repository.dart  # create(), join(), getMine()
      domain/
        models.dart             # Couple, OurUser, CoupleWithUser (plain Dart classes)
      presentation/
        auth_gate.dart          # Redirect based on auth state
        login_screen.dart       # Form → auth_repository.login()
        create_couple_screen.dart
        join_couple_screen.dart
```

### API Client

```dart
final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
  ..interceptors.addAll([
    AuthInterceptor(),    // adds Authorization header
    RefreshInterceptor(), // on 401, refresh token and retry
  ]);
```

### Token Storage

SharedPreferences:
- `access_token`, `refresh_token`, `user_id`
- Cleared on logout

### Repositories

**`auth_repository.dart`**:
```dart
Future<TokenResponse> register(String email, String password)
Future<TokenResponse> login(String email, String password)
Future<TokenResponse> refresh(String refreshToken)
Future<void> logout()
```

**`couple_repository.dart`**:
```dart
Future<Couple> create({required String name, required String accentColor, required String pinHash})
Future<Couple> join({required String inviteCode, required String name})
Future<CoupleWithUser> getMine()
```

### Providers

**`auth_provider.dart`** — replaces Serverpod's `AuthNotifier`:
```dart
final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>
// AuthState: { isAuthenticated, userId, accessToken }
// Listens to SharedPreferences changes
```

**`couple_provider.dart`** — same Riverpod pattern, calls repository:
```dart
final coupleWithUserProvider = FutureProvider<CoupleWithUser?>((ref) async {
  return await ref.read(coupleRepositoryProvider).getMine();
});
```

### Models

Plain Dart classes with `fromJson`/`toJson`:

```dart
class Couple {
  final int id;
  final String inviteCode;
  final String accentColor;
  final DateTime createdAt;
  // fromJson, toJson
}

class OurUser {
  final int id;
  final String name;
  final String role;
  final String? favoriteColor;
  // fromJson, toJson
}

class CoupleWithUser {
  final Couple couple;
  final OurUser user;
  // fromJson, toJson
}
```

### UI Changes

**`auth_gate.dart`** — replaces Serverpod's sign-in widget with custom login screen.

## Docker, Testing & Config

### Docker Compose

```yaml
services:
  postgres:
    image: postgres:16
    ports:
      - "5432:5432"
    environment:
      POSTGRES_USER: ourhub
      POSTGRES_DB: ourhub
      POSTGRES_PASSWORD: ourhub_dev
    volumes:
      - ourhub_data:/var/lib/postgresql/data

volumes:
  ourhub_data:
```

### Config

`.env` file:
```env
DATABASE_URL=postgresql://ourhub:ourhub_dev@localhost:5432/ourhub
JWT_SECRET=change-me-in-production
ACCESS_TOKEN_EXPIRE_MINUTES=30
REFRESH_TOKEN_EXPIRE_DAYS=7
```

Loaded via `pydantic-settings`:
```python
class Settings(BaseSettings):
    database_url: str
    jwt_secret: str
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7
    model_config = SettingsConfigDict(env_file=".env")
```

### Running the Server

```bash
cd server
pip install -r requirements.txt
docker compose up -d
uvicorn main:app --reload --port 8080
```

### Testing

**Framework**: `pytest` + `httpx` (async test client for FastAPI)

```
server/
  tests/
    conftest.py          # Fixtures: test DB, async client, auth helpers
    test_auth.py         # register, login, refresh, duplicate email
    test_couples.py      # create, join, getMine, already-joined, bad invite
```

**Test DB strategy**: Separate test database (`ourhub_test`), created/dropped per test session. Each test runs in a transaction that rolls back.

**Run tests:**
```bash
pytest tests/ -v
```

## Files to Delete

- `ourhub_server/` — entire Dart server directory
- `ourhub_client/` — entire generated client SDK directory
- `server_old/` — already old, clean up
- Serverpod dependencies from Flutter `pubspec.yaml`:
  - `serverpod_flutter`
  - `serverpod_auth_idp_flutter`
  - `serverpod_auth_core_flutter`
  - `ourhub_client` (path dependency)

## AGENTS.md Updates

Update the server section:
- Commands: `pip install`, `uvicorn`, `pytest`
- Architecture: FastAPI + asyncpg + Pydantic
- Verification: `pytest`
