# Shared Journal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the full Shared Journal feature — server CRUD + streak + Cloudinary media signing, client repository + providers + screens wired to real data, WebSocket realtime, and author accent-color styling.

**Architecture:** Server: new `server/journal/` package with router, added to `main.py`. DB: append `journal_entries` table + trigger to `migrate.py`. Client: rewrite existing `lib/features/journal/` files from hardcoded demo to real data via Dio/Riverpod. Realtime: Postgres LISTEN/NOTIFY → FastAPI WebSocket → Flutter stream.

**Tech Stack:** FastAPI, asyncpg (raw SQL), Pydantic v2, JWT (python-jose), Flutter Riverpod, Dio, GoRouter, web_socket_channel (client), websockets (server)

**Spec:** `docs/superpowers/specs/2026-08-20-shared-journal-design.md`

## Global Constraints

- Server IDs are `int` (BIGSERIAL) — client models must use `int` for `id`, `coupleId`, `authorId`
- All server endpoints require JWT via `Authorization: Bearer` header
- Use existing `get_current_user` + `get_db` dependencies from `auth/security.py` and `database.py`
- Client follows existing Riverpod patterns: `Provider` for repositories, `StateNotifierProvider` for mutable state, `FutureProvider` for async reads
- Follow existing neumorphic theme: `NeuColors`, `NeuCard`, `NeuWell`, `NeuButton`, `NeuPillButton`, `AppTextStyles`
- Server tests: `pytest` with `httpx.AsyncClient`, `asyncio_mode = "auto"`
- No comments unless asked

---

## File Map

### Server (new/modified)
| File | Action | Purpose |
|------|--------|---------|
| `server/journal/__init__.py` | Create | Package marker |
| `server/journal/router.py` | Create | All journal endpoints + WebSocket |
| `server/models.py` | Modify | Add journal Pydantic schemas |
| `server/db/migrate.py` | Modify | Add `journal_entries` table + trigger DDL |
| `server/main.py` | Modify | Include `journal_router` |
| `server/config.py` | Modify | Add `cloudinary_api_key`, `cloudinary_api_secret`, `cloudinary_cloud_name` |
| `server/requirements.txt` | Modify | Add `websockets` |
| `server/tests/conftest.py` | Modify | Add `journal_entries` + trigger cleanup to `clean_tables` |
| `server/tests/test_journal.py` | Create | Journal endpoint tests |

### Client (new/modified)
| File | Action | Purpose |
|------|--------|---------|
| `lib/features/journal/domain/journal_entry.dart` | Rewrite | Update models with int IDs + authorName/authorFavoriteColor + JournalStreak + JournalFilter |
| `lib/features/journal/data/journal_repository.dart` | Create | API calls via Dio |
| `lib/features/journal/data/journal_providers.dart` | Create | Riverpod providers + JournalFeedNotifier |
| `lib/features/journal/data/journal_realtime_service.dart` | Create | WebSocket connection + Stream |
| `lib/features/journal/presentation/journal_feed_screen.dart` | Rewrite | Wired to real data, realtime subscribe |
| `lib/features/journal/presentation/new_entry_screen.dart` | Rewrite | Text entry + mood + Cloudinary media + Post |
| `lib/features/journal/presentation/filter_journal_sheet.dart` | Rewrite | Server-side from/to filter |
| `lib/features/journal/presentation/widgets/journal_entry_card.dart` | Create | Entry card with author accent color |
| `lib/features/journal/presentation/widgets/streak_banner.dart` | Create | Streak display for feed top |
| `lib/core/network/api_client_provider.dart` | No change | Already exposes `apiClientProvider` |
| `pubspec.yaml` | Modify | Add `web_socket_channel`, `image_picker`, `cloudinary_public` |

---

### Task 1: Server DB Schema + Trigger

**Files:**
- Modify: `server/db/migrate.py`
- Test: Manual via server startup

- [ ] **Step 1: Append journal_entries table and trigger to MIGRATION_SQL**

Open `server/db/migrate.py`. Append to the existing `MIGRATION_SQL` string, after the `couple_members` table:

```python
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

CREATE TABLE IF NOT EXISTS journal_entries (
    id         BIGSERIAL PRIMARY KEY,
    couple_id  BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    author_id  BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    text       TEXT NOT NULL,
    mood       TEXT,
    voice_url  TEXT,
    image_urls TEXT[],
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_journal_entries_couple_created
    ON journal_entries(couple_id, created_at DESC);

CREATE OR REPLACE FUNCTION notify_journal_entry() RETURNS trigger AS $$
BEGIN
    PERFORM pg_notify('journal_entry', json_build_object(
        'couple_id', NEW.couple_id,
        'author_id', NEW.author_id,
        'id', NEW.id,
        'created_at', NEW.created_at
    )::text);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS journal_entry_notify ON journal_entries;
CREATE TRIGGER journal_entry_notify
    AFTER INSERT ON journal_entries
    FOR EACH ROW EXECUTE FUNCTION notify_journal_entry();
"""
```

- [ ] **Step 2: Verify migration runs**

```bash
cd server && python -c "import asyncio; from database import init_pool; from db.migrate import run_migrations; asyncio.run(init_pool())" 2>&1 | head -5
```

This will fail if no DB is running — that's fine, just verify the syntax is valid:

```bash
cd server && python -c "from db.migrate import MIGRATION_SQL; print('OK, length:', len(MIGRATION_SQL))"
```

Expected: `OK, length: ...`

- [ ] **Step 3: Commit**

```bash
git add server/db/migrate.py
git commit -m "feat(server): add journal_entries table + pg_notify trigger"
```

---

### Task 2: Server Pydantic Models

**Files:**
- Modify: `server/models.py`

**Interfaces:**
- Produces: `CreateJournalEntryRequest`, `JournalEntryResponse`, `JournalListResponse`, `JournalStreakResponse`, `MediaSignResponse` — consumed by `server/journal/router.py`

- [ ] **Step 1: Add journal schemas to models.py**

Append to `server/models.py`:

```python
from typing import List, Optional


class CreateJournalEntryRequest(BaseModel):
    text: str
    mood: Optional[str] = None
    voice_url: Optional[str] = None
    image_urls: List[str] = []


class JournalEntryResponse(BaseModel):
    id: int
    couple_id: int
    author_id: int
    author_name: Optional[str] = None
    author_favorite_color: Optional[str] = None
    text: str
    mood: Optional[str] = None
    voice_url: Optional[str] = None
    image_urls: List[str] = []
    created_at: datetime


class JournalListResponse(BaseModel):
    entries: List[JournalEntryResponse]
    total: int
    page: int
    has_more: bool


class JournalStreakResponse(BaseModel):
    current_streak: int
    longest_streak: int


class MediaSignResponse(BaseModel):
    signature: str
    timestamp: int
    api_key: str
    cloud_name: str
```

- [ ] **Step 2: Verify import**

```bash
cd server && python -c "from models import CreateJournalEntryRequest, JournalEntryResponse, JournalListResponse, JournalStreakResponse, MediaSignResponse; print('OK')"
```

Expected: `OK`

- [ ] **Step 3: Commit**

```bash
git add server/models.py
git commit -m "feat(server): add journal Pydantic schemas"
```

---

### Task 3: Server Config for Cloudinary

**Files:**
- Modify: `server/config.py`

**Interfaces:**
- Produces: `settings.cloudinary_api_key`, `settings.cloudinary_api_secret`, `settings.cloudinary_cloud_name` — consumed by media sign endpoint

- [ ] **Step 1: Add Cloudinary fields to Settings**

```python
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str
    jwt_secret: str
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7
    cloudinary_api_key: str = ""
    cloudinary_api_secret: str = ""
    cloudinary_cloud_name: str = ""
    model_config = SettingsConfigDict(env_file=".env")


settings = Settings()
```

- [ ] **Step 2: Commit**

```bash
git add server/config.py
git commit -m "feat(server): add Cloudinary config settings"
```

---

### Task 4: Server Journal Router — CRUD Endpoints

**Files:**
- Create: `server/journal/__init__.py`
- Create: `server/journal/router.py`
- Test: `server/tests/test_journal.py`

**Interfaces:**
- Consumes: `get_current_user` (from `auth/security.py`), `get_db` (from `database.py`), all journal Pydantic models (from `models.py`)
- Produces: `journal_router` (APIRouter) — included by `server/main.py`

- [ ] **Step 1: Create package marker**

```bash
touch server/journal/__init__.py
```

- [ ] **Step 2: Write failing tests for CRUD**

Create `server/tests/test_journal.py`:

```python
import pytest
from httpx import AsyncClient


async def _register_and_get_token(client: AsyncClient, email: str = "journal@a.com") -> str:
    resp = await client.post(
        "/auth/register", json={"email": email, "password": "password123"}
    )
    return resp.json()["access_token"]


async def _create_couple(client: AsyncClient, token: str) -> dict:
    resp = await client.post(
        "/couples",
        json={"name": "Test", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    return resp.json()


async def test_create_entry(client: AsyncClient):
    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    resp = await client.post(
        "/journal/entries",
        json={"text": "Hello world", "mood": "happy"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["text"] == "Hello world"
    assert data["mood"] == "happy"
    assert data["id"] > 0
    assert data["author_name"] == "Test"


async def test_create_entry_no_couple(client: AsyncClient):
    token = await _register_and_get_token(client, "nocouple@a.com")
    resp = await client.post(
        "/journal/entries",
        json={"text": "Hello"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


async def test_list_entries(client: AsyncClient):
    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    await client.post(
        "/journal/entries",
        json={"text": "Entry 1"},
        headers={"Authorization": f"Bearer {token}"},
    )
    await client.post(
        "/journal/entries",
        json={"text": "Entry 2"},
        headers={"Authorization": f"Bearer {token}"},
    )
    resp = await client.get(
        "/journal/entries",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert len(data["entries"]) == 2
    assert data["total"] == 2
    assert data["has_more"] is False


async def test_list_entries_with_from_filter(client: AsyncClient):
    from datetime import datetime, timedelta, timezone

    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    await client.post(
        "/journal/entries",
        json={"text": "Old entry"},
        headers={"Authorization": f"Bearer {token}"},
    )
    future = (datetime.now(timezone.utc) + timedelta(hours=1)).isoformat()
    resp = await client.get(
        f"/journal/entries?from={future}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    assert len(resp.json()["entries"]) == 0


async def test_delete_own_entry(client: AsyncClient):
    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    create_resp = await client.post(
        "/journal/entries",
        json={"text": "Delete me"},
        headers={"Authorization": f"Bearer {token}"},
    )
    entry_id = create_resp.json()["id"]
    resp = await client.delete(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 204


async def test_delete_partner_entry_forbidden(client: AsyncClient):
    token1 = await _register_and_get_token(client, "owner@a.com")
    couple = await _create_couple(client, token1)

    token2 = await _register_and_get_token(client, "partner@a.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Partner"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    create_resp = await client.post(
        "/journal/entries",
        json={"text": "Owner entry"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    entry_id = create_resp.json()["id"]

    resp = await client.delete(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp.status_code == 403


async def test_get_single_entry(client: AsyncClient):
    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    create_resp = await client.post(
        "/journal/entries",
        json={"text": "Single entry"},
        headers={"Authorization": f"Bearer {token}"},
    )
    entry_id = create_resp.json()["id"]
    resp = await client.get(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    assert resp.json()["text"] == "Single entry"
    assert resp.json()["author_name"] == "Test"


async def test_unauthorized(client: AsyncClient):
    resp = await client.get("/journal/entries")
    assert resp.status_code == 401
```

- [ ] **Step 3: Run tests — verify they fail**

```bash
cd server && python -m pytest tests/test_journal.py -v 2>&1 | tail -20
```

Expected: FAIL (404 or import error since router doesn't exist yet)

- [ ] **Step 4: Implement journal router with CRUD endpoints**

Create `server/journal/router.py`:

```python
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, Query
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    CreateJournalEntryRequest,
    JournalEntryResponse,
    JournalListResponse,
)

journal_router = APIRouter(prefix="/journal", tags=["journal"])


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


def _row_to_entry_response(row) -> JournalEntryResponse:
    return JournalEntryResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        author_id=row["author_id"],
        author_name=row.get("author_name"),
        author_favorite_color=row.get("author_favorite_color"),
        text=row["text"],
        mood=row["mood"],
        voice_url=row["voice_url"],
        image_urls=row["image_urls"] or [],
        created_at=row["created_at"],
    )


@journal_router.post("/entries", response_model=JournalEntryResponse, status_code=201)
async def create_entry(
    body: CreateJournalEntryRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        """INSERT INTO journal_entries (couple_id, author_id, text, mood, voice_url, image_urls)
           VALUES ($1, $2, $3, $4, $5, $6)
           RETURNING id, couple_id, author_id, text, mood, voice_url, image_urls, created_at""",
        couple_id,
        user_id,
        body.text,
        body.mood,
        body.voice_url,
        body.image_urls,
    )

    member = await db.fetchrow(
        "SELECT name, favorite_color FROM couple_members WHERE user_id = $1",
        user_id,
    )

    entry = _row_to_entry_response(row)
    entry.author_name = member["name"] if member else None
    entry.author_favorite_color = member["favorite_color"] if member else None
    return entry


@journal_router.get("/entries", response_model=JournalListResponse)
async def list_entries(
    from_time: str | None = Query(None, alias="from"),
    to_time: str | None = Query(None, alias="to"),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    offset = (page - 1) * limit

    conditions = ["je.couple_id = $1"]
    params: list = [couple_id]
    idx = 2

    if from_time:
        conditions.append(f"je.created_at >= ${idx}")
        params.append(datetime.fromisoformat(from_time))
        idx += 1
    if to_time:
        conditions.append(f"je.created_at <= ${idx}")
        params.append(datetime.fromisoformat(to_time))
        idx += 1

    where = " AND ".join(conditions)

    total = await db.fetchval(
        f"SELECT COUNT(*) FROM journal_entries je WHERE {where}",
        *params,
    )

    rows = await db.fetch(
        f"""SELECT je.id, je.couple_id, je.author_id, je.text, je.mood,
                   je.voice_url, je.image_urls, je.created_at,
                   cm.name AS author_name, cm.favorite_color AS author_favorite_color
            FROM journal_entries je
            JOIN couple_members cm ON cm.user_id = je.author_id AND cm.couple_id = je.couple_id
            WHERE {where}
            ORDER BY je.created_at DESC
            LIMIT ${idx} OFFSET ${idx + 1}""",
        *params,
        limit,
        offset,
    )

    entries = [_row_to_entry_response(r) for r in rows]
    has_more = (offset + limit) < total

    return JournalListResponse(
        entries=entries,
        total=total,
        page=page,
        has_more=has_more,
    )


@journal_router.get("/entries/{entry_id}", response_model=JournalEntryResponse)
async def get_entry(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        """SELECT je.id, je.couple_id, je.author_id, je.text, je.mood,
                  je.voice_url, je.image_urls, je.created_at,
                  cm.name AS author_name, cm.favorite_color AS author_favorite_color
           FROM journal_entries je
           JOIN couple_members cm ON cm.user_id = je.author_id AND cm.couple_id = je.couple_id
           WHERE je.id = $1 AND je.couple_id = $2""",
        entry_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Entry not found")
    return _row_to_entry_response(row)


@journal_router.delete("/entries/{entry_id}", status_code=204)
async def delete_entry(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        "SELECT author_id FROM journal_entries WHERE id = $1 AND couple_id = $2",
        entry_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Entry not found")
    if row["author_id"] != user_id:
        raise HTTPException(status_code=403, detail="Can only delete your own entries")

    await db.execute("DELETE FROM journal_entries WHERE id = $1", entry_id)
```

- [ ] **Step 5: Register router in main.py**

Add to `server/main.py`:

```python
from journal.router import journal_router

# ... after existing includes:
app.include_router(journal_router)
```

- [ ] **Step 6: Update test conftest cleanup**

Add to `clean_tables` fixture in `server/tests/conftest.py`:

```python
@pytest_asyncio.fixture(autouse=True)
async def clean_tables(db: asyncpg.Connection):
    yield
    await db.execute("DELETE FROM journal_entries")
    await db.execute("DELETE FROM couple_members")
    await db.execute("DELETE FROM couples")
    await db.execute("DELETE FROM users")
```

- [ ] **Step 7: Run tests — verify they pass**

```bash
cd server && python -m pytest tests/test_journal.py -v
```

Expected: All PASS

- [ ] **Step 8: Run full test suite**

```bash
cd server && python -m pytest tests/ -v
```

Expected: All PASS

- [ ] **Step 9: Commit**

```bash
git add server/journal/ server/models.py server/main.py server/tests/conftest.py server/tests/test_journal.py
git commit -m "feat(server): journal CRUD endpoints with tests"
```

---

### Task 5: Server Streak Endpoint

**Files:**
- Modify: `server/journal/router.py`
- Modify: `server/tests/test_journal.py`

**Interfaces:**
- Consumes: `_get_couple_id` (from Task 4), `JournalStreakResponse` (from models.py)
- Produces: `GET /journal/streak` endpoint

- [ ] **Step 1: Write failing tests for streak**

Append to `server/tests/test_journal.py`:

```python
async def test_streak_no_entries(client: AsyncClient):
    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    resp = await client.get(
        "/journal/streak",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


async def test_streak_both_partners_post_today(client: AsyncClient):
    from datetime import datetime, timezone

    token1 = await _register_and_get_token(client, "streak1@a.com")
    couple = await _create_couple(client, token1)

    token2 = await _register_and_get_token(client, "streak2@a.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "P2"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    await client.post(
        "/journal/entries",
        json={"text": "P1 today"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    await client.post(
        "/journal/entries",
        json={"text": "P2 today"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    resp = await client.get(
        "/journal/streak",
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] >= 1
    assert data["longest_streak"] >= 1


async def test_streak_only_one_partner(client: AsyncClient):
    token1 = await _register_and_get_token(client, "solo1@a.com")
    couple = await _create_couple(client, token1)

    token2 = await _register_and_get_token(client, "solo2@a.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "P2"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    await client.post(
        "/journal/entries",
        json={"text": "Only P1 today"},
        headers={"Authorization": f"Bearer {token1}"},
    )

    resp = await client.get(
        "/journal/streak",
        headers={"Authorization": f"Bearer {token1}"},
    )
    data = resp.json()
    assert data["current_streak"] == 0
```

- [ ] **Step 2: Run tests — verify they fail**

```bash
cd server && python -m pytest tests/test_journal.py::test_streak_no_entries tests/test_journal.py::test_streak_both_partners_post_today tests/test_journal.py::test_streak_only_one_partner -v
```

Expected: FAIL (404 — endpoint doesn't exist)

- [ ] **Step 3: Implement streak endpoint**

Add to `server/journal/router.py` (after the `delete_entry` endpoint):

```python
@journal_router.get("/streak", response_model=JournalStreakResponse)
async def get_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    rows = await db.fetch(
        """SELECT DATE(created_at) AS day, author_id
           FROM journal_entries
           WHERE couple_id = $1
           GROUP BY day, author_id""",
        couple_id,
    )

    if not rows:
        return JournalStreakResponse(current_streak=0, longest_streak=0)

    from collections import defaultdict
    from datetime import date, timedelta

    day_authors: dict[date, set[int]] = defaultdict(set)
    for r in rows:
        day_authors[r["day"]].add(r["author_id"])

    member_rows = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    partner_ids = {m["user_id"] for m in member_rows}

    complete_days = {
        d for d, authors in day_authors.items()
        if partner_ids.issubset(authors)
    }

    if not complete_days:
        return JournalStreakResponse(current_streak=0, longest_streak=0)

    today = date.today()
    sorted_days = sorted(complete_days, reverse=True)

    current_streak = 0
    check = today
    if check not in complete_days:
        check = today - timedelta(days=1)
    while check in complete_days:
        current_streak += 1
        check -= timedelta(days=1)

    longest_streak = 0
    run = 0
    prev = None
    for d in sorted(complete_days):
        if prev is not None and (prev - d).days == 1:
            run += 1
        else:
            run = 1
        longest_streak = max(longest_streak, run)
        prev = d

    return JournalStreakResponse(
        current_streak=current_streak,
        longest_streak=longest_streak,
    )
```

Add `JournalStreakResponse` to the import at the top of the file.

- [ ] **Step 4: Run tests — verify they pass**

```bash
cd server && python -m pytest tests/test_journal.py -v
```

Expected: All PASS

- [ ] **Step 5: Commit**

```bash
git add server/journal/router.py server/tests/test_journal.py
git commit -m "feat(server): journal streak endpoint"
```

---

### Task 6: Server Media Sign Endpoint

**Files:**
- Modify: `server/journal/router.py`
- Modify: `server/tests/test_journal.py`

**Interfaces:**
- Consumes: `settings.cloudinary_*` (from config.py), `MediaSignResponse` (from models.py)
- Produces: `POST /journal/media/sign` endpoint

- [ ] **Step 1: Add cloudinary dependency**

```bash
cd server && pip install cloudinary
```

Add `cloudinary` to `server/requirements.txt`:

```
cloudinary>=1.40.0
```

- [ ] **Step 2: Write failing test**

Append to `server/tests/test_journal.py`:

```python
async def test_media_sign(client: AsyncClient):
    token = await _register_and_get_token(client)
    await _create_couple(client, token)
    resp = await client.post(
        "/journal/media/sign",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert "signature" in data
    assert "timestamp" in data
    assert "api_key" in data
    assert "cloud_name" in data
```

- [ ] **Step 3: Run test — verify it fails**

```bash
cd server && python -m pytest tests/test_journal.py::test_media_sign -v
```

Expected: FAIL (404)

- [ ] **Step 4: Implement media sign endpoint**

Add to `server/journal/router.py`:

```python
import hashlib
import time

@journal_router.post("/media/sign", response_model=MediaSignResponse)
async def media_sign(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await _get_couple_id(db, user_id)

    timestamp = int(time.time())
    params_to_sign = f"timestamp={timestamp}"
    signature = hashlib.sha1(
        f"{settings.cloudinary_api_secret}{params_to_sign}".encode()
    ).hexdigest()

    return MediaSignResponse(
        signature=signature,
        timestamp=timestamp,
        api_key=settings.cloudinary_api_key,
        cloud_name=settings.cloudinary_cloud_name,
    )
```

Add `MediaSignResponse` to imports and `import hashlib, time` at top.

- [ ] **Step 5: Run tests — verify they pass**

```bash
cd server && python -m pytest tests/test_journal.py -v
```

Expected: All PASS

- [ ] **Step 6: Commit**

```bash
git add server/journal/router.py server/tests/test_journal.py server/requirements.txt
git commit -m "feat(server): media sign endpoint for Cloudinary"
```

---

### Task 7: Server WebSocket Realtime Endpoint

**Files:**
- Modify: `server/journal/router.py`
- Modify: `server/requirements.txt`

**Interfaces:**
- Consumes: `decode_token` (from `auth/security.py`), Postgres `LISTEN journal_entry`
- Produces: `WS /ws/journal` endpoint

- [ ] **Step 1: Add websockets dependency**

Add to `server/requirements.txt`:

```
websockets>=12.0
```

```bash
cd server && pip install websockets
```

- [ ] **Step 2: Implement WebSocket endpoint**

Add to `server/journal/router.py`:

```python
import json

from fastapi import WebSocket, WebSocketDisconnect
from database import pool


@journal_router.websocket("/ws/journal")
async def ws_journal(websocket: WebSocket, token: str):
    from auth.security import decode_token

    try:
        payload = decode_token(token)
        user_id = int(payload["sub"])
    except Exception:
        await websocket.close(code=4001, reason="Invalid token")
        return

    async with pool.acquire() as db:
        member = await db.fetchrow(
            "SELECT couple_id FROM couple_members WHERE user_id = $1",
            user_id,
        )
        if not member:
            await websocket.close(code=4004, reason="Not part of a couple")
            return
        couple_id = member["couple_id"]

    await websocket.accept()

    async with pool.acquire() as db:
        await db.add_listener("journal_entry", lambda conn, pid, channel, payload: None)

    listen_conn = await pool.acquire()
    try:
        async def on_notify(conn, pid, channel, payload):
            try:
                data = json.loads(payload)
                if data["couple_id"] == couple_id:
                    await websocket.send_json({
                        "type": "new_entry",
                        "entry_id": data["id"],
                        "author_id": data["author_id"],
                        "created_at": data["created_at"],
                    })
            except Exception:
                pass

        await listen_conn.add_listener("journal_entry", on_notify)

        try:
            while True:
                await websocket.receive_text()
        except WebSocketDisconnect:
            pass
        finally:
            await listen_conn.remove_listener("journal_entry", on_notify)
            await pool.release(listen_conn)
```

- [ ] **Step 3: Verify syntax**

```bash
cd server && python -c "from journal.router import journal_router; print('OK')"
```

Expected: `OK`

- [ ] **Step 4: Commit**

```bash
git add server/journal/router.py server/requirements.txt
git commit -m "feat(server): WebSocket endpoint for journal realtime"
```

---

### Task 8: Client Domain Models + Repository

**Files:**
- Modify: `lib/features/journal/domain/journal_entry.dart`
- Create: `lib/features/journal/data/journal_repository.dart`

**Interfaces:**
- Produces: `JournalEntry` (int IDs), `JournalStreak`, `JournalFilter`, `JournalListResponse`, `JournalRepository` — consumed by providers and screens

- [ ] **Step 1: Rewrite domain model**

Replace `lib/features/journal/domain/journal_entry.dart`:

```dart
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.coupleId,
    required this.authorId,
    this.authorName,
    this.authorFavoriteColor,
    required this.text,
    this.mood,
    this.voiceUrl,
    this.imageUrls = const [],
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String? authorFavoriteColor;
  final String text;
  final String? mood;
  final String? voiceUrl;
  final List<String> imageUrls;
  final DateTime createdAt;

  factory JournalEntry.fromJson(Map<String, dynamic> json) {
    return JournalEntry(
      id: json['id'] as int,
      coupleId: json['couple_id'] as int,
      authorId: json['author_id'] as int,
      authorName: json['author_name'] as String?,
      authorFavoriteColor: json['author_favorite_color'] as String?,
      text: json['text'] as String,
      mood: json['mood'] as String?,
      voiceUrl: json['voice_url'] as String?,
      imageUrls: (json['image_urls'] as List?)?.cast<String>() ?? [],
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class JournalListResponse {
  const JournalListResponse({
    required this.entries,
    required this.total,
    required this.page,
    required this.hasMore,
  });

  final List<JournalEntry> entries;
  final int total;
  final int page;
  final bool hasMore;

  factory JournalListResponse.fromJson(Map<String, dynamic> json) {
    return JournalListResponse(
      entries: (json['entries'] as List)
          .map((e) => JournalEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: json['total'] as int,
      page: json['page'] as int,
      hasMore: json['has_more'] as bool,
    );
  }
}

class JournalStreak {
  const JournalStreak({
    required this.currentStreak,
    required this.longestStreak,
  });

  final int currentStreak;
  final int longestStreak;

  factory JournalStreak.fromJson(Map<String, dynamic> json) {
    return JournalStreak(
      currentStreak: json['current_streak'] as int,
      longestStreak: json['longest_streak'] as int,
    );
  }
}

class JournalFilter {
  const JournalFilter({this.from, this.to});

  final DateTime? from;
  final DateTime? to;

  bool get isEmpty => from == null && to == null;
}
```

- [ ] **Step 2: Create repository**

Create `lib/features/journal/data/journal_repository.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/journal_entry.dart';

class JournalRepository {
  JournalRepository(this._dio);

  final Dio _dio;

  Future<JournalEntry> createEntry({
    required String text,
    String? mood,
    String? voiceUrl,
    List<String>? imageUrls,
  }) async {
    final response = await _dio.post(
      '/journal/entries',
      data: {
        'text': text,
        if (mood != null) 'mood': mood,
        if (voiceUrl != null) 'voice_url': voiceUrl,
        if (imageUrls != null && imageUrls.isNotEmpty) 'image_urls': imageUrls,
      },
    );
    return JournalEntry.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<JournalListResponse> listEntries({
    DateTime? from,
    DateTime? to,
    int page = 1,
    int limit = 20,
  }) async {
    final params = <String, dynamic>{
      'page': page,
      'limit': limit,
    };
    if (from != null) params['from'] = from.toUtc().toIso8601String();
    if (to != null) params['to'] = to.toUtc().toIso8601String();

    final response = await _dio.get('/journal/entries', queryParameters: params);
    return JournalListResponse.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<JournalEntry> getEntry(int id) async {
    final response = await _dio.get('/journal/entries/$id');
    return JournalEntry.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> deleteEntry(int id) async {
    await _dio.delete('/journal/entries/$id');
  }

  Future<JournalStreak> getStreak() async {
    final response = await _dio.get('/journal/streak');
    return JournalStreak.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<Map<String, dynamic>> getMediaSign() async {
    final response = await _dio.post('/journal/media/sign');
    return Map<String, dynamic>.from(response.data as Map);
  }
}

final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  return JournalRepository(ref.watch(apiClientProvider));
});
```

- [ ] **Step 3: Verify no analysis errors**

```bash
flutter analyze lib/features/journal/domain/journal_entry.dart lib/features/journal/data/journal_repository.dart 2>&1 | tail -10
```

Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/journal/domain/journal_entry.dart lib/features/journal/data/journal_repository.dart
git commit -m "feat(client): journal domain models + repository"
```

---

### Task 9: Client Providers + Feed Notifier

**Files:**
- Create: `lib/features/journal/data/journal_providers.dart`

**Interfaces:**
- Consumes: `JournalRepository` (from Task 8), `JournalEntry`, `JournalFilter` (from Task 8)
- Produces: `journalFeedProvider`, `journalStreakProvider`, `journalFilterProvider`, `JournalFeedNotifier` — consumed by screens

- [ ] **Step 1: Create providers**

Create `lib/features/journal/data/journal_providers.dart`:

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/journal_entry.dart';
import 'journal_repository.dart';
import 'journal_realtime_service.dart';

final journalFilterProvider = StateProvider<JournalFilter>((ref) {
  return const JournalFilter();
});

final journalStreakProvider = FutureProvider<JournalStreak>((ref) async {
  final repo = ref.watch(journalRepositoryProvider);
  return repo.getStreak();
});

final journalFeedProvider =
    StateNotifierProvider<JournalFeedNotifier, AsyncValue<List<JournalEntry>>>(
  (ref) => JournalFeedNotifier(ref),
);

class JournalFeedNotifier extends StateNotifier<AsyncValue<List<JournalEntry>>> {
  JournalFeedNotifier(this._ref) : super(const AsyncValue.loading()) {
    loadFirstPage();
    _ref.listen<JournalRealtimeEvent?>(journalRealtimeProvider, (prev, next) {
      if (next != null && next.type == 'new_entry') {
        _ref.read(journalRepositoryProvider).getEntry(next.entryId).then((entry) {
          prependEntry(entry);
        });
      }
    });
  }

  final Ref _ref;
  int _currentPage = 1;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  Future<void> loadFirstPage() async {
    state = const AsyncValue.loading();
    try {
      final filter = _ref.read(journalFilterProvider);
      final repo = _ref.read(journalRepositoryProvider);
      final result = await repo.listEntries(
        from: filter.from,
        to: filter.to,
        page: 1,
      );
      _currentPage = 1;
      _hasMore = result.hasMore;
      state = AsyncValue.data(result.entries);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    try {
      final filter = _ref.read(journalFilterProvider);
      final repo = _ref.read(journalRepositoryProvider);
      final result = await repo.listEntries(
        from: filter.from,
        to: filter.to,
        page: _currentPage + 1,
      );
      _currentPage = result.page;
      _hasMore = result.hasMore;
      state = AsyncValue.data([
        ...state.value ?? [],
        ...result.entries,
      ]);
    } finally {
      _isLoadingMore = false;
    }
  }

  void prependEntry(JournalEntry entry) {
    final current = state.value ?? [];
    if (current.any((e) => e.id == entry.id)) return;
    state = AsyncValue.data([entry, ...current]);
  }

  Future<void> refresh() async {
    _currentPage = 1;
    _hasMore = true;
    await loadFirstPage();
    _ref.invalidate(journalStreakProvider);
  }

  void applyFilter(JournalFilter filter) {
    _ref.read(journalFilterProvider.notifier).state = filter;
    loadFirstPage();
  }
}
```

- [ ] **Step 2: Verify no analysis errors**

```bash
flutter analyze lib/features/journal/data/journal_providers.dart 2>&1 | tail -5
```

Expected: No errors (realtime service doesn't exist yet — will be created in Task 10, but the import should resolve once we create it)

- [ ] **Step 3: Commit**

```bash
git add lib/features/journal/data/journal_providers.dart
git commit -m "feat(client): journal Riverpod providers + feed notifier"
```

---

### Task 10: Client Realtime Service

**Files:**
- Create: `lib/features/journal/data/journal_realtime_service.dart`

**Interfaces:**
- Consumes: `AppConfig.apiBaseUrl`, SharedPreferences `access_token`
- Produces: `journalRealtimeProvider` (StreamProvider<JournalRealtimeEvent?>) — consumed by JournalFeedNotifier

- [ ] **Step 1: Add web_socket_channel dependency**

Add to `pubspec.yaml` under `dependencies:`:

```yaml
  web_socket_channel: ^3.0.1
```

Run:

```bash
flutter pub get
```

- [ ] **Step 2: Create realtime service**

Create `lib/features/journal/data/journal_realtime_service.dart`:

```dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/config/app_config.dart';

class JournalRealtimeEvent {
  const JournalRealtimeEvent({
    required this.type,
    required this.entryId,
    required this.authorId,
    required this.createdAt,
  });

  final String type;
  final int entryId;
  final int authorId;
  final String createdAt;
}

final journalRealtimeProvider = StreamProvider<JournalRealtimeEvent?>((ref) async* {
  final controller = StreamController<JournalRealtimeEvent?>();
  WebSocketChannel? channel;
  Timer? reconnectTimer;
  var delay = 1;

  Future<void> connect() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    if (token == null) return;

    final wsUrl = AppConfig.apiBaseUrl.replaceFirst('http', 'ws');
    channel = WebSocketChannel.connect(
      Uri.parse('$wsUrl/ws/journal?token=$token'),
    );

    channel!.stream.listen(
      (data) {
        delay = 1;
        final json = jsonDecode(data as String) as Map<String, dynamic>;
        controller.add(JournalRealtimeEvent(
          type: json['type'] as String,
          entryId: json['entry_id'] as int,
          authorId: json['author_id'] as int,
          createdAt: json['created_at'] as String,
        ));
      },
      onError: (_) {},
      onDone: () {
        reconnectTimer?.cancel();
        reconnectTimer = Timer(Duration(seconds: delay), () {
          delay = (delay * 2).clamp(1, 30);
          connect();
        });
      },
    );
  }

  connect();
  ref.onDispose(() {
    reconnectTimer?.cancel();
    channel?.sink.close();
    controller.close();
  });

  yield* controller.stream;
});
```

- [ ] **Step 3: Verify syntax**

```bash
flutter analyze lib/features/journal/data/journal_realtime_service.dart 2>&1 | tail -5
```

Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/journal/data/journal_realtime_service.dart pubspec.yaml pubspec.lock
git commit -m "feat(client): journal WebSocket realtime service"
```

---

### Task 11: Client Journal Entry Card Widget

**Files:**
- Create: `lib/features/journal/presentation/widgets/journal_entry_card.dart`

**Interfaces:**
- Consumes: `JournalEntry` (from Task 8), `NeuColors`/`AppTextStyles` (from theme)
- Produces: `JournalEntryCard` widget — used by `JournalFeedScreen`

- [ ] **Step 1: Create widget**

Create `lib/features/journal/presentation/widgets/journal_entry_card.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../../domain/journal_entry.dart';

class JournalEntryCard extends StatelessWidget {
  const JournalEntryCard({super.key, required this.entry, this onDelete});

  final JournalEntry entry;
  final VoidCallback? onDelete;

  IconData _moodIcon(String? mood) {
    switch (mood) {
      case 'happy':
        return Icons.favorite;
      case 'calm':
        return Icons.sentiment_satisfied;
      case 'grateful':
        return Icons.volunteer_activism;
      case 'excited':
        return Icons.bolt;
      case 'reflective':
        return Icons.nightlight;
      default:
        return Icons.wb_sunny;
    }
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final entryDay = DateTime(dt.year, dt.month, dt.day);
    final time = '${dt.hour % 12 == 0 ? 12 : dt.hour % 12}:${dt.minute.toString().padLeft(2, '0')} ${dt.hour >= 12 ? 'PM' : 'AM'}';

    if (entryDay == today) return 'TODAY $time';
    if (entryDay == today.subtract(const Duration(days: 1))) {
      return 'YESTERDAY $time';
    }
    final months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return '${months[dt.month - 1]} ${dt.day} $time';
  }

  Color _barColor() {
    if (entry.authorFavoriteColor != null) {
      final hex = entry.authorFavoriteColor!.replaceFirst('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    }
    return NeuColors.primaryContainer;
  }

  @override
  Widget build(BuildContext context) {
    return NeuCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 16,
      margin: const EdgeInsets.only(bottom: 24),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: _barColor(),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 16,
                        color: NeuColors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _formatTimestamp(entry.createdAt),
                        style: AppTextStyles.labelCaps.copyWith(
                          color: NeuColors.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        _moodIcon(entry.mood),
                        size: 18,
                        color: NeuColors.onSurfaceVariant,
                      ),
                      if (onDelete != null) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: onDelete,
                          child: Icon(
                            Icons.delete_outline,
                            size: 16,
                            color: NeuColors.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (entry.authorName != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      entry.authorName!,
                      style: AppTextStyles.labelCaps.copyWith(
                        color: _barColor(),
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    entry.text,
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurfaceVariant,
                    ),
                  ),
                  if (entry.imageUrls.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 128,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: entry.imageUrls.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          return NeuWell(
                            borderRadius: 12,
                            child: Image.network(
                              entry.imageUrls[index],
                              width: 128,
                              height: 128,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 128,
                                height: 128,
                                alignment: Alignment.center,
                                child: const Icon(Icons.image, color: NeuColors.onSurfaceVariant, size: 32),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  if (entry.voiceUrl != null) ...[
                    const SizedBox(height: 12),
                    NeuWell(
                      borderRadius: 12,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.play_arrow, color: NeuColors.primary, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Voice Note',
                            style: AppTextStyles.bodyMd.copyWith(
                              color: NeuColors.onSurface,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Verify syntax**

```bash
flutter analyze lib/features/journal/presentation/widgets/journal_entry_card.dart 2>&1 | tail -5
```

Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/journal/presentation/widgets/journal_entry_card.dart
git commit -m "feat(client): JournalEntryCard widget with author accent color"
```

---

### Task 12: Client Streak Banner Widget

**Files:**
- Create: `lib/features/journal/presentation/widgets/streak_banner.dart`

**Interfaces:**
- Consumes: `JournalStreak` (from Task 8)
- Produces: `StreakBanner` widget — used by `JournalFeedScreen`

- [ ] **Step 1: Create widget**

Create `lib/features/journal/presentation/widgets/streak_banner.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../../domain/journal_entry.dart';

class StreakBanner extends StatelessWidget {
  const StreakBanner({super.key, required this.streak});

  final JournalStreak streak;

  @override
  Widget build(BuildContext context) {
    if (streak.currentStreak == 0 && streak.longestStreak == 0) {
      return const SizedBox.shrink();
    }

    return NeuWell(
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          const Text('🔥', style: TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${streak.currentStreak} day streak',
                style: AppTextStyles.headlineSm.copyWith(
                  color: NeuColors.onSurface,
                ),
              ),
              if (streak.longestStreak > streak.currentStreak)
                Text(
                  'Longest: ${streak.longestStreak} days',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Verify syntax**

```bash
flutter analyze lib/features/journal/presentation/widgets/streak_banner.dart 2>&1 | tail -5
```

Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/journal/presentation/widgets/streak_banner.dart
git commit -m "feat(client): StreakBanner widget"
```

---

### Task 13: Client Journal Feed Screen (Rewired)

**Files:**
- Rewrite: `lib/features/journal/presentation/journal_feed_screen.dart`

**Interfaces:**
- Consumes: `journalFeedProvider`, `journalStreakProvider`, `journalRealtimeProvider`, `JournalEntryCard`, `StreakBanner`, `FilterJournalSheet`
- Produces: `JournalFeedScreen` widget — used by `HomeShell`

- [ ] **Step 1: Rewrite feed screen**

Replace `lib/features/journal/presentation/journal_feed_screen.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';

import '../data/journal_providers.dart';
import 'filter_journal_sheet.dart';
import 'widgets/journal_entry_card.dart';
import 'widgets/streak_banner.dart';

class JournalFeedScreen extends ConsumerWidget {
  const JournalFeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(journalFeedProvider);
    final streakAsync = ref.watch(journalStreakProvider);

    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              _buildTopBar(context, ref, streakAsync),
              Expanded(
                child: feedAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: NeuColors.primary),
                  ),
                  error: (e, _) => Center(
                    child: Text(
                      'Failed to load entries',
                      style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                    ),
                  ),
                  data: (entries) {
                    if (entries.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.book_outlined, size: 48, color: NeuColors.onSurfaceVariant.withValues(alpha: 0.4)),
                            const SizedBox(height: 16),
                            Text(
                              'No entries yet',
                              style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tap + to write your first entry',
                              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant.withValues(alpha: 0.6)),
                            ),
                          ],
                        ),
                      );
                    }
                    return RefreshIndicator(
                      color: NeuColors.primary,
                      onRefresh: () => ref.read(journalFeedProvider.notifier).refresh(),
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: entries.length + 1,
                        itemBuilder: (context, index) {
                          if (index == entries.length) {
                            return const SizedBox(height: 120);
                          }
                          final entry = entries[index];
                          return JournalEntryCard(
                            entry: entry,
                            onDelete: () async {
                              await ref.read(journalRepositoryProvider).deleteEntry(entry.id);
                              ref.read(journalFeedProvider.notifier).refresh();
                            },
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          Positioned(
            bottom: 96,
            right: 20,
            child: NeuButton(
              onTap: () => Navigator.of(context).pushNamed('/journal/new'),
              size: 56,
              color: NeuColors.primary,
              child: const Center(
                child: Icon(Icons.add, color: NeuColors.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, WidgetRef ref, AsyncValue streakAsync) {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 12,
        left: 20,
        right: 20,
        bottom: 16,
      ),
      child: Row(
        children: [
          NeuCard(
            borderRadius: 9999,
            padding: const EdgeInsets.all(8),
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              child: const Icon(Icons.person, color: NeuColors.onSurfaceVariant, size: 20),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Twofold',
            style: AppTextStyles.display.copyWith(color: NeuColors.onSurface),
          ),
          const Spacer(),
          NeuButton(
            onTap: () {
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                isScrollControlled: true,
                builder: (_) => const FilterJournalSheet(),
              );
            },
            size: 40,
            child: const Center(
              child: Icon(Icons.tune, color: NeuColors.onSurfaceVariant, size: 20),
            ),
          ),
          const SizedBox(width: 12),
          streakAsync.when(
            loading: () => const SizedBox(width: 48, height: 28),
            error: (_, __) => const SizedBox.shrink(),
            data: (streak) => StreakBanner(streak: streak),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Verify no analysis errors**

```bash
flutter analyze lib/features/journal/presentation/journal_feed_screen.dart 2>&1 | tail -10
```

Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/journal/presentation/journal_feed_screen.dart
git commit -m "feat(client): rewire journal feed screen to real data"
```

---

### Task 14: Client New Entry Screen (Rewired)

**Files:**
- Rewrite: `lib/features/journal/presentation/new_entry_screen.dart`

**Interfaces:**
- Consumes: `journalRepositoryProvider`, `journalFeedProvider`, `JournalFilter`, image_picker, cloudinary_public
- Produces: `NewEntryScreen` widget — navigated to from feed FAB

- [ ] **Step 1: Add image_picker + cloudinary_public dependencies**

Add to `pubspec.yaml` under `dependencies:`:

```yaml
  image_picker: ^1.1.2
  cloudinary_public: ^0.23.1
```

Run:

```bash
flutter pub get
```

- [ ] **Step 2: Rewrite compose screen**

Replace `lib/features/journal/presentation/new_entry_screen.dart`:

```dart
import 'dart:io';

import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../data/journal_providers.dart';

class NewEntryScreen extends ConsumerStatefulWidget {
  const NewEntryScreen({super.key});

  @override
  ConsumerState<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends ConsumerState<NewEntryScreen> {
  final _textController = TextEditingController();
  String? _selectedMood;
  final List<String> _attachedImageUrls = [];
  String? _voiceUrl;
  bool _isPosting = false;

  static const _moods = [
    ('happy', 'Happy', Icons.favorite),
    ('calm', 'Calm', Icons.sentiment_satisfied),
    ('grateful', 'Grateful', Icons.volunteer_activism),
    ('excited', 'Excited', Icons.bolt),
    ('reflective', 'Reflective', Icons.nightlight),
  ];

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null) return;

    setState(() => _isPosting = true);
    try {
      final repo = ref.read(journalRepositoryProvider);
      final signData = await repo.getMediaSign();
      final cloudinary = CloudinaryPublic(
        signData['cloud_name'] as String,
        signData['api_key'] as String,
        cloud: true,
      );
      final result = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(picked.path, resourceType: CloudinaryResourceType.Image),
      );
      setState(() => _attachedImageUrls.add(result.secureUrl));
    } finally {
      setState(() => _isPosting = false);
    }
  }

  Future<void> _post() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isPosting = true);
    try {
      final repo = ref.read(journalRepositoryProvider);
      final entry = await repo.createEntry(
        text: text,
        mood: _selectedMood,
        voiceUrl: _voiceUrl,
        imageUrls: _attachedImageUrls.isNotEmpty ? _attachedImageUrls : null,
      );
      ref.read(journalFeedProvider.notifier).prependEntry(entry);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Today',
                    style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Evening Reflection',
                    style: AppTextStyles.headlineLgMobile.copyWith(color: NeuColors.onSurface),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NeuWell(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildMoodChips(),
                      const SizedBox(height: 12),
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
                          decoration: InputDecoration(
                            hintText: "What's on your mind tonight?",
                            hintStyle: AppTextStyles.bodyLg.copyWith(
                              color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_attachedImageUrls.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 80,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _attachedImageUrls.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              return Stack(
                                children: [
                                  NeuCard(
                                    borderRadius: 12,
                                    padding: EdgeInsets.zero,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.network(
                                        _attachedImageUrls[index],
                                        width: 80,
                                        height: 80,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: GestureDetector(
                                      onTap: () => setState(() => _attachedImageUrls.removeAt(index)),
                                      child: Container(
                                        decoration: const BoxDecoration(
                                          color: Colors.black54,
                                          shape: BoxShape.circle,
                                        ),
                                        padding: const EdgeInsets.all(2),
                                        child: const Icon(Icons.close, size: 14, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  NeuButton(
                    onTap: _isPosting ? null : () {},
                    size: 44,
                    child: const Center(
                      child: Icon(Icons.mic, color: NeuColors.onSurfaceVariant, size: 20),
                    ),
                  ),
                  const SizedBox(width: 8),
                  NeuButton(
                    onTap: _isPosting ? null : _pickImage,
                    size: 44,
                    child: const Center(
                      child: Icon(Icons.image, color: NeuColors.onSurfaceVariant, size: 20),
                    ),
                  ),
                  const SizedBox(width: 8),
                  NeuButton(
                    onTap: _isPosting ? null : () {},
                    size: 44,
                    child: const Center(
                      child: Icon(Icons.add_reaction, color: NeuColors.onSurfaceVariant, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildMoodChips() {
    return Align(
      alignment: Alignment.topRight,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: _moods.map((m) {
          final active = _selectedMood == m.$1;
          return GestureDetector(
            onTap: () => setState(() => _selectedMood = active ? null : m.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: active
                    ? NeuColors.primaryContainer.withValues(alpha: 0.3)
                    : NeuColors.surfaceContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(
                  color: active ? NeuColors.primary : NeuColors.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(m.$3, size: 14, color: active ? NeuColors.primary : NeuColors.tertiary),
                  const SizedBox(width: 4),
                  Text(
                    m.$2.toUpperCase(),
                    style: AppTextStyles.labelCaps.copyWith(
                      color: NeuColors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          NeuButton(
            onTap: () => Navigator.of(context).pop(),
            size: 40,
            child: const Center(
              child: Icon(Icons.close, color: NeuColors.onSurface),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Twofold',
            style: AppTextStyles.headlineSm.copyWith(color: NeuColors.primary),
          ),
          const Spacer(),
          NeuPillButton(
            onTap: _isPosting ? null : _post,
            active: !_isPosting && _textController.text.trim().isNotEmpty,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isPosting)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: NeuColors.onPrimaryContainer),
                  )
                else ...[
                  Text(
                    'Post',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.send, size: 16, color: NeuColors.onPrimaryContainer),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 3: Verify no analysis errors**

```bash
flutter analyze lib/features/journal/presentation/new_entry_screen.dart 2>&1 | tail -10
```

Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/journal/presentation/new_entry_screen.dart pubspec.yaml pubspec.lock
git commit -m "feat(client): rewire compose screen with text + mood + Cloudinary image upload"
```

---

### Task 15: Client Filter Sheet (Rewired)

**Files:**
- Rewrite: `lib/features/journal/presentation/filter_journal_sheet.dart`

**Interfaces:**
- Consumes: `journalFilterProvider`, `journalFeedProvider`, `JournalFilter`
- Produces: `FilterJournalSheet` widget — opened from feed top bar

- [ ] **Step 1: Rewrite filter sheet**

Replace `lib/features/journal/presentation/filter_journal_sheet.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../data/journal_providers.dart';
import '../domain/journal_entry.dart';

class FilterJournalSheet extends ConsumerStatefulWidget {
  const FilterJournalSheet({super.key});

  @override
  ConsumerState<FilterJournalSheet> createState() => _FilterJournalSheetState();
}

class _FilterJournalSheetState extends ConsumerState<FilterJournalSheet> {
  int _selectedSegment = 0;
  DateTime? _selectedDay;
  int? _selectedTimeSlot;
  int? _selectedMonth;

  static const _segments = ['Day', 'Time', 'Month'];
  static const _timeSlots = [
    ('Morning', Icons.wb_sunny),
    ('Afternoon', Icons.wb_cloudy),
    ('Evening', Icons.nightlight),
  ];
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  void _applyFilter() {
    DateTime? from;
    DateTime? to;
    final now = DateTime.now();

    if (_selectedSegment == 0 && _selectedDay != null) {
      from = DateTime(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day);
      to = from.add(const Duration(days: 1)).subtract(const Duration(seconds: 1));
    } else if (_selectedSegment == 1 && _selectedTimeSlot != null) {
      final today = DateTime(now.year, now.month, now.day);
      switch (_selectedTimeSlot!) {
        case 0:
          from = today.add(const Duration(hours: 6));
          to = today.add(const Duration(hours: 12));
        case 1:
          from = today.add(const Duration(hours: 12));
          to = today.add(const Duration(hours: 18));
        case 2:
          from = today.add(const Duration(hours: 18));
          to = today.add(const Duration(days: 1));
      }
    } else if (_selectedSegment == 2 && _selectedMonth != null) {
      from = DateTime(now.year, _selectedMonth! + 1, 1);
      to = DateTime(now.year, _selectedMonth! + 2, 1).subtract(const Duration(seconds: 1));
    }

    ref.read(journalFeedProvider.notifier).applyFilter(JournalFilter(from: from, to: to));
    Navigator.of(context).pop();
  }

  void _clearFilter() {
    setState(() {
      _selectedDay = null;
      _selectedTimeSlot = null;
      _selectedMonth = null;
    });
    ref.read(journalFeedProvider.notifier).applyFilter(const JournalFilter());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ColorFilter.mode(
          NeuColors.surfaceDim.withValues(alpha: 0.05),
          BlendMode.srcOver,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: NeuColors.surfaceDim.withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 48,
                  height: 6,
                  decoration: BoxDecoration(
                    color: NeuColors.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
                const SizedBox(height: 16),
                _buildHeader(),
                const SizedBox(height: 20),
                _buildSegmentedControl(),
                const SizedBox(height: 24),
                if (_selectedSegment == 0) _buildDaySection(),
                if (_selectedSegment == 1) _buildTimeSection(),
                if (_selectedSegment == 2) _buildMonthSection(),
                SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        GestureDetector(
          onTap: _clearFilter,
          child: Text(
            'Clear',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              'Filter Journal',
              style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
            ),
          ),
        ),
        GestureDetector(
          onTap: _applyFilter,
          child: Text(
            'Apply',
            style: AppTextStyles.bodyMd.copyWith(
              color: NeuColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSegmentedControl() {
    return NeuWell(
      borderRadius: 9999,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: List.generate(3, (i) {
          final active = _selectedSegment == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedSegment = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: active ? NeuColors.primaryContainer.withValues(alpha: 0.2) : Colors.transparent,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Center(
                  child: Text(
                    _segments[i],
                    style: AppTextStyles.bodyMd.copyWith(
                      color: active ? NeuColors.primary : NeuColors.onSurfaceVariant,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildDaySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select a Day',
          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 360,
          child: CalendarDatePicker(
            initialDate: _selectedDay ?? DateTime.now(),
            firstDate: DateTime(2020),
            lastDate: DateTime.now(),
            onDateChanged: (date) => setState(() => _selectedDay = date),
            selectableDayPredicate: (day) => true,
          ),
        ),
      ],
    );
  }

  Widget _buildTimeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Time of Day',
          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        ),
        const SizedBox(height: 16),
        Row(
          children: List.generate(3, (i) {
            final active = _selectedTimeSlot == i;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i < 2 ? 12 : 0),
                child: NeuCard(
                  borderRadius: 16,
                  padding: const EdgeInsets.all(16),
                  onTap: () => setState(() => _selectedTimeSlot = active ? null : i),
                  child: Column(
                    children: [
                      Icon(
                        _timeSlots[i].$2,
                        color: active ? NeuColors.primary : NeuColors.onSurfaceVariant,
                        size: 24,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _timeSlots[i].$1,
                        style: AppTextStyles.bodyMd.copyWith(
                          color: active ? NeuColors.primary : NeuColors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildMonthSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Month',
          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(12, (i) {
            final active = _selectedMonth == i;
            return GestureDetector(
              onTap: () => setState(() => _selectedMonth = active ? null : i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: (MediaQuery.of(context).size.width - 68) / 3,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: active
                      ? NeuColors.primary.withValues(alpha: 0.1)
                      : NeuColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: active ? Border.all(color: NeuColors.primary) : null,
                ),
                child: Center(
                  child: Text(
                    _months[i],
                    style: AppTextStyles.bodyMd.copyWith(
                      color: active ? NeuColors.primary : NeuColors.onSurface,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
```

- [ ] **Step 2: Verify no analysis errors**

```bash
flutter analyze lib/features/journal/presentation/filter_journal_sheet.dart 2>&1 | tail -5
```

Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/journal/presentation/filter_journal_sheet.dart
git commit -m "feat(client): rewire filter sheet with server-side from/to"
```

---

### Task 16: Full Verification

**Files:** None (verification only)

- [ ] **Step 1: Run server tests**

```bash
cd server && python -m pytest tests/ -v
```

Expected: All PASS

- [ ] **Step 2: Run Flutter analysis**

```bash
flutter analyze
```

Expected: No errors

- [ ] **Step 3: Run Flutter tests**

```bash
flutter test
```

Expected: All PASS (or no tests to run)

- [ ] **Step 4: Manual smoke test — start server**

```bash
cd server && python -m uvicorn main:app --host 0.0.0.0 --port 8080
```

Verify: server starts, migration runs, no errors in logs.

- [ ] **Step 5: Commit any remaining changes**

```bash
git add -A && git status
```

Only commit if there are unstaged changes from fixing analysis errors.
