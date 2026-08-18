# FastAPI Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the Serverpod (Dart) backend with Python FastAPI and migrate the Flutter client from Serverpod SDK to standard HTTP calls.

**Architecture:** Minimal FastAPI server with asyncpg for raw SQL, Pydantic for schemas, python-jose for JWT, passlib for bcrypt. Flutter client uses Dio with auth/refresh interceptors and Riverpod providers.

**Tech Stack:** Python 3.12+, FastAPI, asyncpg, Pydantic, python-jose, passlib, uvicorn, pytest, httpx, Flutter, Dio, Riverpod, shared_preferences

**Spec:** `docs/superpowers/specs/2026-08-18-fastapi-migration-design.md`

## Global Constraints

- Server runs on port 8080
- Database: PostgreSQL 16, fresh database (no data migration)
- JWT: HS256, access token 30 min, refresh token 7 days
- Password hashing: bcrypt via passlib
- Snake_case for all Python code and DB columns
- camelCase for Flutter/Dart code
- Flutter client uses `API_BASE_URL` dart-define (unchanged from current)
- No ORM — raw asyncpg queries
- No email verification on registration (add later)

---

### Task 1: Server Project Setup

**Files:**
- Create: `server/requirements.txt`
- Create: `server/.env`
- Create: `server/.gitignore`
- Create: `server/docker-compose.yaml`
- Create: `server/config.py`

**Interfaces:**
- Produces: `Settings` class with `database_url`, `jwt_secret`, `access_token_expire_minutes`, `refresh_token_expire_days`

- [ ] **Step 1: Create requirements.txt**

```
fastapi==0.115.0
uvicorn[standard]==0.30.6
asyncpg==0.30.0
pydantic[email]==2.9.2
pydantic-settings==2.5.2
python-jose[cryptography]==3.3.0
passlib[bcrypt]==1.7.4
python-multipart==0.0.12
```

- [ ] **Step 2: Create .env**

```
DATABASE_URL=postgresql://ourhub:ourhub_dev@localhost:5432/ourhub
JWT_SECRET=dev-secret-change-me-in-production
ACCESS_TOKEN_EXPIRE_MINUTES=30
REFRESH_TOKEN_EXPIRE_DAYS=7
```

- [ ] **Step 3: Create .gitignore**

```
__pycache__/
*.pyc
.env
.venv/
*.egg-info/
.pytest_cache/
```

- [ ] **Step 4: Create docker-compose.yaml**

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

- [ ] **Step 5: Create config.py**

```python
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str
    jwt_secret: str
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7
    model_config = SettingsConfigDict(env_file=".env")


settings = Settings()
```

- [ ] **Step 6: Verify config loads**

Run: `cd server && pip install -r requirements.txt && python -c "from config import settings; print(settings.database_url)"`
Expected: `postgresql://ourhub:ourhub_dev@localhost:5432/ourhub`

- [ ] **Step 7: Commit**

```bash
git add server/requirements.txt server/.env server/.gitignore server/docker-compose.yaml server/config.py
git commit -m "feat(server): add project scaffolding and config"
```

---

### Task 2: Database Layer

**Files:**
- Create: `server/database.py`
- Create: `server/db/__init__.py`
- Create: `server/db/migrate.py`

**Interfaces:**
- Consumes: `settings.database_url` from `config.py`
- Produces: `pool` (asyncpg.Pool), `get_db()` async generator, `run_migrations(pool)`

- [ ] **Step 1: Create db/__init__.py**

Empty file.

- [ ] **Step 2: Create database.py**

```python
from collections.abc import AsyncGenerator

import asyncpg

from config import settings

pool: asyncpg.Pool | None = None


async def init_pool() -> asyncpg.Pool:
    global pool
    pool = await asyncpg.create_pool(settings.database_url)
    return pool


async def close_pool() -> None:
    global pool
    if pool:
        await pool.close()
        pool = None


async def get_db() -> AsyncGenerator[asyncpg.Connection, None]:
    async with pool.acquire() as conn:
        yield conn
```

- [ ] **Step 3: Create db/migrate.py**

```python
import asyncpg

MIGRATION_SQL = """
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
"""


async def run_migrations(db_pool: asyncpg.Pool) -> None:
    async with db_pool.acquire() as conn:
        await conn.execute(MIGRATION_SQL)
```

- [ ] **Step 4: Start Postgres and verify migrations**

Run: `cd server && docker compose up -d && sleep 3 && python -c "import asyncio; from database import init_pool; from db.migrate import run_migrations; asyncio.run((lambda: __import__('asyncio').get_event_loop().run_until_complete(None))())" 2>&1 || true`

Actually, simpler verification:

```bash
cd server && docker compose up -d && sleep 3 && python -c "
import asyncio
from database import init_pool, close_pool
from db.migrate import run_migrations

async def main():
    p = await init_pool()
    await run_migrations(p)
    async with p.acquire() as conn:
        tables = await conn.fetch(\"SELECT tablename FROM pg_tables WHERE schemaname='public'\")
        print([t['tablename'] for t in tables])
    await close_pool()

asyncio.run(main())
"
```

Expected: `['users', 'couples', 'couple_members']`

- [ ] **Step 5: Commit**

```bash
git add server/database.py server/db/
git commit -m "feat(server): add database layer and migrations"
```

---

### Task 3: Pydantic Models

**Files:**
- Create: `server/models.py`

**Interfaces:**
- Produces: `RegisterRequest`, `LoginRequest`, `RefreshRequest`, `TokenResponse`, `CreateCoupleRequest`, `JoinCoupleRequest`, `CoupleResponse`, `UserResponse`, `CoupleWithUserResponse`

- [ ] **Step 1: Create models.py**

```python
from datetime import datetime

from pydantic import BaseModel, EmailStr, Field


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


class RefreshTokenResponse(BaseModel):
    access_token: str
    refresh_token: str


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

- [ ] **Step 2: Verify models import**

Run: `cd server && python -c "from models import RegisterRequest, TokenResponse, CoupleWithUserResponse; print('OK')"`
Expected: `OK`

- [ ] **Step 3: Commit**

```bash
git add server/models.py
git commit -m "feat(server): add Pydantic request/response schemas"
```

---

### Task 4: Auth Security Primitives

**Files:**
- Create: `server/auth/__init__.py`
- Create: `server/auth/security.py`
- Create: `server/tests/__init__.py`
- Create: `server/tests/test_security.py`

**Interfaces:**
- Consumes: `settings.jwt_secret`, `settings.access_token_expire_minutes`, `settings.refresh_token_expire_days`
- Produces: `hash_password(password) -> str`, `verify_password(plain, hashed) -> bool`, `create_access_token(user_id) -> str`, `create_refresh_token(user_id) -> str`, `decode_token(token) -> dict`, `get_current_user(authorization) -> int`

- [ ] **Step 1: Create auth/__init__.py and tests/__init__.py**

Both empty files.

- [ ] **Step 2: Write failing tests for password hashing**

```python
# server/tests/test_security.py
from auth.security import hash_password, verify_password


def test_hash_password_returns_different_string():
    hashed = hash_password("mysecretpassword")
    assert hashed != "mysecretpassword"


def test_verify_password_correct():
    hashed = hash_password("mysecretpassword")
    assert verify_password("mysecretpassword", hashed) is True


def test_verify_password_wrong():
    hashed = hash_password("mysecretpassword")
    assert verify_password("wrongpassword", hashed) is False
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd server && pip install pytest && python -m pytest tests/test_security.py -v`
Expected: FAIL — `ModuleNotFoundError: No module named 'auth.security'`

- [ ] **Step 4: Write failing tests for JWT**

Append to `server/tests/test_security.py`:

```python
from auth.security import create_access_token, create_refresh_token, decode_token


def test_create_and_decode_access_token():
    token = create_access_token(42)
    payload = decode_token(token)
    assert payload["sub"] == "42"


def test_create_and_decode_refresh_token():
    token = create_refresh_token(42)
    payload = decode_token(token)
    assert payload["sub"] == "42"


def test_decode_invalid_token():
    import pytest
    from jose import JWTError
    with pytest.raises(JWTError):
        decode_token("invalid.token.here")
```

- [ ] **Step 5: Run tests to verify they fail**

Run: `cd server && python -m pytest tests/test_security.py -v`
Expected: FAIL — `ModuleNotFoundError`

- [ ] **Step 6: Implement auth/security.py**

```python
from datetime import datetime, timedelta, timezone

from jose import jwt
from passlib.context import CryptContext

from config import settings

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

ALGORITHM = "HS256"


def hash_password(password: str) -> str:
    return pwd_context.hash(password)


def verify_password(plain: str, hashed: str) -> bool:
    return pwd_context.verify(plain, hashed)


def create_access_token(user_id: int) -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=settings.access_token_expire_minutes)
    return jwt.encode({"sub": str(user_id), "exp": expire}, settings.jwt_secret, algorithm=ALGORITHM)


def create_refresh_token(user_id: int) -> str:
    expire = datetime.now(timezone.utc) + timedelta(days=settings.refresh_token_expire_days)
    return jwt.encode({"sub": str(user_id), "exp": expire}, settings.jwt_secret, algorithm=ALGORITHM)


def decode_token(token: str) -> dict:
    return jwt.decode(token, settings.jwt_secret, algorithms=[ALGORITHM])


async def get_current_user(authorization: str) -> int:
    from fastapi import HTTPException
    if not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Invalid authorization header")
    token = authorization[7:]
    try:
        payload = decode_token(token)
        return int(payload["sub"])
    except Exception:
        raise HTTPException(status_code=401, detail="Invalid or expired token")
```

- [ ] **Step 7: Run tests to verify they pass**

Run: `cd server && python -m pytest tests/test_security.py -v`
Expected: All 6 tests PASS

- [ ] **Step 8: Commit**

```bash
git add server/auth/ server/tests/
git commit -m "feat(server): add auth security primitives with tests"
```

---

### Task 5: Auth Endpoints

**Files:**
- Create: `server/auth/router.py`
- Create: `server/tests/conftest.py`
- Create: `server/tests/test_auth.py`

**Interfaces:**
- Consumes: `hash_password`, `verify_password`, `create_access_token`, `create_refresh_token`, `decode_token` from `auth.security`
- Consumes: `RegisterRequest`, `LoginRequest`, `RefreshRequest`, `TokenResponse`, `RefreshTokenResponse` from `models`
- Consumes: `get_db` from `database`
- Produces: `auth_router` (APIRouter with `/register`, `/login`, `/refresh`)

- [ ] **Step 1: Create tests/conftest.py**

```python
import asyncio
from collections.abc import AsyncGenerator

import asyncpg
import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient

from config import settings
from database import init_pool, close_pool, pool
from db.migrate import run_migrations


@pytest.fixture(scope="session")
def event_loop():
    loop = asyncio.new_event_loop()
    yield loop
    loop.close()


@pytest_asyncio.fixture(scope="session", autouse=True)
async def setup_db():
    test_url = settings.database_url.replace("/ourhub", "/ourhub_test")
    admin_conn = await asyncpg.connect(settings.database_url.replace("/ourhub", "/postgres"))
    try:
        await admin_conn.execute("DROP DATABASE IF EXISTS ourhub_test")
        await admin_conn.execute("CREATE DATABASE ourhub_test")
    finally:
        await admin_conn.close()

    import database
    database.pool = await asyncpg.create_pool(test_url)
    await run_migrations(database.pool)
    yield
    await database.pool.close()
    admin_conn = await asyncpg.connect(settings.database_url.replace("/ourhub", "/postgres"))
    await admin_conn.execute("DROP DATABASE IF EXISTS ourhub_test")
    await admin_conn.close()


@pytest_asyncio.fixture
async def client() -> AsyncGenerator[AsyncClient, None]:
    from main import app
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac


@pytest_asyncio.fixture
async def db():
    import database
    async with database.pool.acquire() as conn:
        yield conn


@pytest_asyncio.fixture(autouse=True)
async def clean_tables(db: asyncpg.Connection):
    yield
    await db.execute("DELETE FROM couple_members")
    await db.execute("DELETE FROM couples")
    await db.execute("DELETE FROM users")
```

- [ ] **Step 2: Install test dependencies**

Run: `cd server && pip install pytest pytest-asyncio httpx`

Add to `requirements.txt`:
```
pytest==8.3.3
pytest-asyncio==0.24.0
httpx==0.27.2
```

- [ ] **Step 3: Write failing auth tests**

```python
# server/tests/test_auth.py
import pytest


@pytest.mark.asyncio
async def test_register_success(client):
    resp = await client.post("/auth/register", json={"email": "a@b.com", "password": "password123"})
    assert resp.status_code == 201
    data = resp.json()
    assert "access_token" in data
    assert "refresh_token" in data
    assert data["user_id"] > 0


@pytest.mark.asyncio
async def test_register_duplicate_email(client):
    await client.post("/auth/register", json={"email": "dup@b.com", "password": "password123"})
    resp = await client.post("/auth/register", json={"email": "dup@b.com", "password": "password456"})
    assert resp.status_code == 409


@pytest.mark.asyncio
async def test_login_success(client):
    await client.post("/auth/register", json={"email": "login@b.com", "password": "password123"})
    resp = await client.post("/auth/login", json={"email": "login@b.com", "password": "password123"})
    assert resp.status_code == 200
    assert "access_token" in resp.json()


@pytest.mark.asyncio
async def test_login_wrong_password(client):
    await client.post("/auth/register", json={"email": "wrong@b.com", "password": "password123"})
    resp = await client.post("/auth/login", json={"email": "wrong@b.com", "password": "wrongpassword"})
    assert resp.status_code == 401


@pytest.mark.asyncio
async def test_login_nonexistent_user(client):
    resp = await client.post("/auth/login", json={"email": "nope@b.com", "password": "password123"})
    assert resp.status_code == 401


@pytest.mark.asyncio
async def test_refresh_token(client):
    reg = await client.post("/auth/register", json={"email": "ref@b.com", "password": "password123"})
    refresh_token = reg.json()["refresh_token"]
    resp = await client.post("/auth/refresh", json={"refresh_token": refresh_token})
    assert resp.status_code == 200
    assert "access_token" in resp.json()
```

- [ ] **Step 4: Run tests to verify they fail**

Run: `cd server && python -m pytest tests/test_auth.py -v`
Expected: FAIL — no `main` module, no `/auth` routes

- [ ] **Step 5: Create a minimal main.py stub**

```python
# server/main.py (temporary stub for testing)
from fastapi import FastAPI

app = FastAPI()
```

- [ ] **Step 6: Implement auth/router.py**

```python
from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import hash_password, verify_password, create_access_token, create_refresh_token, decode_token
from database import get_db
from models import RegisterRequest, LoginRequest, RefreshRequest, TokenResponse, RefreshTokenResponse

auth_router = APIRouter(prefix="/auth", tags=["auth"])


@auth_router.post("/register", response_model=TokenResponse, status_code=201)
async def register(body: RegisterRequest, db: asyncpg.Connection = Depends(get_db)):
    existing = await db.fetchrow("SELECT id FROM users WHERE email = $1", body.email)
    if existing:
        raise HTTPException(status_code=409, detail="Email already registered")

    password_hash = hash_password(body.password)
    row = await db.fetchrow(
        "INSERT INTO users (email, password_hash) VALUES ($1, $2) RETURNING id",
        body.email,
        password_hash,
    )
    user_id = row["id"]
    return TokenResponse(
        user_id=user_id,
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/login", response_model=TokenResponse)
async def login(body: LoginRequest, db: asyncpg.Connection = Depends(get_db)):
    row = await db.fetchrow("SELECT id, password_hash FROM users WHERE email = $1", body.email)
    if not row or not verify_password(body.password, row["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid credentials")

    user_id = row["id"]
    return TokenResponse(
        user_id=user_id,
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/refresh", response_model=RefreshTokenResponse)
async def refresh(body: RefreshRequest, db: asyncpg.Connection = Depends(get_db)):
    try:
        payload = decode_token(body.refresh_token)
        user_id = int(payload["sub"])
    except Exception:
        raise HTTPException(status_code=401, detail="Invalid or expired refresh token")

    exists = await db.fetchrow("SELECT id FROM users WHERE id = $1", user_id)
    if not exists:
        raise HTTPException(status_code=401, detail="User not found")

    return RefreshTokenResponse(
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )
```

- [ ] **Step 7: Wire auth router into main.py**

```python
# server/main.py
from fastapi import FastAPI

from auth.router import auth_router

app = FastAPI()
app.include_router(auth_router)
```

- [ ] **Step 8: Run tests**

Run: `cd server && python -m pytest tests/test_auth.py -v`
Expected: All 6 tests PASS

- [ ] **Step 9: Commit**

```bash
git add server/auth/router.py server/tests/ server/main.py server/requirements.txt
git commit -m "feat(server): add auth endpoints with tests"
```

---

### Task 6: Couples Endpoints

**Files:**
- Create: `server/couples/__init__.py`
- Create: `server/couples/router.py`
- Create: `server/tests/test_couples.py`

**Interfaces:**
- Consumes: `get_current_user` from `auth.security`
- Consumes: `get_db` from `database`
- Consumes: `CreateCoupleRequest`, `JoinCoupleRequest`, `CoupleResponse`, `CoupleWithUserResponse`, `UserResponse` from `models`
- Produces: `couples_router` (APIRouter with `/couples`, `/couples/join`, `/couples/me`)

- [ ] **Step 1: Create couples/__init__.py**

Empty file.

- [ ] **Step 2: Write failing couples tests**

```python
# server/tests/test_couples.py
import pytest


async def _register_and_get_token(client, email="test@c.com"):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
    return resp.json()["access_token"]


@pytest.mark.asyncio
async def test_create_couple(client):
    token = await _register_and_get_token(client)
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["accent_color"] == "#adc6ff"
    assert len(data["invite_code"]) == 6


@pytest.mark.asyncio
async def test_join_couple(client):
    token1 = await _register_and_get_token(client, "owner@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "partner@c.com")
    resp = await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp.status_code == 200


@pytest.mark.asyncio
async def test_join_bad_invite_code(client):
    token = await _register_and_get_token(client)
    resp = await client.post(
        "/couples/join",
        json={"invite_code": "ZZZZZZ", "name": "Bob"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


@pytest.mark.asyncio
async def test_join_already_in_couple(client):
    token1 = await _register_and_get_token(client, "o1@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "p1@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    token3 = await _register_and_get_token(client, "o2@c.com")
    resp2 = await client.post(
        "/couples",
        json={"name": "Carol", "accent_color": "#ff8a80", "pin_hash": "def"},
        headers={"Authorization": f"Bearer {token3}"},
    )
    invite_code2 = resp2.json()["invite_code"]

    resp3 = await client.post(
        "/couples/join",
        json={"invite_code": invite_code2, "name": "Bob Again"},
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp3.status_code == 409


@pytest.mark.asyncio
async def test_get_mine(client):
    token = await _register_and_get_token(client, "mine@c.com")
    await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc"},
        headers={"Authorization": f"Bearer {token}"},
    )
    resp = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["couple"]["accent_color"] == "#adc6ff"
    assert data["user"]["name"] == "Alice"
    assert data["user"]["role"] == "owner"


@pytest.mark.asyncio
async def test_get_mine_not_in_couple(client):
    token = await _register_and_get_token(client, "lonely@c.com")
    resp = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


@pytest.mark.asyncio
async def test_couples_require_auth(client):
    resp = await client.post(
        "/couples",
        json={"name": "NoAuth", "accent_color": "#adc6ff", "pin_hash": "abc"},
    )
    assert resp.status_code == 401
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `cd server && python -m pytest tests/test_couples.py -v`
Expected: FAIL — no `/couples` routes

- [ ] **Step 4: Implement couples/router.py**

```python
import secrets

from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    CreateCoupleRequest,
    JoinCoupleRequest,
    CoupleResponse,
    CoupleWithUserResponse,
    UserResponse,
)

couples_router = APIRouter(prefix="/couples", tags=["couples"])

INVITE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def _generate_invite_code() -> str:
    return "".join(secrets.choice(INVITE_CHARS) for _ in range(6))


def _row_to_couple_response(row) -> CoupleResponse:
    return CoupleResponse(
        id=row["id"],
        invite_code=row["invite_code"],
        accent_color=row["accent_color"],
        created_at=row["created_at"],
    )


@couples_router.post("", response_model=CoupleResponse, status_code=201)
async def create_couple(
    body: CreateCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    invite_code = _generate_invite_code()

    couple_row = await db.fetchrow(
        "INSERT INTO couples (invite_code, accent_color, pin_hash) VALUES ($1, $2, $3) RETURNING id, invite_code, accent_color, created_at",
        invite_code,
        body.accent_color,
        body.pin_hash,
    )

    await db.execute(
        "INSERT INTO couple_members (couple_id, user_id, name, role) VALUES ($1, $2, $3, $4)",
        couple_row["id"],
        user_id,
        body.name,
        "owner",
    )

    return _row_to_couple_response(couple_row)


@couples_router.post("/join", response_model=CoupleResponse)
async def join_couple(
    body: JoinCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_row = await db.fetchrow(
        "SELECT id, invite_code, accent_color, created_at FROM couples WHERE invite_code = $1",
        body.invite_code.upper(),
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Invalid invite code")

    existing = await db.fetchrow(
        "SELECT id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if existing:
        raise HTTPException(status_code=409, detail="Already joined a couple")

    await db.execute(
        "INSERT INTO couple_members (couple_id, user_id, name, role) VALUES ($1, $2, $3, $4)",
        couple_row["id"],
        user_id,
        body.name,
        "partner",
    )

    return _row_to_couple_response(couple_row)


@couples_router.get("/me", response_model=CoupleWithUserResponse)
async def get_my_couple(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    member_row = await db.fetchrow(
        "SELECT id, couple_id, name, role, favorite_color FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not member_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")

    couple_row = await db.fetchrow(
        "SELECT id, invite_code, accent_color, created_at FROM couples WHERE id = $1",
        member_row["couple_id"],
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Couple not found")

    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=UserResponse(
            id=member_row["id"],
            name=member_row["name"],
            role=member_row["role"],
            favorite_color=member_row["favorite_color"],
        ),
    )
```

- [ ] **Step 5: Wire couples router into main.py**

```python
# server/main.py
from fastapi import FastAPI

from auth.router import auth_router
from couples.router import couples_router

app = FastAPI()
app.include_router(auth_router)
app.include_router(couples_router)
```

- [ ] **Step 6: Run tests**

Run: `cd server && python -m pytest tests/test_couples.py -v`
Expected: All 7 tests PASS

- [ ] **Step 7: Commit**

```bash
git add server/couples/ server/tests/test_couples.py server/main.py
git commit -m "feat(server): add couples endpoints with tests"
```

---

### Task 7: Wire Up main.py with Lifespan and CORS

**Files:**
- Modify: `server/main.py`

**Interfaces:**
- Consumes: `init_pool`, `close_pool` from `database`
- Consumes: `run_migrations` from `db.migrate`
- Consumes: `auth_router`, `couples_router`

- [ ] **Step 1: Replace main.py with full implementation**

```python
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from auth.router import auth_router
from couples.router import couples_router
from database import init_pool, close_pool
from db.migrate import run_migrations


@asynccontextmanager
async def lifespan(app: FastAPI):
    pool = await init_pool()
    await run_migrations(pool)
    yield
    await close_pool()


app = FastAPI(lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router)
app.include_router(couples_router)
```

- [ ] **Step 2: Verify server starts**

Run: `cd server && timeout 5 uvicorn main:app --port 8080 2>&1 || true`
Expected: `Uvicorn running on http://0.0.0.0:8080`

- [ ] **Step 3: Run all tests**

Run: `cd server && python -m pytest tests/ -v`
Expected: All tests PASS

- [ ] **Step 4: Commit**

```bash
git add server/main.py
git commit -m "feat(server): add lifespan, CORS, and finalize main.py"
```

---

### Task 8: Delete Old Server and Update AGENTS.md

**Files:**
- Delete: `ourhub_server/`
- Delete: `ourhub_client/`
- Delete: `server_old/`
- Modify: `AGENTS.md`

- [ ] **Step 1: Delete old directories**

```bash
rm -rf ourhub_server/ ourhub_client/ server_old/
```

- [ ] **Step 2: Update AGENTS.md**

Replace the `### Server` section and related references. The new server section:

```markdown
### Server (`server/`)
- **Framework**: FastAPI + asyncpg (raw SQL, no ORM).
- **Pattern per feature**: `server/<feature>/router.py` (endpoints) + `server/models.py` (Pydantic schemas).
- **DB migrations**: Idempotent `CREATE TABLE IF NOT EXISTS` in `server/db/migrate.py`. Runs on startup.
- **Config**: `.env` file loaded by `pydantic-settings`.
- **Auth**: JWT (access + refresh tokens), bcrypt password hashing.

### Verification order
`python -m pytest tests/ -v` for server. `flutter analyze` → `flutter test` for client.
```

Update commands section:

```markdown
### Dart server (replaced by Python)
```bash
cd server
pip install -r requirements.txt
docker compose up -d
uvicorn main:app --reload --port 8080
python -m pytest tests/ -v
```
```

Update Key Gotchas:

```markdown
- **Two environments**: `pip install` for server, `flutter pub get` for client.
- **Android emulator loopback**: use `10.0.2.2`, not `localhost`, to reach the host server.
- **Server auto-migrates on startup**: every `uvicorn` start runs the full schema DDL.
- **No CI, no Docker, no Makefile**: everything is manual commands.
```

- [ ] **Step 3: Commit**

```bash
git add -A
git commit -m "chore: remove Serverpod server and update AGENTS.md for FastAPI"
```

---

### Task 9: Flutter Client — Models and API Client

**Files:**
- Create: `lib/features/auth/domain/models.dart`
- Create: `lib/core/network/api_client.dart`
- Create: `lib/core/network/auth_interceptor.dart`

**Interfaces:**
- Produces: `Couple`, `OurUser`, `CoupleWithUser`, `TokenResponse` Dart models
- Produces: `apiClient` (Dio instance), `AuthInterceptor`, `RefreshInterceptor`

- [ ] **Step 1: Add dio and shared_preferences to pubspec.yaml**

Add to `dependencies` in `pubspec.yaml`:
```yaml
  dio: ^5.7.0
  shared_preferences: ^2.3.4
```

Remove from `dependencies`:
```yaml
  ourhub_client:
    path: ourhub_client
  serverpod_flutter: 3.4.12
  serverpod_auth_idp_flutter: 3.4.12
  serverpod_auth_core_flutter: 3.4.12
```

- [ ] **Step 2: Run flutter pub get**

Run: `flutter pub get`
Expected: No errors

- [ ] **Step 3: Create models.dart**

```dart
class Couple {
  final int id;
  final String inviteCode;
  final String accentColor;
  final DateTime createdAt;

  Couple({
    required this.id,
    required this.inviteCode,
    required this.accentColor,
    required this.createdAt,
  });

  factory Couple.fromJson(Map<String, dynamic> json) {
    return Couple(
      id: json['id'] as int,
      inviteCode: json['invite_code'] as String,
      accentColor: json['accent_color'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class OurUser {
  final int id;
  final String name;
  final String role;
  final String? favoriteColor;

  OurUser({
    required this.id,
    required this.name,
    required this.role,
    this.favoriteColor,
  });

  factory OurUser.fromJson(Map<String, dynamic> json) {
    return OurUser(
      id: json['id'] as int,
      name: json['name'] as String,
      role: json['role'] as String,
      favoriteColor: json['favorite_color'] as String?,
    );
  }
}

class CoupleWithUser {
  final Couple couple;
  final OurUser user;

  CoupleWithUser({required this.couple, required this.user});

  factory CoupleWithUser.fromJson(Map<String, dynamic> json) {
    return CoupleWithUser(
      couple: Couple.fromJson(json['couple'] as Map<String, dynamic>),
      user: OurUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class TokenResponse {
  final int userId;
  final String accessToken;
  final String refreshToken;

  TokenResponse({
    required this.userId,
    required this.accessToken,
    required this.refreshToken,
  });

  factory TokenResponse.fromJson(Map<String, dynamic> json) {
    return TokenResponse(
      userId: json['user_id'] as int,
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
    );
  }
}

class RefreshTokenResponse {
  final String accessToken;
  final String refreshToken;

  RefreshTokenResponse({
    required this.accessToken,
    required this.refreshToken,
  });

  factory RefreshTokenResponse.fromJson(Map<String, dynamic> json) {
    return RefreshTokenResponse(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
    );
  }
}
```

- [ ] **Step 4: Create auth_interceptor.dart**

```dart
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthInterceptor extends Interceptor {
  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.path.startsWith('/auth/')) {
      return handler.next(options);
    }
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}

class RefreshInterceptor extends Interceptor {
  final Dio _dio;

  RefreshInterceptor(this._dio);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode != 401) {
      return handler.next(err);
    }

    final prefs = await SharedPreferences.getInstance();
    final refreshToken = prefs.getString('refresh_token');
    if (refreshToken == null) {
      return handler.next(err);
    }

    try {
      final response = await _dio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = response.data as Map<String, dynamic>;
      await prefs.setString('access_token', data['access_token'] as String);
      await prefs.setString('refresh_token', data['refresh_token'] as String);

      final options = err.requestOptions;
      options.headers['Authorization'] = 'Bearer ${data['access_token']}';
      final retry = await _dio.fetch(options);
      handler.resolve(retry);
    } catch (e) {
      await prefs.remove('access_token');
      await prefs.remove('refresh_token');
      await prefs.remove('user_id');
      handler.next(err);
    }
  }
}
```

- [ ] **Step 5: Create api_client.dart**

```dart
import 'package:dio/dio.dart';

import '../../config/app_config.dart';
import 'auth_interceptor.dart';

final Dio apiDio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
  ..interceptors.addAll([
    AuthInterceptor(),
    RefreshInterceptor(apiDio),
  ]);
```

- [ ] **Step 6: Verify no compile errors**

Run: `flutter analyze`
Expected: Some warnings about unused imports are OK, but no errors in the new files.

- [ ] **Step 7: Commit**

```bash
git add lib/features/auth/domain/models.dart lib/core/network/ pubspec.yaml
git commit -m "feat(client): add models, API client, and auth interceptors"
```

---

### Task 10: Flutter Client — Repositories and Providers

**Files:**
- Create: `lib/features/auth/data/auth_repository.dart`
- Create: `lib/features/auth/data/couple_repository.dart`
- Modify: `lib/core/providers/auth_provider.dart`
- Modify: `lib/core/providers/couple_provider.dart`

**Interfaces:**
- Consumes: `apiDio` from `api_client.dart`
- Consumes: Models from `models.dart`
- Produces: `AuthRepository`, `CoupleRepository`, updated providers

- [ ] **Step 1: Create auth_repository.dart**

```dart
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import '../domain/models.dart';

class AuthRepository {
  Future<TokenResponse> register(String email, String password) async {
    final response = await apiDio.post('/auth/register', data: {
      'email': email,
      'password': password,
    });
    final tokenResponse = TokenResponse.fromJson(response.data);
    await _saveTokens(tokenResponse);
    return tokenResponse;
  }

  Future<TokenResponse> login(String email, String password) async {
    final response = await apiDio.post('/auth/login', data: {
      'email': email,
      'password': password,
    });
    final tokenResponse = TokenResponse.fromJson(response.data);
    await _saveTokens(tokenResponse);
    return tokenResponse;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    await prefs.remove('user_id');
  }

  Future<bool> isAuthenticated() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access_token') != null;
  }

  Future<void> _saveTokens(TokenResponse response) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', response.accessToken);
    await prefs.setString('refresh_token', response.refreshToken);
    await prefs.setInt('user_id', response.userId);
  }
}
```

- [ ] **Step 2: Create couple_repository.dart**

```dart
import '../../../core/network/api_client.dart';
import '../domain/models.dart';

class CoupleRepository {
  Future<Couple> create({
    required String name,
    required String accentColor,
    required String pinHash,
  }) async {
    final response = await apiDio.post('/couples', data: {
      'name': name,
      'accent_color': accentColor,
      'pin_hash': pinHash,
    });
    return Couple.fromJson(response.data);
  }

  Future<Couple> join({
    required String inviteCode,
    required String name,
  }) async {
    final response = await apiDio.post('/couples/join', data: {
      'invite_code': inviteCode,
      'name': name,
    });
    return Couple.fromJson(response.data);
  }

  Future<CoupleWithUser> getMine() async {
    final response = await apiDio.get('/couples/me');
    return CoupleWithUser.fromJson(response.data);
  }
}
```

- [ ] **Step 3: Replace auth_provider.dart**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

class AuthState {
  final bool isAuthenticated;
  final int? userId;

  AuthState({required this.isAuthenticated, this.userId});

  AuthState copyWith({bool? isAuthenticated, int? userId}) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      userId: userId ?? this.userId,
    );
  }
}

final authStateProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(AuthState(isAuthenticated: false)) {
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    final userId = prefs.getInt('user_id');
    state = AuthState(
      isAuthenticated: token != null,
      userId: userId,
    );
  }

  Future<void> refresh() async {
    await _loadState();
  }

  Future<void> clear() async {
    state = AuthState(isAuthenticated: false);
  }
}
```

- [ ] **Step 4: Replace couple_provider.dart**

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/couple_repository.dart';
import '../../features/auth/domain/models.dart';

final coupleRepositoryProvider = Provider<CoupleRepository>((ref) {
  return CoupleRepository();
});

final coupleWithUserProvider = FutureProvider<CoupleWithUser?>((ref) async {
  try {
    return await ref.read(coupleRepositoryProvider).getMine();
  } catch (e) {
    return null;
  }
});

final coupleProvider = Provider<Couple?>((ref) {
  final coupleWithUser = ref.watch(coupleWithUserProvider);
  return coupleWithUser.valueOrNull?.couple;
});

final currentUserProvider = Provider<OurUser?>((ref) {
  final coupleWithUser = ref.watch(coupleWithUserProvider);
  return coupleWithUser.valueOrNull?.user;
});
```

- [ ] **Step 5: Verify no compile errors**

Run: `flutter analyze`
Expected: Errors only in files that still import serverpod (auth_gate, create_couple_screen, join_couple_screen, main.dart) — those are fixed in the next task.

- [ ] **Step 6: Commit**

```bash
git add lib/features/auth/data/ lib/core/providers/
git commit -m "feat(client): add repositories and update providers"
```

---

### Task 11: Flutter Client — UI Updates and Cleanup

**Files:**
- Modify: `lib/main.dart`
- Modify: `lib/features/auth/presentation/auth_gate.dart`
- Create: `lib/features/auth/presentation/login_screen.dart`
- Modify: `lib/features/auth/presentation/create_couple_screen.dart`
- Modify: `lib/features/auth/presentation/join_couple_screen.dart`

**Interfaces:**
- Consumes: `authRepositoryProvider`, `authStateProvider` from `auth_provider.dart`
- Consumes: `coupleRepositoryProvider`, `coupleWithUserProvider` from `couple_provider.dart`

- [ ] **Step 1: Replace main.dart**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: App()));
}
```

- [ ] **Step 2: Create login_screen.dart**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../shared/theme/app_theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _isRegister = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      setState(() => _error = 'Please fill in all fields');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repo = ref.read(authRepositoryProvider);
      if (_isRegister) {
        await repo.register(_emailController.text, _passwordController.text);
      } else {
        await repo.login(_emailController.text, _passwordController.text);
      }
      await ref.read(authStateProvider.notifier).refresh();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isRegister ? 'Create account' : 'Welcome back',
                    style: TextStyle(
                      color: NeuColors.onBackground,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _emailController,
                    style: TextStyle(color: NeuColors.onBackground),
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Email',
                      labelStyle: TextStyle(color: NeuColors.onSurfaceVariant),
                      filled: true,
                      fillColor: NeuColors.surfaceContainer,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passwordController,
                    style: TextStyle(color: NeuColors.onBackground),
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      labelStyle: TextStyle(color: NeuColors.onSurfaceVariant),
                      filled: true,
                      fillColor: NeuColors.surfaceContainer,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NeuColors.primary,
                      foregroundColor: NeuColors.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(
                            _isRegister ? 'Sign up' : 'Sign in',
                            style: const TextStyle(fontSize: 16),
                          ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => setState(() {
                      _isRegister = !_isRegister;
                      _error = null;
                    }),
                    child: Text(
                      _isRegister
                          ? 'Already have an account? Sign in'
                          : "Don't have an account? Sign up",
                      style: TextStyle(color: NeuColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

- [ ] **Step 3: Replace auth_gate.dart**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import 'login_screen.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    if (!authState.isAuthenticated) {
      return const LoginScreen();
    }

    final coupleWithUser = ref.watch(coupleWithUserProvider);

    return coupleWithUser.when(
      data: (data) {
        if (data == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            context.go('/onboarding');
          });
          return const Scaffold(
            backgroundColor: NeuColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          context.go('/pin-lock');
        });
        return const Scaffold(
          backgroundColor: NeuColors.background,
          body: Center(child: CircularProgressIndicator()),
        );
      },
      loading: () => const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          context.go('/onboarding');
        });
        return const Scaffold(
          backgroundColor: NeuColors.background,
          body: Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}
```

- [ ] **Step 4: Update create_couple_screen.dart**

Replace the `_createCouple` method and remove `import '../../../main.dart';`. The key change is replacing `client.couple.create(...)` with the repository:

Replace:
```dart
import '../../../main.dart';
```
With:
```dart
import '../../../core/providers/couple_provider.dart';
```

Wait — `couple_provider.dart` is already imported. Just remove the `main.dart` import.

In `_createCouple()`, replace:
```dart
      await client.couple.create(
        name: _nameController.text,
        accentColor: _selectedColor,
        pinHash: pinHash,
      );
```
With:
```dart
      await ref.read(coupleRepositoryProvider).create(
        name: _nameController.text,
        accentColor: _selectedColor,
        pinHash: pinHash,
      );
```

- [ ] **Step 5: Update join_couple_screen.dart**

Remove `import '../../../main.dart';`.

In `_joinCouple()`, replace:
```dart
      await client.couple.join(
        inviteCode: _codeController.text.toUpperCase(),
        name: _nameController.text,
      );
```
With:
```dart
      await ref.read(coupleRepositoryProvider).join(
        inviteCode: _codeController.text.toUpperCase(),
        name: _nameController.text,
      );
```

- [ ] **Step 6: Run flutter analyze**

Run: `flutter analyze`
Expected: No errors (warnings OK)

- [ ] **Step 7: Commit**

```bash
git add lib/
git commit -m "feat(client): migrate UI to use REST API client"
```

---

### Task 12: Final Cleanup and Verification

**Files:**
- Delete: `ourhub_client/` (if not already deleted in Task 8)
- Delete: `server_old/` (if not already deleted in Task 8)
- Modify: `pubspec.yaml` (remove `dependency_overrides` for `flutter_secure_storage` if no longer needed)

- [ ] **Step 1: Run flutter analyze**

Run: `flutter analyze`
Expected: No errors

- [ ] **Step 2: Run flutter test**

Run: `flutter test`
Expected: All existing tests pass (or no tests yet — that's OK)

- [ ] **Step 3: Run server tests**

Run: `cd server && python -m pytest tests/ -v`
Expected: All tests PASS

- [ ] **Step 4: Verify server starts and responds**

```bash
cd server && uvicorn main:app --port 8080 &
sleep 2
curl -s -X POST http://localhost:8080/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"test@test.com","password":"password123"}' | python -m json.tool
kill %1
```

Expected: JSON with `user_id`, `access_token`, `refresh_token`

- [ ] **Step 5: Final commit**

```bash
git add -A
git commit -m "chore: final cleanup after FastAPI migration"
```
