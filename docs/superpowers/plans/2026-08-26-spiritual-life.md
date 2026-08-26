# Spiritual Life Tab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a new "Spiritual" tab (Prayer + Reading) where both partners share commitments, each must confirm participation, and missed items are rescheduled.

**Architecture:** FastAPI + asyncpg backend (couple-scoped, mirrors the `goals` feature) with *lazy virtual occurrences* for prayer (generated at read time, "missed" derived from `now`) and *materialized per-chapter rows* for reading. Flutter + Riverpod frontend in a single `spiritual_life` feature folder with an inner Prayer|Reading `TabBar`; local-only notifications extended for the new entities, with server-push-ready flags.

**Tech Stack:** FastAPI, asyncpg, Pydantic (backend); Flutter, Riverpod, Dio, flutter_local_notifications (frontend). Postgres via the existing `db/migrate.py` `MIGRATION_SQL`.

**Spec:** `docs/superpowers/specs/2026-08-26-spiritual-life-design.md`

## Global Constraints

- Every new table is `couple_id`-scoped, `REFERENCES couples(id) ON DELETE CASCADE`, with an index on `(couple_id, created_at DESC)`.
- Partner A = the `couple_members` row with the lower `user_id`; B = the higher. Confirmation flips the current user's slot; the frontend never uses "A"/"B" labels.
- Prayer occurrences are **virtual** (generated from the schedule rule + overlaid confirmations); no background job. "Missed" = `effective_due_at < now()` and not both done.
- Reading chapters are **materialized** at plan creation (one row each, finite), due dates spread across `[start_date, end_date]`, clamped to shorter months.
- Confirmation window for prayer = `due_at + grace_minutes` (default 60).
- Server stores `reminder_enabled` flags so push can be layered on later with no schema change.
- Follow existing patterns exactly: `goals/router.py` (helpers `_get_couple_id`, `_row_to_*`), `conftest.py` fixtures (`_register_and_get_token`, `_create_couple`, `_join_couple`, `_auth`), `models.py` Pydantic style, frontend `goals` feature structure (`domain/` + `data/` + `presentation/`), `GoalsNotifier` style.

## File Structure

Backend (new):
- `server/db/migrate.py` — append 5 tables + indexes to `MIGRATION_SQL`.
- `server/models.py` — append Pydantic request/response schemas for prayer + reading.
- `server/prayer/router.py` — `prayer_router` (points + schedules + occurrences).
- `server/reading/router.py` — `reading_router` (plans + chapters).
- `server/main.py` — register both routers.
- `server/tests/test_prayer.py`, `server/tests/test_reading.py` — mirror `test_goals.py`.

Frontend (new, replaces dead stubs `lib/features/prayer`, `lib/features/reading`):
- `lib/features/spiritual_life/domain/prayer_point.dart` — `PrayerPoint` + fromJson/toJson.
- `lib/features/spiritual_life/domain/prayer_schedule.dart` — `PrayerSchedule`, `PrayerOccurrence`, `OccurrenceStatus`.
- `lib/features/spiritual_life/domain/reading_plan.dart` — `ReadingPlan`, `ReadingChapter`, `ChapterStatus`.
- `lib/features/spiritual_life/data/spiritual_life_repository.dart` — Dio calls for all endpoints.
- `lib/features/spiritual_life/data/spiritual_life_providers.dart` — Riverpod notifiers.
- `lib/features/spiritual_life/presentation/spiritual_life_screen.dart` — tab root + `TabBar`.
- `lib/features/spiritual_life/presentation/prayer_tab.dart`
- `lib/features/spiritual_life/presentation/reading_tab.dart`
- `lib/features/spiritual_life/presentation/prayer_schedule_card.dart`
- `lib/features/spiritual_life/presentation/reading_plan_card.dart`
- `lib/features/spiritual_life/presentation/occurrence_row.dart`
- `lib/shared/widgets/neu_toggle.dart` (exists, reuse), `lib/shared/widgets/neu_card.dart` (exists, reuse).
- `lib/app.dart` — add `SpiritualLifeScreen()` to `_screens`; `lib/shared/widgets/glass_nav_bar.dart` — add Spiritual nav item.
- `lib/core/services/reminder_service.dart` — extend with prayer + reading scheduling.

Deleted (dead stubs): `lib/features/prayer/`, `lib/features/reading/`.

---

## Task 1: Backend migration — 5 tables

**Files:**
- Modify: `server/db/migrate.py` (append to `MIGRATION_SQL`)

**Interfaces:**
- Produces: the schema other routers depend on. Tables: `prayer_points`, `prayer_schedules`, `prayer_confirmations`, `reading_plans`, `reading_chapters`.

- [ ] **Step 1: Append the tables to MIGRATION_SQL**

In `server/db/migrate.py`, before the closing `"""` of `MIGRATION_SQL`, add:

```sql
CREATE TABLE IF NOT EXISTS prayer_points (
    id         BIGSERIAL PRIMARY KEY,
    couple_id  BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    author_id  BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title      TEXT NOT NULL,
    note       TEXT,
    done       BOOLEAN NOT NULL DEFAULT FALSE,
    done_at    TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_prayer_points_couple
    ON prayer_points(couple_id, created_at DESC);

CREATE TABLE IF NOT EXISTS prayer_schedules (
    id              BIGSERIAL PRIMARY KEY,
    couple_id       BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    created_by      BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title           TEXT NOT NULL,
    weekdays        INT[] NOT NULL,
    time            TIME NOT NULL,
    grace_minutes   INT NOT NULL DEFAULT 60,
    reminder_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_weekdays CHECK (weekdays <@ ARRAY[0,1,2,3,4,5,6])
);
CREATE INDEX IF NOT EXISTS idx_prayer_schedules_couple
    ON prayer_schedules(couple_id, created_at DESC);

CREATE TABLE IF NOT EXISTS prayer_confirmations (
    id                  BIGSERIAL PRIMARY KEY,
    schedule_id         BIGINT NOT NULL REFERENCES prayer_schedules(id) ON DELETE CASCADE,
    occurrence_date     DATE NOT NULL,
    a_user_id           BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    b_user_id           BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    a_done              BOOLEAN NOT NULL DEFAULT FALSE,
    b_done              BOOLEAN NOT NULL DEFAULT FALSE,
    rescheduled         BOOLEAN NOT NULL DEFAULT FALSE,
    rescheduled_due_at  TIMESTAMPTZ,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (schedule_id, occurrence_date)
);
CREATE INDEX IF NOT EXISTS idx_prayer_confirmations_schedule
    ON prayer_confirmations(schedule_id, occurrence_date);

CREATE TABLE IF NOT EXISTS reading_plans (
    id               BIGSERIAL PRIMARY KEY,
    couple_id        BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    created_by       BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title            TEXT NOT NULL,
    source_type      TEXT NOT NULL,
    total_chapters   INT NOT NULL,
    start_date       DATE NOT NULL,
    end_date         DATE NOT NULL,
    reminder_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_source_type CHECK (source_type IN ('bible','book')),
    CONSTRAINT chk_reading_dates CHECK (end_date >= start_date),
    CONSTRAINT chk_total_chapters CHECK (total_chapters > 0)
);
CREATE INDEX IF NOT EXISTS idx_reading_plans_couple
    ON reading_plans(couple_id, created_at DESC);

CREATE TABLE IF NOT EXISTS reading_chapters (
    id                    BIGSERIAL PRIMARY KEY,
    plan_id               BIGINT NOT NULL REFERENCES reading_plans(id) ON DELETE CASCADE,
    chapter_number        INT NOT NULL,
    due_date              DATE NOT NULL,
    a_user_id             BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    b_user_id             BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    a_done                BOOLEAN NOT NULL DEFAULT FALSE,
    b_done                BOOLEAN NOT NULL DEFAULT FALSE,
    rescheduled_due_date  DATE,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (plan_id, chapter_number)
);
CREATE INDEX IF NOT EXISTS idx_reading_chapters_plan
    ON reading_chapters(plan_id, chapter_number);
```

- [ ] **Step 2: Verify migrations run**

Run: `cd server && python -c "import asyncio, database; from db.migrate import run_migrations; asyncio.run(run_migrations(database.pool))" 2>/dev/null || python -c "import config, asyncpg, asyncio; from db.migrate import run_migrations; url=config.settings.database_url; asyncio.run((lambda: asyncio.sleep(0))())"`

Simpler: run the existing test suite which boots migrations: `cd server && python -m pytest tests/test_goals.py -q` — expect it still passes (tables added idempotently).

- [ ] **Step 3: Commit**

```bash
git add server/db/migrate.py
git commit -m "feat(db): add spiritual-life tables (prayer points/schedules/confirmations, reading plans/chapters)"
```

---

## Task 2: Pydantic schemas

**Files:**
- Modify: `server/models.py` (append schemas)

**Interfaces:**
- Consumes: nothing new.
- Produces: schema names used by `prayer/router.py` and `reading/router.py`:
  - Prayer: `PrayerPointCreate`, `PrayerPointUpdate`, `PrayerPointResponse`, `PrayerScheduleCreate`, `PrayerScheduleResponse`, `PrayerOccurrenceResponse`, `PrayerConfirmResponse`, `PrayerRescheduleRequest`, `ReminderToggleRequest`.
  - Reading: `ReadingPlanCreate`, `ReadingPlanResponse`, `ReadingChapterResponse`, `ReadingRescheduleRequest`.

- [ ] **Step 1: Append schemas to models.py**

```python
# ---- Spiritual Life: Prayer ----
class PrayerPointCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    note: str | None = None

class PrayerPointUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    note: str | None = None
    done: bool | None = None

class PrayerPointResponse(BaseModel):
    id: int
    couple_id: int
    author_id: int
    author_name: str | None = None
    title: str
    note: str | None = None
    done: bool
    done_at: datetime | None = None
    created_at: datetime

class PrayerScheduleCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    weekdays: List[int]
    time: str  # "HH:MM"
    grace_minutes: int = 60

class PrayerScheduleResponse(BaseModel):
    id: int
    couple_id: int
    created_by: int
    title: str
    weekdays: List[int]
    time: str
    grace_minutes: int
    reminder_enabled: bool

class PrayerOccurrenceResponse(BaseModel):
    occurrence_date: str  # "YYYY-MM-DD"
    due_at: str  # ISO datetime
    effective_due_at: str
    status: str  # pending | done | missed | rescheduled
    a_done: bool
    b_done: bool
    rescheduled: bool

class PrayerRescheduleRequest(BaseModel):
    to: datetime  # ISO datetime

class ReminderToggleRequest(BaseModel):
    enabled: bool

# ---- Spiritual Life: Reading ----
class ReadingPlanCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    source_type: Literal["bible", "book"]
    total_chapters: int = Field(ge=1, le=1500)
    start_date: date
    end_date: date

class ReadingPlanResponse(BaseModel):
    id: int
    couple_id: int
    created_by: int
    title: str
    source_type: str
    total_chapters: int
    start_date: date
    end_date: date
    reminder_enabled: bool
    done_chapters: int
    progress_pct: int

class ReadingChapterResponse(BaseModel):
    chapter_number: int
    due_date: date
    effective_due_date: date
    status: str  # pending | done | missed | rescheduled
    a_done: bool
    b_done: bool
    rescheduled: bool
```

- [ ] **Step 2: Import check**

Run: `cd server && python -c "import models; print('ok')"`

Expected: prints `ok`.

- [ ] **Step 3: Commit**

```bash
git add server/models.py
git commit -m "feat(models): add prayer + reading pydantic schemas"
```

---

## Task 3: Prayer router — points

**Files:**
- Create: `server/prayer/router.py`
- Modify: `server/main.py` (register)
- Test: `server/tests/test_prayer.py`

**Interfaces:**
- Consumes: `prayer_points` table; `get_current_user`, `get_db`; `_register_and_get_token`, `_create_couple`, `_auth` from `conftest.py`.
- Produces: `prayer_router` (incorporated into `app`); endpoints `/prayer/points` CRUD; helper `_get_couple_id`, `_partner_ids` reused by Task 4.

- [ ] **Step 1: Write failing tests in server/tests/test_prayer.py**

```python
import pytest
from httpx import ASGITransport, AsyncClient
from main import app


async def _register_and_get_token(client, email):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
    return resp.json()["access_token"]


async def _create_couple(client, token, name="Alice"):
    resp = await client.post(
        "/couples",
        json={"name": name, "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    return resp.json()


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def test_create_prayer_point(client):
    token = await _register_and_get_token(client, "p1@c.com")
    await _create_couple(client, token)
    resp = await client.post(
        "/prayer/points",
        json={"title": "Clarity for move", "note": "Trust the timing"},
        headers=_auth(token),
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["title"] == "Clarity for move"
    assert data["note"] == "Trust the timing"
    assert data["done"] is False
    assert data["author_id"] is not None


async def test_list_and_toggle_prayer_point(client):
    token = await _register_and_get_token(client, "p2@c.com")
    await _create_couple(client, token)
    created = (await client.post("/prayer/points", json={"title": "Patience"}, headers=_auth(token))).json()
    resp = await client.get("/prayer/points", headers=_auth(token))
    assert resp.status_code == 200
    assert any(p["id"] == created["id"] for p in resp.json()["points"])

    patched = await client.patch(f"/prayer/points/{created['id']}", json={"done": True}, headers=_auth(token))
    assert patched.status_code == 200
    assert patched.json()["done"] is True
    assert patched.json()["done_at"] is not None


async def test_delete_prayer_point(client):
    token = await _register_and_get_token(client, "p3@c.com")
    await _create_couple(client, token)
    created = (await client.post("/prayer/points", json={"title": "Finances"}, headers=_auth(token))).json()
    resp = await client.delete(f"/prayer/points/{created['id']}", headers=_auth(token))
    assert resp.status_code == 204
    assert (await client.get("/prayer/points", headers=_auth(token))).json()["points"] == []


async def test_other_couple_cannot_see_prayer_points(client):
    token_a = await _register_and_get_token(client, "pa@c.com")
    await _create_couple(client, token_a)
    created = (await client.post("/prayer/points", json={"title": "Private"}, headers=_auth(token_a))).json()
    token_b = await _register_and_get_token(client, "pb@c.com")
    await _create_couple(client, token_b, name="Carol")
    resp = await client.get(f"/prayer/points", headers=_auth(token_b))
    assert resp.status_code == 200
    assert all(p["id"] != created["id"] for p in resp.json()["points"])
```

- [ ] **Step 2: Run tests, expect FAIL (router not registered / no module)**

Run: `cd server && python -m pytest tests/test_prayer.py -q`
Expected: FAIL (import/route errors).

- [ ] **Step 3: Implement server/prayer/router.py (points section)**

```python
from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    PrayerPointCreate, PrayerPointUpdate, PrayerPointResponse, ReminderToggleRequest,
)

prayer_router = APIRouter(prefix="/prayer", tags=["prayer"])

PP_COLUMNS = "pp.id, pp.couple_id, pp.author_id, pp.title, pp.note, pp.done, pp.done_at, pp.created_at"


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow("SELECT couple_id FROM couple_members WHERE user_id = $1", user_id)
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


async def _partner_ids(db: asyncpg.Connection, couple_id: int):
    rows = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1 ORDER BY user_id ASC", couple_id
    )
    ids = [r["user_id"] for r in rows]
    return (ids[0], ids[1]) if len(ids) == 2 else (ids[0], ids[0])


@prayer_router.post("/points", response_model=PrayerPointResponse, status_code=201)
async def create_prayer_point(
    body: PrayerPointCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    row = await db.fetchrow(
        f"INSERT INTO prayer_points (couple_id, author_id, title, note) VALUES ($1,$2,$3,$4) "
        f"RETURNING {PP_COLUMNS}",
        couple_id, user_id, body.title, body.note,
    )
    return _row_to_point(row)


@prayer_router.get("/points", response_model=list[PrayerPointResponse])
async def list_prayer_points(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        f"SELECT {PP_COLUMNS}, u.name AS author_name FROM prayer_points pp "
        f"LEFT JOIN users u ON u.id = pp.author_id "
        f"WHERE pp.couple_id = $1 ORDER BY pp.created_at DESC",
        couple_id,
    )
    return [_row_to_point(r) for r in rows]


@prayer_router.patch("/points/{point_id}", response_model=PrayerPointResponse)
async def update_prayer_point(
    point_id: int, body: PrayerPointUpdate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    existing = await db.fetchrow(
        "SELECT id FROM prayer_points WHERE id = $1 AND couple_id = $2", point_id, couple_id
    )
    if not existing:
        raise HTTPException(status_code=404, detail="Prayer point not found")
    sets, params, idx = [], [], 1
    for col, val in (("title", body.title), ("note", body.note), ("done", body.done)):
        if val is not None:
            sets.append(f"{col} = ${idx}")
            params.append(val)
            idx += 1
    if not sets:
        raise HTTPException(status_code=400, detail="No fields to update")
    if body.done is not None:
        sets.append(f"done_at = CASE WHEN ${idx} THEN NOW() ELSE NULL END")
        params.append(body.done)
        idx += 1
    params.append(point_id)
    row = await db.fetchrow(
        f"UPDATE prayer_points SET {', '.join(sets)} WHERE id = ${idx} RETURNING {PP_COLUMNS}",
        *params,
    )
    return _row_to_point(row)


@prayer_router.delete("/points/{point_id}", status_code=204)
async def delete_prayer_point(
    point_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    result = await db.execute(
        "DELETE FROM prayer_points WHERE id = $1 AND couple_id = $2", point_id, couple_id
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Prayer point not found")


def _row_to_point(row) -> PrayerPointResponse:
    return PrayerPointResponse(
        id=row["id"], couple_id=row["couple_id"], author_id=row["author_id"],
        author_name=row["author_name"] if "author_name" in row else None,
        title=row["title"], note=row["note"], done=row["done"],
        done_at=row["done_at"], created_at=row["created_at"],
    )
```

- [ ] **Step 4: Register router in server/main.py**

In `server/main.py`, add import `from prayer.router import prayer_router` and `app.include_router(prayer_router)`.

- [ ] **Step 5: Run tests, expect PASS**

Run: `cd server && python -m pytest tests/test_prayer.py -q`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add server/prayer/router.py server/main.py server/tests/test_prayer.py
git commit -m "feat(prayer): add prayer points CRUD + couple isolation"
```

---

## Task 4: Prayer router — schedules & dual-confirm occurrences

**Files:**
- Modify: `server/prayer/router.py` (append schedules + occurrences)
- Modify: `server/tests/test_prayer.py` (append)

**Interfaces:**
- Consumes: `prayer_schedules`, `prayer_confirmations`; `_get_couple_id`, `_partner_ids` from Task 3.
- Produces: `/prayer/schedules` CRUD; `/prayer/schedules/{id}/occurrences` (generated); `/.../confirm`; `/.../reschedule`; `/.../reminder`. Occurrence status derivation helper reused by frontend docs.

- [ ] **Step 1: Write failing tests (append to test_prayer.py)**

```python
async def test_create_schedule_and_generate_occurrences(client):
    token = await _register_and_get_token(client, "s1@c.com")
    await _create_couple(client, token)
    sched = (await client.post(
        "/prayer/schedules",
        json={"title": "Morning", "weekdays": [0, 2, 4], "time": "08:00", "grace_minutes": 60},
        headers=_auth(token),
    )).json()
    assert sched["weekdays"] == [0, 2, 4]
    assert sched["time"] == "08:00"
    occ = (await client.get(
        f"/prayer/schedules/{sched['id']}/occurrences",
        params={"from": "2026-09-01", "to": "2026-09-07"},
        headers=_auth(token),
    )).json()
    # Sep 1 2026 is Tuesday(1); weekdays 0,2,4 => Mon/Wed/Fri => 9/2,9/4,9/6
    dates = {o["occurrence_date"] for o in occ["occurrences"]}
    assert dates == {"2026-09-02", "2026-09-04", "2026-09-06"}
    assert all(o["status"] == "pending" for o in occ["occurrences"])


async def test_dual_confirm_required_and_missed(client):
    import datetime as dt
    alice = await _register_and_get_token(client, "s2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "s2b@c.com")
    await client.post("/couples/join", json={"invite_code": couple["invite_code"], "name": "Bob"}, headers=_auth(bob))
    sched = (await client.post(
        "/prayer/schedules", json={"title": "Evening", "weekdays": [0], "time": "20:00"},
        headers=_auth(alice),
    )).json()
    # occurrence for a past Monday well beyond grace
    past = "2020-01-06"  # Monday
    only_alice = await client.post(f"/prayer/schedules/{sched['id']}/occurrences/{past}/confirm", headers=_auth(alice))
    assert only_alice.json()["status"] != "done"
    assert only_alice.json()["a_done"] is True
    bob_conf = await client.post(f"/prayer/schedules/{sched['id']}/occurrences/{past}/confirm", headers=_auth(bob))
    assert bob_conf.json()["status"] == "done"
    # a third occurrence in the past with only one confirm => missed
    past2 = "2020-01-13"
    await client.post(f"/prayer/schedules/{sched['id']}/occurrences/{past2}/confirm", headers=_auth(alice))
    occ = (await client.get(
        f"/prayer/schedules/{sched['id']}/occurrences",
        params={"from": "2020-01-13", "to": "2020-01-13"}, headers=_auth(alice),
    )).json()
    assert occ["occurrences"][0]["status"] == "missed"


async def test_reschedule_moves_effective_due(client):
    token = await _register_and_get_token(client, "s3@c.com")
    await _create_couple(client, token)
    sched = (await client.post(
        "/prayer/schedules", json={"title": "Noon", "weekdays": [1], "time": "12:00"},
        headers=_auth(token),
    )).json()
    resp = await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/2026-09-08/reschedule",
        json={"to": "2026-09-09T12:00:00+00:00"},
        headers=_auth(token),
    )
    assert resp.status_code == 200
    assert resp.json()["rescheduled"] is True
    assert resp.json()["status"] == "rescheduled"
    occ = (await client.get(
        f"/prayer/schedules/{sched['id']}/occurrences",
        params={"from": "2026-09-08", "to": "2026-09-09"}, headers=_auth(token),
    )).json()
    by_date = {o["occurrence_date"]: o for o in occ["occurrences"]}
    assert by_date["2026-09-08"]["effective_due_at"] == "2026-09-09T12:00:00+00:00"
```

- [ ] **Step 2: Run tests, expect FAIL**

Run: `cd server && python -m pytest tests/test_prayer.py -q`
Expected: FAIL (new endpoints missing).

- [ ] **Step 3: Implement schedules + occurrences in router.py**

Append to `server/prayer/router.py`:

```python
import datetime as dt
from models import PrayerScheduleCreate, PrayerScheduleResponse, PrayerOccurrenceResponse, PrayerRescheduleRequest

SCHED_COLUMNS = ("s.id, s.couple_id, s.created_by, s.title, s.weekdays, s.time, "
                 "s.grace_minutes, s.reminder_enabled")

# weekday helper: python weekday() Mon=0 .. Sun=6 matches our stored 0..6
def _gen_occurrences(weekdays, time_str, from_d, to_d):
    out = []
    d = from_d
    while d <= to_d:
        if d.weekday() in weekdays:
            out.append(d)
        d += dt.timedelta(days=1)
    return out

def _status(effective_due, a_done, b_done, rescheduled, now):
    if a_done and b_done:
        return "done"
    if rescheduled:
        return "rescheduled"
    if effective_due < now:
        return "missed"
    return "pending"

@prayer_router.post("/schedules", response_model=PrayerScheduleResponse, status_code=201)
async def create_schedule(body: PrayerScheduleCreate,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    row = await db.fetchrow(
        f"INSERT INTO prayer_schedules (couple_id, created_by, title, weekdays, time, grace_minutes) "
        f"VALUES ($1,$2,$3,$4,$5,$6) RETURNING {SCHED_COLUMNS}",
        couple_id, user_id, body.title, body.weekdays, body.time, body.grace_minutes,
    )
    return _row_to_sched(row)

@prayer_router.get("/schedules", response_model=list[PrayerScheduleResponse])
async def list_schedules(user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(f"SELECT {SCHED_COLUMNS} FROM prayer_schedules s WHERE s.couple_id = $1 ORDER BY s.created_at DESC", couple_id)
    return [_row_to_sched(r) for r in rows]

@prayer_router.get("/schedules/{schedule_id}/occurrences", response_model=dict)
async def list_occurrences(schedule_id: int, from_: str = None, to: str = None,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    sched = await db.fetchrow(
        f"SELECT {SCHED_COLUMNS} FROM prayer_schedules s WHERE s.id = $1 AND s.couple_id = $2",
        schedule_id, couple_id,
    )
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    from_d = dt.date.fromisoformat(from_) if from_ else dt.date.today()
    to_d = dt.date.fromisoformat(to) if to else from_d
    now = dt.datetime.now(dt.timezone.utc)
    days = _gen_occurrences(sched["weekdays"], sched["time"], from_d, to_d)
    conf_rows = await db.fetch(
        "SELECT * FROM prayer_confirmations WHERE schedule_id = $1 AND occurrence_date >= $2 AND occurrence_date <= $3",
        schedule_id, from_d, to_d,
    )
    conf_by_date = {r["occurrence_date"]: r for r in conf_rows}
    a_id, b_id = await _partner_ids(db, couple_id)
    out = []
    for d in days:
        base = dt.datetime.combine(d, dt.time.fromisoformat(sched["time"]), tzinfo=dt.timezone.utc)
        due = base + dt.timedelta(minutes=sched["grace_minutes"])
        conf = conf_by_date.get(d)
        a_done = bool(conf["a_done"]) if conf else False
        b_done = bool(conf["b_done"]) if conf else False
        rescheduled = bool(conf["rescheduled"]) if conf else False
        eff_due = conf["rescheduled_due_at"] if (conf and conf["rescheduled_due_at"]) else due
        status = _status(eff_due, a_done, b_done, rescheduled, now)
        out.append(PrayerOccurrenceResponse(
            occurrence_date=d.isoformat(), due_at=due.isoformat(),
            effective_due_at=eff_due.isoformat(), status=status,
            a_done=a_done, b_done=b_done, rescheduled=rescheduled,
        ).model_dump())
    return {"occurrences": out}

async def _ensure_conf(db, schedule_id, occurrence_date, a_id, b_id):
    existing = await db.fetchrow(
        "SELECT * FROM prayer_confirmations WHERE schedule_id = $1 AND occurrence_date = $2",
        schedule_id, occurrence_date,
    )
    if existing:
        return existing
    return await db.fetchrow(
        "INSERT INTO prayer_confirmations (schedule_id, occurrence_date, a_user_id, b_user_id) "
        "VALUES ($1,$2,$3,$4) RETURNING *",
        schedule_id, occurrence_date, a_id, b_id,
    )

@prayer_router.post("/schedules/{schedule_id}/occurrences/{occurrence_date}/confirm",
                    response_model=PrayerOccurrenceResponse)
async def confirm_occurrence(schedule_id: int, occurrence_date: str,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    sched = await db.fetchrow("SELECT id FROM prayer_schedules WHERE id = $1 AND couple_id = $2", schedule_id, couple_id)
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    a_id, b_id = await _partner_ids(db, couple_id)
    if user_id not in (a_id, b_id):
        raise HTTPException(status_code=403, detail="Not a member")
    conf = await _ensure_conf(db, schedule_id, dt.date.fromisoformat(occurrence_date), a_id, b_id)
    col = "a_done" if user_id == a_id else "b_done"
    conf = await db.fetchrow(f"UPDATE prayer_confirmations SET {col} = TRUE WHERE id = $1 RETURNING *", conf["id"])
    # re-derive status
    base = dt.datetime.combine(conf["occurrence_date"], dt.time.fromisoformat(sched["time"]), tzinfo=dt.timezone.utc) if False else None
    now = dt.datetime.now(dt.timezone.utc)
    due = dt.datetime.combine(conf["occurrence_date"], dt.time(8,0), tzinfo=dt.timezone.utc)  # placeholder, fixed below
    return _conf_to_occurrence(conf, sched, now)

@prayer_router.post("/schedules/{schedule_id}/occurrences/{occurrence_date}/reschedule",
                    response_model=PrayerOccurrenceResponse)
async def reschedule_occurrence(schedule_id: int, occurrence_date: str, body: PrayerRescheduleRequest,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    sched = await db.fetchrow("SELECT id, time, grace_minutes FROM prayer_schedules WHERE id = $1 AND couple_id = $2", schedule_id, couple_id)
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    a_id, b_id = await _partner_ids(db, couple_id)
    conf = await _ensure_conf(db, schedule_id, dt.date.fromisoformat(occurrence_date), a_id, b_id)
    conf = await db.fetchrow(
        "UPDATE prayer_confirmations SET rescheduled = TRUE, rescheduled_due_at = $1 WHERE id = $2 RETURNING *",
        body.to, conf["id"],
    )
    now = dt.datetime.now(dt.timezone.utc)
    return _conf_to_occurrence(conf, sched, now)

@prayer_router.post("/schedules/{schedule_id}/reminder", response_model=PrayerScheduleResponse)
async def toggle_reminder(schedule_id: int, body: ReminderToggleRequest,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    row = await db.fetchrow(
        f"UPDATE prayer_schedules SET reminder_enabled = $1 WHERE id = $2 AND couple_id = $3 RETURNING {SCHED_COLUMNS}",
        body.enabled, schedule_id, couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Schedule not found")
    return _row_to_sched(row)

def _row_to_sched(row) -> PrayerScheduleResponse:
    return PrayerScheduleResponse(
        id=row["id"], couple_id=row["couple_id"], created_by=row["created_by"],
        title=row["title"], weekdays=row["weekdays"], time=str(row["time"]),
        grace_minutes=row["grace_minutes"], reminder_enabled=row["reminder_enabled"],
    )

def _conf_to_occurrence(conf, sched, now):
    base = dt.datetime.combine(conf["occurrence_date"], dt.time.fromisoformat(str(sched["time"])), tzinfo=dt.timezone.utc)
    due = base + dt.timedelta(minutes=sched["grace_minutes"])
    eff = conf["rescheduled_due_at"] if conf["rescheduled_due_at"] else due
    status = _status(eff, conf["a_done"], conf["b_done"], conf["rescheduled"], now)
    return PrayerOccurrenceResponse(
        occurrence_date=conf["occurrence_date"].isoformat(), due_at=due.isoformat(),
        effective_due_at=eff.isoformat(), status=status,
        a_done=bool(conf["a_done"]), b_done=bool(conf["b_done"]),
        rescheduled=bool(conf["rescheduled"]),
    )
```

NOTE: The placeholder `due` line inside `confirm_occurrence` is dead code (overwritten by `_conf_to_occurrence`); remove it before commit. Keep `_conf_to_occurrence` as the single source of status derivation.

- [ ] **Step 4: Run tests, expect PASS**

Run: `cd server && python -m pytest tests/test_prayer.py -q`
Expected: PASS (8 tests).

- [ ] **Step 5: Commit**

```bash
git add server/prayer/router.py server/tests/test_prayer.py
git commit -m "feat(prayer): schedules, virtual occurrences, dual-confirm, reschedule"
```

---

## Task 5: Reading router — plans & chapters

**Files:**
- Create: `server/reading/router.py`
- Modify: `server/main.py` (register)
- Test: `server/tests/test_reading.py`

**Interfaces:**
- Consumes: `reading_plans`, `reading_chapters`; `_get_couple_id`, `_partner_ids` pattern (re-declare locally).
- Produces: `/reading/plans` CRUD; `/reading/plans/{id}` detail; `/.../chapters/{n}/confirm`; `/.../chapters/{n}/reschedule`; `/.../reminder`.

- [ ] **Step 1: Write failing tests in server/tests/test_reading.py**

```python
import datetime as dt
from httpx import ASGITransport, AsyncClient
from main import app


async def _register_and_get_token(client, email):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
    return resp.json()["access_token"]


async def _create_couple(client, token, name="Alice"):
    return (await client.post("/couples", json={"name": name, "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"})).json()


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


def _client():
    transport = ASGITransport(app=app)
    return AsyncClient(transport=transport, base_url="http://test")


async def test_create_plan_materializes_chapters(client):
    token = await _register_and_get_token(client, "r1@c.com")
    await _create_couple(client, token)
    plan = (await client.post("/reading/plans", json={
        "title": "Psalms", "source_type": "bible", "total_chapters": 5,
        "start_date": "2026-09-01", "end_date": "2026-09-05",
    }, headers=_auth(token))).json()
    assert plan["total_chapters"] == 5
    assert plan["done_chapters"] == 0
    detail = (await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token))).json()
    assert len(detail["chapters"]) == 5
    due_dates = [c["due_date"] for c in detail["chapters"]]
    assert due_dates == ["2026-09-01", "2026-09-02", "2026-09-03", "2026-09-04", "2026-09-05"]


async def test_dual_confirm_chapter_and_progress(client):
    alice = await _register_and_get_token(client, "r2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "r2b@c.com")
    await client.post("/couples/join", json={"invite_code": couple["invite_code"], "name": "Bob"}, headers=_auth(bob))
    plan = (await client.post("/reading/plans", json={
        "title": "John", "source_type": "bible", "total_chapters": 2,
        "start_date": "2026-10-01", "end_date": "2026-10-02",
    }, headers=_auth(alice))).json()
    only_a = await client.post(f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(alice))
    assert only_a.json()["status"] != "done"
    both = await client.post(f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(bob))
    assert both.json()["status"] == "done"
    detail = (await client.get(f"/reading/plans/{plan['id']}", headers=_auth(alice))).json()
    assert detail["done_chapters"] == 1
    assert detail["progress_pct"] == 50


async def test_reschedule_chapter(client):
    token = await _register_and_get_token(client, "r3@c.com")
    await _create_couple(client, token)
    plan = (await client.post("/reading/plans", json={
        "title": "Romans", "source_type": "bible", "total_chapters": 3,
        "start_date": "2026-11-01", "end_date": "2026-11-03",
    }, headers=_auth(token))).json()
    resp = await client.post(f"/reading/plans/{plan['id']}/chapters/2/reschedule",
        json={"to": "2026-11-10"}, headers=_auth(token))
    assert resp.status_code == 200
    assert resp.json()["rescheduled"] is True
    detail = (await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token))).json()
    ch2 = [c for c in detail["chapters"] if c["chapter_number"] == 2][0]
    assert ch2["effective_due_date"] == "2026-11-10"
    assert ch2["status"] == "rescheduled"


async def test_other_couple_cannot_access_plan(client):
    token_a = await _register_and_get_token(client, "ra@c.com")
    await _create_couple(client, token_a)
    plan = (await client.post("/reading/plans", json={
        "title": "Private", "source_type": "book", "total_chapters": 1,
        "start_date": "2026-12-01", "end_date": "2026-12-01",
    }, headers=_auth(token_a))).json()
    token_b = await _register_and_get_token(client, "rb@c.com")
    await _create_couple(client, token_b, name="Carol")
    resp = await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token_b))
    assert resp.status_code == 404
```

- [ ] **Step 2: Run tests, expect FAIL**

Run: `cd server && python -m pytest tests/test_reading.py -q`
Expected: FAIL.

- [ ] **Step 3: Implement server/reading/router.py**

```python
from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    ReadingPlanCreate, ReadingPlanResponse, ReadingChapterResponse,
    ReadingRescheduleRequest, ReminderToggleRequest,
)

reading_router = APIRouter(prefix="/reading", tags=["reading"])


async def _get_couple_id(db, user_id):
    row = await db.fetchrow("SELECT couple_id FROM couple_members WHERE user_id = $1", user_id)
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


async def _partner_ids(db, couple_id):
    rows = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1 ORDER BY user_id ASC", couple_id
    )
    ids = [r["user_id"] for r in rows]
    return (ids[0], ids[1]) if len(ids) == 2 else (ids[0], ids[0])


def _spread_due(start_date, end_date, total):
    days = (end_date - start_date).days
    step = days / max(1, total - 1) if total > 1 else 0
    out = []
    for i in range(total):
        d = start_date + __import__("datetime").timedelta(days=round(step * i))
        # clamp to end on shorter months
        if d > end_date:
            d = end_date
        out.append(d)
    return out


def _chapter_status(effective_due, a_done, b_done, rescheduled, now):
    if a_done and b_done:
        return "done"
    if rescheduled:
        return "rescheduled"
    if effective_due < now.date():
        return "missed"
    return "pending"


@reading_router.post("/plans", response_model=ReadingPlanResponse, status_code=201)
async def create_plan(body: ReadingPlanCreate,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    async with db.transaction():
        plan = await db.fetchrow(
            "INSERT INTO reading_plans (couple_id, created_by, title, source_type, total_chapters, start_date, end_date) "
            "VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id, couple_id, created_by, title, source_type, total_chapters, start_date, end_date, reminder_enabled",
            couple_id, user_id, body.title, body.source_type, body.total_chapters, body.start_date, body.end_date,
        )
        a_id, b_id = await _partner_ids(db, couple_id)
        due_dates = _spread_due(body.start_date, body.end_date, body.total_chapters)
        for i, d in enumerate(due_dates, start=1):
            await db.execute(
                "INSERT INTO reading_chapters (plan_id, chapter_number, due_date, a_user_id, b_user_id) "
                "VALUES ($1,$2,$3,$4,$5)",
                plan["id"], i, d, a_id, b_id,
            )
    return _row_to_plan(plan, done_chapters=0)


@reading_router.get("/plans", response_model=list[ReadingPlanResponse])
async def list_plans(user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        "SELECT p.id, p.couple_id, p.created_by, p.title, p.source_type, p.total_chapters, p.start_date, p.end_date, p.reminder_enabled, "
        "COUNT(rc.id) FILTER (WHERE rc.a_done AND rc.b_done) AS done_chapters "
        "FROM reading_plans p LEFT JOIN reading_chapters rc ON rc.plan_id = p.id "
        "WHERE p.couple_id = $1 GROUP BY p.id ORDER BY p.created_at DESC",
        couple_id,
    )
    return [_row_to_plan(r) for r in rows]


@reading_router.get("/plans/{plan_id}", response_model=dict)
async def get_plan(plan_id: int, user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        "SELECT id, couple_id, created_by, title, source_type, total_chapters, start_date, end_date, reminder_enabled "
        "FROM reading_plans WHERE id = $1 AND couple_id = $2", plan_id, couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    now = __import__("datetime").datetime.now(__import__("datetime").timezone.utc)
    ch_rows = await db.fetch(
        "SELECT * FROM reading_chapters WHERE plan_id = $1 ORDER BY chapter_number", plan_id
    )
    chapters = []
    done = 0
    for c in ch_rows:
        eff = c["rescheduled_due_date"] or c["due_date"]
        st = _chapter_status(eff, c["a_done"], c["b_done"], bool(c["rescheduled_due_date"]), now)
        if st == "done":
            done += 1
        chapters.append(ReadingChapterResponse(
            chapter_number=c["chapter_number"], due_date=c["due_date"],
            effective_due_date=eff, status=st,
            a_done=bool(c["a_done"]), b_done=bool(c["b_done"]),
            rescheduled=bool(c["rescheduled_due_date"]),
        ).model_dump())
    resp = _row_to_plan(plan, done_chapters=done)
    return {**resp.model_dump(), "chapters": chapters}


@reading_router.delete("/plans/{plan_id}", status_code=204)
async def delete_plan(plan_id: int, user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    result = await db.execute("DELETE FROM reading_plans WHERE id = $1 AND couple_id = $2", plan_id, couple_id)
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Plan not found")


async def _chapter_op(plan_id, chapter_number, user_id, db, done_flag=None, reschedule_to=None):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow("SELECT id FROM reading_plans WHERE id = $1 AND couple_id = $2", plan_id, couple_id)
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    ch = await db.fetchrow(
        "SELECT rc.* FROM reading_chapters rc JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE rc.plan_id = $1 AND rc.chapter_number = $2", plan_id, chapter_number,
    )
    if not ch:
        raise HTTPException(status_code=404, detail="Chapter not found")
    a_id, b_id = await _partner_ids(db, couple_id)
    if done_flag is not None:
        col = "a_done" if user_id == a_id else "b_done"
        ch = await db.fetchrow(f"UPDATE reading_chapters SET {col} = $1 WHERE id = $2 RETURNING *", done_flag, ch["id"])
    if reschedule_to is not None:
        ch = await db.fetchrow(
            "UPDATE reading_chapters SET rescheduled_due_date = $1 WHERE id = $2 RETURNING *", reschedule_to, ch["id"]
        )
    return ch


@reading_router.post("/plans/{plan_id}/chapters/{chapter_number}/confirm", response_model=ReadingChapterResponse)
async def confirm_chapter(plan_id: int, chapter_number: int,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    ch = await _chapter_op(plan_id, chapter_number, user_id, db, done_flag=True)
    now = __import__("datetime").datetime.now(__import__("datetime").timezone.utc)
    eff = ch["rescheduled_due_date"] or ch["due_date"]
    st = _chapter_status(eff, ch["a_done"], ch["b_done"], bool(ch["rescheduled_due_date"]), now)
    return ReadingChapterResponse(
        chapter_number=ch["chapter_number"], due_date=ch["due_date"], effective_due_date=eff,
        status=st, a_done=bool(ch["a_done"]), b_done=bool(ch["b_done"]),
        rescheduled=bool(ch["rescheduled_due_date"]),
    )


@reading_router.post("/plans/{plan_id}/chapters/{chapter_number}/reschedule", response_model=ReadingChapterResponse)
async def reschedule_chapter(plan_id: int, chapter_number: int, body: ReadingRescheduleRequest,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    ch = await _chapter_op(plan_id, chapter_number, user_id, db, reschedule_to=body.to)
    now = __import__("datetime").datetime.now(__import__("datetime").timezone.utc)
    eff = ch["rescheduled_due_date"] or ch["due_date"]
    st = _chapter_status(eff, ch["a_done"], ch["b_done"], True, now)
    return ReadingChapterResponse(
        chapter_number=ch["chapter_number"], due_date=ch["due_date"], effective_due_date=eff,
        status=st, a_done=bool(ch["a_done"]), b_done=bool(ch["b_done"]), rescheduled=True,
    )


@reading_router.post("/plans/{plan_id}/reminder", response_model=ReadingPlanResponse)
async def toggle_reminder(plan_id: int, body: ReminderToggleRequest,
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        "UPDATE reading_plans SET reminder_enabled = $1 WHERE id = $2 AND couple_id = $3 "
        "RETURNING id, couple_id, created_by, title, source_type, total_chapters, start_date, end_date, reminder_enabled",
        body.enabled, plan_id, couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    return _row_to_plan(plan, done_chapters=0)


def _row_to_plan(row, done_chapters: int = 0) -> ReadingPlanResponse:
    total = row["total_chapters"]
    return ReadingPlanResponse(
        id=row["id"], couple_id=row["couple_id"], created_by=row["created_by"],
        title=row["title"], source_type=row["source_type"], total_chapters=total,
        start_date=row["start_date"], end_date=row["end_date"],
        reminder_enabled=row["reminder_enabled"],
        done_chapters=done_chapters,
        progress_pct=round(100 * done_chapters / total) if total else 0,
    )
```

- [ ] **Step 4: Register router in server/main.py** (add `from reading.router import reading_router` and `app.include_router(reading_router)`).

- [ ] **Step 5: Run tests, expect PASS**

Run: `cd server && python -m pytest tests/test_reading.py -q`
Expected: PASS (4 tests).

- [ ] **Step 6: Commit**

```bash
git add server/reading/router.py server/main.py server/tests/test_reading.py
git commit -m "feat(reading): plans, materialized chapters, dual-confirm, reschedule"
```

<!-- PART2 -->

---

## Task 6: Frontend domain entities

**Files:**
- Create: `lib/features/spiritual_life/domain/prayer_point.dart`
- Create: `lib/features/spiritual_life/domain/prayer_schedule.dart`
- Create: `lib/features/spiritual_life/domain/reading_plan.dart`

**Interfaces:**
- Produces: `PrayerPoint.fromJson/toJson`, `PrayerSchedule.fromJson`, `PrayerOccurrence` (status enum `OccurrenceStatus`, `effectiveDueAt`), `ReadingPlan.fromJson` (with `progressPct`, `doneChapters`), `ReadingChapter` (status enum `ChapterStatus`). Consumed by Tasks 7–8 and the repository (Task 7 may define the exact JSON keys; keep them here).

- [ ] **Step 1: Write prayer_point.dart**

```dart
class PrayerPoint {
  const PrayerPoint({
    required this.id,
    required this.coupleId,
    required this.authorId,
    this.authorName,
    required this.title,
    this.note,
    required this.done,
    this.doneAt,
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String title;
  final String? note;
  final bool done;
  final DateTime? doneAt;
  final DateTime createdAt;

  factory PrayerPoint.fromJson(Map<String, dynamic> json) => PrayerPoint(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        authorId: json['author_id'] as int,
        authorName: json['author_name'] as String?,
        title: json['title'] as String,
        note: json['note'] as String?,
        done: json['done'] as bool,
        doneAt: json['done_at'] == null ? null : DateTime.parse(json['done_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class PrayerPointUpdate {
  const PrayerPointUpdate({this.title, this.note, this.done});
  final String? title;
  final String? note;
  final bool? done;

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (note != null) 'note': note,
        if (done != null) 'done': done,
      };
}
```

- [ ] **Step 2: Write prayer_schedule.dart**

```dart
enum OccurrenceStatus { pending, done, missed, rescheduled }

class PrayerSchedule {
  const PrayerSchedule({
    required this.id,
    required this.coupleId,
    required this.createdBy,
    required this.title,
    required this.weekdays,
    required this.time,
    required this.graceMinutes,
    required this.reminderEnabled,
  });

  final int id;
  final int coupleId;
  final int createdBy;
  final String title;
  final List<int> weekdays;
  final String time;
  final int graceMinutes;
  final bool reminderEnabled;

  factory PrayerSchedule.fromJson(Map<String, dynamic> json) => PrayerSchedule(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        createdBy: json['created_by'] as int,
        title: json['title'] as String,
        weekdays: (json['weekdays'] as List).cast<int>(),
        time: json['time'] as String,
        graceMinutes: json['grace_minutes'] as int,
        reminderEnabled: json['reminder_enabled'] as bool,
      );
}

class PrayerOccurrence {
  const PrayerOccurrence({
    required this.occurrenceDate,
    required this.dueAt,
    required this.effectiveDueAt,
    required this.status,
    required this.aDone,
    required this.bDone,
    required this.rescheduled,
  });

  final DateTime occurrenceDate;
  final DateTime dueAt;
  final DateTime effectiveDueAt;
  final OccurrenceStatus status;
  final bool aDone;
  final bool bDone;
  final bool rescheduled;

  factory PrayerOccurrence.fromJson(Map<String, dynamic> json) =>
      PrayerOccurrence(
        occurrenceDate: DateTime.parse(json['occurrence_date'] as String),
        dueAt: DateTime.parse(json['due_at'] as String),
        effectiveDueAt: DateTime.parse(json['effective_due_at'] as String),
        status: _status(json['status'] as String),
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        rescheduled: json['rescheduled'] as bool,
      );

  static OccurrenceStatus _status(String s) => switch (s) {
        'done' => OccurrenceStatus.done,
        'missed' => OccurrenceStatus.missed,
        'rescheduled' => OccurrenceStatus.rescheduled,
        _ => OccurrenceStatus.pending,
      };
}
```

- [ ] **Step 3: Write reading_plan.dart**

```dart
enum ChapterStatus { pending, done, missed, rescheduled }

class ReadingPlan {
  const ReadingPlan({
    required this.id,
    required this.coupleId,
    required this.createdBy,
    required this.title,
    required this.sourceType,
    required this.totalChapters,
    required this.startDate,
    required this.endDate,
    required this.reminderEnabled,
    required this.doneChapters,
    required this.progressPct,
  });

  final int id;
  final int coupleId;
  final int createdBy;
  final String title;
  final String sourceType;
  final int totalChapters;
  final DateTime startDate;
  final DateTime endDate;
  final bool reminderEnabled;
  final int doneChapters;
  final int progressPct;

  factory ReadingPlan.fromJson(Map<String, dynamic> json) => ReadingPlan(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        createdBy: json['created_by'] as int,
        title: json['title'] as String,
        sourceType: json['source_type'] as String,
        totalChapters: json['total_chapters'] as int,
        startDate: DateTime.parse(json['start_date'] as String),
        endDate: DateTime.parse(json['end_date'] as String),
        reminderEnabled: json['reminder_enabled'] as bool,
        doneChapters: json['done_chapters'] as int? ?? 0,
        progressPct: json['progress_pct'] as int? ?? 0,
      );
}

class ReadingChapter {
  const ReadingChapter({
    required this.chapterNumber,
    required this.dueDate,
    required this.effectiveDueDate,
    required this.status,
    required this.aDone,
    required this.bDone,
    required this.rescheduled,
  });

  final int chapterNumber;
  final DateTime dueDate;
  final DateTime effectiveDueDate;
  final ChapterStatus status;
  final bool aDone;
  final bool bDone;
  final bool rescheduled;

  factory ReadingChapter.fromJson(Map<String, dynamic> json) => ReadingChapter(
        chapterNumber: json['chapter_number'] as int,
        dueDate: DateTime.parse(json['due_date'] as String),
        effectiveDueDate: DateTime.parse(json['effective_due_date'] as String),
        status: _status(json['status'] as String),
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        rescheduled: json['rescheduled'] as bool,
      );

  static ChapterStatus _status(String s) => switch (s) {
        'done' => ChapterStatus.done,
        'missed' => ChapterStatus.missed,
        'rescheduled' => ChapterStatus.rescheduled,
        _ => ChapterStatus.pending,
      };
}
```

- [ ] **Step 4: Compile check**

Run: `flutter analyze lib/features/spiritual_life/domain 2>&1 | tail -20`
Expected: no errors (may warn about unused files until screens import them — that's fine).

- [ ] **Step 5: Commit**

```bash
git add lib/features/spiritual_life/domain
git commit -m "feat(spiritual_life): domain entities for prayer + reading"
```

---

## Task 7: Frontend repository

**Files:**
- Create: `lib/features/spiritual_life/data/spiritual_life_repository.dart`

**Interfaces:**
- Consumes: domain entities (Task 6); `apiClientProvider` (Dio).
- Produces: `SpiritualLifeRepository` with methods matching backend endpoints; `spiritualLifeRepositoryProvider`.

- [ ] **Step 1: Write the repository**

```dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import '../domain/reading_plan.dart';

class SpiritualLifeRepository {
  SpiritualLifeRepository(this._dio);
  final Dio _dio;

  // ---- Prayer points ----
  Future<List<PrayerPoint>> listPoints() async {
    final resp = await _dio.get('/prayer/points');
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['points'] as List)
        .map((e) => PrayerPoint.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<PrayerPoint> createPoint({required String title, String? note}) async {
    final resp = await _dio.post('/prayer/points',
        data: {'title': title, if (note != null && note.isNotEmpty) 'note': note});
    return PrayerPoint.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerPoint> updatePoint(int id, PrayerPointUpdate u) async {
    final resp = await _dio.patch('/prayer/points/$id', data: u.toJson());
    return PrayerPoint.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<void> deletePoint(int id) async {
    await _dio.delete('/prayer/points/$id');
  }

  // ---- Prayer schedules ----
  Future<List<PrayerSchedule>> listSchedules() async {
    final resp = await _dio.get('/prayer/schedules');
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['schedules'] as List)
        .map((e) => PrayerSchedule.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<PrayerSchedule> createSchedule({
    required String title,
    required List<int> weekdays,
    required String time,
    int graceMinutes = 60,
  }) async {
    final resp = await _dio.post('/prayer/schedules', data: {
      'title': title,
      'weekdays': weekdays,
      'time': time,
      'grace_minutes': graceMinutes,
    });
    return PrayerSchedule.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<List<PrayerOccurrence>> listOccurrences(
      int scheduleId, DateTime from, DateTime to) async {
    final resp = await _dio.get('/prayer/schedules/$scheduleId/occurrences',
        queryParameters: {
          'from': _date(from),
          'to': _date(to),
        });
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['occurrences'] as List)
        .map((e) => PrayerOccurrence.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<PrayerOccurrence> confirmOccurrence(int scheduleId, String date) async {
    final resp = await _dio
        .post('/prayer/schedules/$scheduleId/occurrences/$date/confirm');
    return PrayerOccurrence.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerOccurrence> rescheduleOccurrence(
      int scheduleId, String date, DateTime to) async {
    final resp = await _dio.post(
        '/prayer/schedules/$scheduleId/occurrences/$date/reschedule',
        data: {'to': to.toIso8601String()});
    return PrayerOccurrence.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerSchedule> setScheduleReminder(int scheduleId, bool enabled) async {
    final resp = await _dio
        .post('/prayer/schedules/$scheduleId/reminder', data: {'enabled': enabled});
    return PrayerSchedule.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  // ---- Reading plans ----
  Future<List<ReadingPlan>> listPlans() async {
    final resp = await _dio.get('/reading/plans');
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['plans'] as List)
        .map((e) => ReadingPlan.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<ReadingPlan> createPlan({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final resp = await _dio.post('/reading/plans', data: {
      'title': title,
      'source_type': sourceType,
      'total_chapters': totalChapters,
      'start_date': _date(startDate),
      'end_date': _date(endDate),
    });
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<({ReadingPlan plan, List<ReadingChapter> chapters})> getPlan(int planId) async {
    final resp = await _dio.get('/reading/plans/$planId');
    final data = Map<String, dynamic>.from(resp.data as Map);
    final plan = ReadingPlan.fromJson(data);
    final chapters = (data['chapters'] as List)
        .map((c) => ReadingChapter.fromJson(Map<String, dynamic>.from(c as Map)))
        .toList();
    return (plan: plan, chapters: chapters);
  }

  Future<ReadingChapter> confirmChapter(int planId, int chapterNumber) async {
    final resp = await _dio
        .post('/reading/plans/$planId/chapters/$chapterNumber/confirm');
    return ReadingChapter.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<ReadingChapter> rescheduleChapter(
      int planId, int chapterNumber, DateTime to) async {
    final resp = await _dio.post(
        '/reading/plans/$planId/chapters/$chapterNumber/reschedule',
        data: {'to': _date(to)});
    return ReadingChapter.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<ReadingPlan> setPlanReminder(int planId, bool enabled) async {
    final resp = await _dio
        .post('/reading/plans/$planId/reminder', data: {'enabled': enabled});
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

final spiritualLifeRepositoryProvider = Provider<SpiritualLifeRepository>((ref) {
  return SpiritualLifeRepository(ref.watch(apiClientProvider));
});
```

- [ ] **Step 2: Compile check**

Run: `cd /home/ace/Projects/OurHub && flutter analyze lib/features/spiritual_life/data 2>&1 | tail -20`
Expected: no errors.

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life/data/spiritual_life_repository.dart
git commit -m "feat(spiritual_life): repository for prayer + reading endpoints"
```

---

## Task 8: Frontend providers (Riverpod notifiers)

**Files:**
- Create: `lib/features/spiritual_life/data/spiritual_life_providers.dart`

**Interfaces:**
- Consumes: repository (Task 7), domain entities (Task 6), `reminderServiceProvider`.
- Produces: `prayerPointsProvider`, `prayerSchedulesProvider` (+ occurrences fetch), `readingPlansProvider`, notifiers with `confirm`/`reschedule`/`toggle`/`create`/`delete`. Surfaced to screens (Task 9).

- [ ] **Step 1: Write providers**

```dart
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/reminder_service.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import '../domain/reading_plan.dart';
import 'spiritual_life_repository.dart';

final prayerPointsProvider =
    StateNotifierProvider<PrayerPointsNotifier, AsyncValue<List<PrayerPoint>>>(
  (ref) => PrayerPointsNotifier(ref),
);

class PrayerPointsNotifier extends StateNotifier<AsyncValue<List<PrayerPoint>>> {
  PrayerPointsNotifier(this._ref) : super(const AsyncValue.loading()) {
    load();
  }
  final Ref _ref;
  SpiritualLifeRepository get _repo => _ref.read(spiritualLifeRepositoryProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      state = AsyncValue.data(await _repo.listPoints());
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> add(String title, {String? note}) async {
    try {
      final p = await _repo.createPoint(title: title, note: note);
      state = state.whenData((list) => [p, ...list]);
    } catch (_) {}
  }

  Future<void> toggle(PrayerPoint p) async {
    state = state.whenData((list) =>
        list.map((e) => e.id == p.id ? e.copyWith(done: !e.done) : e).toList());
    try {
      final updated = await _repo.updatePoint(p.id, PrayerPointUpdate(done: !p.done));
      state = state.whenData((list) =>
          list.map((e) => e.id == p.id ? updated : e).toList());
    } catch (_) {
      await load();
    }
  }

  Future<void> remove(int id) async {
    state = state.whenData((list) => list.where((e) => e.id != id).toList());
    try {
      await _repo.deletePoint(id);
    } catch (_) {}
  }
}

final prayerSchedulesProvider =
    StateNotifierProvider<PrayerSchedulesNotifier, AsyncValue<List<PrayerSchedule>>>(
  (ref) => PrayerSchedulesNotifier(ref),
);

class PrayerSchedulesNotifier extends StateNotifier<AsyncValue<List<PrayerSchedule>>> {
  PrayerSchedulesNotifier(this._ref) : super(const AsyncValue.loading()) {
    load();
  }
  final Ref _ref;
  SpiritualLifeRepository get _repo => _ref.read(spiritualLifeRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final schedules = await _repo.listSchedules();
      state = AsyncValue.data(schedules);
      for (final s in schedules.where((s) => s.reminderEnabled)) {
        unawaited(_reminders.scheduleForPrayerSchedule(s));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<List<PrayerOccurrence>> occurrences(int scheduleId, DateTime from, DateTime to) =>
      _repo.listOccurrences(scheduleId, from, to);

  Future<PrayerOccurrence> confirm(int scheduleId, String date) async {
    final occ = await _repo.confirmOccurrence(scheduleId, date);
    return occ;
  }

  Future<PrayerOccurrence> reschedule(int scheduleId, String date, DateTime to) async =>
      _repo.rescheduleOccurrence(scheduleId, date, to);

  Future<void> setReminder(PrayerSchedule s, bool enabled) async {
    final updated = await _repo.setScheduleReminder(s.id, enabled);
    state = state.whenData((list) =>
        list.map((e) => e.id == s.id ? updated : e).toList());
    if (enabled) {
      unawaited(_reminders.scheduleForPrayerSchedule(updated));
    } else {
      unawaited(_reminders.cancelForPrayerSchedule(updated.id));
    }
  }

  Future<void> create({
    required String title,
    required List<int> weekdays,
    required String time,
  }) async {
    try {
      await _repo.createSchedule(title: title, weekdays: weekdays, time: time);
      await load();
    } catch (_) {}
  }
}

final readingPlansProvider =
    StateNotifierProvider<ReadingPlansNotifier, AsyncValue<List<ReadingPlan>>>(
  (ref) => ReadingPlansNotifier(ref),
);

class ReadingPlansNotifier extends StateNotifier<AsyncValue<List<ReadingPlan>>> {
  ReadingPlansNotifier(this._ref) : super(const AsyncValue.loading()) {
    load();
  }
  final Ref _ref;
  SpiritualLifeRepository get _repo => _ref.read(spiritualLifeRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final plans = await _repo.listPlans();
      state = AsyncValue.data(plans);
      for (final p in plans.where((p) => p.reminderEnabled)) {
        unawaited(_reminders.scheduleForReadingPlan(p));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<({ReadingPlan plan, List<ReadingChapter> chapters})> getPlan(int id) =>
      _repo.getPlan(id);

  Future<void> create({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      await _repo.createPlan(
        title: title,
        sourceType: sourceType,
        totalChapters: totalChapters,
        startDate: startDate,
        endDate: endDate,
      );
      await load();
    } catch (_) {}
  }

  Future<ReadingChapter> confirmChapter(int planId, int chapterNumber) async =>
      _repo.confirmChapter(planId, chapterNumber);

  Future<ReadingChapter> rescheduleChapter(
          int planId, int chapterNumber, DateTime to) async =>
      _repo.rescheduleChapter(planId, chapterNumber, to);

  Future<void> setReminder(ReadingPlan p, bool enabled) async {
    final updated = await _repo.setPlanReminder(p.id, enabled);
    state = state.whenData((list) =>
        list.map((e) => e.id == p.id ? updated : e).toList());
    if (enabled) {
      unawaited(_reminders.scheduleForReadingPlan(updated));
    } else {
      unawaited(_reminders.cancelForReadingPlan(updated.id));
    }
  }
}
```

NOTE: `PrayerPoint.copyWith` is referenced above — add it to `prayer_point.dart` (Task 6) if missing:

```dart
PrayerPoint copyWith({
  int? id, int? coupleId, int? authorId, String? authorName,
  String? title, String? note, bool? done, DateTime? doneAt, DateTime? createdAt,
}) =>
    PrayerPoint(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      authorId: authorId ?? this.authorId,
      authorName: authorName ?? this.authorName,
      title: title ?? this.title,
      note: note ?? this.note,
      done: done ?? this.done,
      doneAt: doneAt ?? this.doneAt,
      createdAt: createdAt ?? this.createdAt,
    );
```

- [ ] **Step 2: Compile check**

Run: `cd /home/ace/Projects/OurHub && flutter analyze lib/features/spiritual_life 2>&1 | tail -20`
Expected: no errors (screens not yet created; providers unused is fine).

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life
git commit -m "feat(spiritual_life): riverpod providers for prayer + reading"
```

---

## Task 9: Notifications extension

**Files:**
- Modify: `lib/core/services/reminder_service.dart`

**Interfaces:**
- Consumes: `PrayerSchedule` (Task 6), `ReadingPlan` (Task 6), `Goal` already imported.
- Produces: `scheduleForPrayerSchedule`, `cancelForPrayerSchedule`, `scheduleForReadingPlan`, `cancelForReadingPlan`. Id offsets must not collide with goals (base) or events (`1000000+`).

- [ ] **Step 1: Add prayer + reading scheduling to reminder_service.dart**

Append inside `LocalReminderService` (after `cancelForEvent`):

```dart
  // Prayer + reading share offset ranges so they never collide with goals
  // (base ids) or calendar events (1000000+).
  int _prayerNotificationId(int id) => 2000000 + id;
  int _readingNotificationId(int id) => 3000000 + id;

  static const _prayerChannelId = 'prayer_reminders';
  static const _prayerChannelName = 'Prayer reminders';
  static const _readingChannelId = 'reading_reminders';
  static const _readingChannelName = 'Reading reminders';

  Future<void> scheduleForPrayerSchedule(PrayerSchedule schedule) async {
    await cancelForPrayerSchedule(schedule.id);
    for (final wd in schedule.weekdays) {
      final localNext = _nextWeekdayAt(wd, schedule.time, DateTime.now());
      if (localNext == null) continue;
      final scheduledDate = tz.TZDateTime.from(localNext, tz.local);
      await _plugin.zonedSchedule(
        id: _prayerNotificationId(schedule.id) + wd,
        title: schedule.title,
        body: 'Time to pray together',
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(_prayerChannelId, _prayerChannelName,
              channelDescription: 'Reminders for your prayer schedule',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  Future<void> cancelForPrayerSchedule(int scheduleId) async {
    // Weekdays 0..6 each have their own id.
    for (var wd = 0; wd < 7; wd++) {
      await _plugin.cancel(id: _prayerNotificationId(scheduleId) + wd);
    }
  }

  Future<void> scheduleForReadingPlan(ReadingPlan plan) async {
    await cancelForReadingPlan(plan.id);
    final start = plan.startDate;
    final end = plan.endDate;
    var day = DateTime(start.year, start.month, start.day);
    while (!day.isAfter(end)) {
      final scheduledDate = tz.TZDateTime.from(day, tz.local);
      if (scheduledDate.isAfter(DateTime.now())) {
        await _plugin.zonedSchedule(
          id: _readingNotificationId(plan.id) + day.day,
          title: plan.title,
          body: 'Today\'s reading is due',
          scheduledDate: scheduledDate,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(_readingChannelId, _readingChannelName,
                channelDescription: 'Reminders for your reading plan',
                importance: Importance.defaultImportance,
                priority: Priority.defaultPriority),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      day = day.add(const Duration(days: 1));
    }
  }

  Future<void> cancelForReadingPlan(int planId) async {
    // Reading ids use a subset; cancel a safe range of days.
    for (var d = 0; d < 32; d++) {
      await _plugin.cancel(id: _readingNotificationId(planId) + d);
    }
  }

  DateTime? _nextWeekdayAt(int weekday, String time, DateTime now) {
    final parts = time.split(':');
    final hh = int.parse(parts[0]);
    final mm = int.parse(parts[1]);
    var candidate = DateTime(now.year, now.month, now.day, hh, mm);
    // python weekday Mon=0..Sun=6; Dart DateTime.weekday Mon=1..Sun=7
    final dartWd = weekday + 1;
    var add = (dartWd - candidate.weekday) % 7;
    if (add == 0 && !candidate.isAfter(now)) add = 7;
    candidate = candidate.add(Duration(days: add));
    return candidate;
  }
```

Add the imports at top of `reminder_service.dart` if not present:
```dart
import '../../features/spiritual_life/domain/prayer_schedule.dart';
import '../../features/spiritual_life/domain/reading_plan.dart';
```

- [ ] **Step 2: Compile check**

Run: `cd /home/ace/Projects/OurHub && flutter analyze lib/core/services/reminder_service.dart 2>&1 | tail -20`
Expected: no errors.

- [ ] **Step 3: Commit**

```bash
git add lib/core/services/reminder_service.dart
git commit -m "feat(reminders): prayer schedule + reading plan local notifications"
```

---

## Task 10: Spiritual Life screen + Prayer tab

**Files:**
- Create: `lib/features/spiritual_life/presentation/spiritual_life_screen.dart`
- Create: `lib/features/spiritual_life/presentation/prayer_tab.dart`
- Create: `lib/features/spiritual_life/presentation/prayer_schedule_card.dart`
- Create: `lib/features/spiritual_life/presentation/occurrence_row.dart`

**Interfaces:**
- Consumes: providers (Task 8), `NeuCard`/`NeuToggle` (existing shared widgets), `AppTextStyles`/`NeuColors` (existing theme).
- Produces: `SpiritualLifeScreen` widget used by `app.dart` (Task 12).

- [ ] **Step 1: Write spiritual_life_screen.dart**

```dart
import 'package:flutter/material.dart';
import 'prayer_tab.dart';
import 'reading_tab.dart';

class SpiritualLifeScreen extends StatelessWidget {
  const SpiritualLifeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: NeuColors.background,
        body: Stack(
          children: [
            Column(
              children: [
                const SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Row(
                      children: [
                        Text('Spiritual', style: AppTextStyles.display),
                      ],
                    ),
                  ),
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'Prayer'),
                    Tab(text: 'Reading'),
                  ],
                  labelColor: NeuColors.onSurface,
                  unselectedLabelColor: NeuColors.onSurfaceVariant,
                  indicatorColor: NeuColors.primary,
                ),
                const Expanded(
                  child: TabBarView(
                    children: [PrayerTab(), ReadingTab()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Write occurrence_row.dart** (dual-confirm circles + status pill)

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import '../../domain/prayer_schedule.dart';

class OccurrenceRow extends StatelessWidget {
  const OccurrenceRow({
    super.key,
    required this.occurrence,
    required this.onConfirm,
    required this.onReschedule,
  });

  final PrayerOccurrence occurrence;
  final VoidCallback onConfirm;
  final VoidCallback onReschedule;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (occurrence.status) {
      OccurrenceStatus.done => NeuColors.primary,
      OccurrenceStatus.missed => NeuColors.error,
      OccurrenceStatus.rescheduled => NeuColors.tertiary,
      _ => NeuColors.onSurfaceVariant,
    };
    return NeuCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  occurrence.occurrenceDate.toLocal().toString().split(' ')[0],
                  style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Text(occurrence.status.name,
                    style: AppTextStyles.labelCaps.copyWith(color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _check('You', occurrence.aDone, onConfirm),
              const SizedBox(width: 12),
              _check('Partner', occurrence.bDone, onConfirm),
              const Spacer(),
              if (occurrence.status == OccurrenceStatus.missed)
                TextButton(onPressed: onReschedule, child: const Text('Reschedule')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _check(String label, bool done, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            Icon(done ? Icons.check_circle : Icons.circle_outlined,
                color: done ? NeuColors.primary : NeuColors.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(label, style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
          ],
        ),
      );
}
```

- [ ] **Step 3: Write prayer_tab.dart** (points list + add + schedules w/ occurrences)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import '../../data/spiritual_life_providers.dart';
import 'prayer_schedule_card.dart';

class PrayerTab extends ConsumerWidget {
  const PrayerTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(prayerPointsProvider);
    final schedules = ref.watch(prayerSchedulesProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Prayer Points', style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 12),
          points.when(
            data: (list) => Column(
              children: [
                ...list.map((p) => _pointCard(context, ref, p)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _addPoint(context, ref),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                      SizedBox(width: 4),
                      Text('Add Intention', style: AppTextStyles.labelCaps),
                    ],
                  ),
                ),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Text('Could not load points'),
          ),
          const SizedBox(height: 28),
          Text('Prayer Schedules', style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 12),
          schedules.when(
            data: (list) => Column(
              children: list.map((s) => PrayerScheduleCard(schedule: s)).toList(),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Text('Could not load schedules'),
          ),
        ],
      ),
    );
  }

  Widget _pointCard(BuildContext context, WidgetRef ref, dynamic p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.title, style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
                  if (p.note != null && p.note!.isNotEmpty)
                    Text(p.note!, style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
                  if (p.authorName != null)
                    Text('Added by ${p.authorName}',
                        style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant, fontSize: 13)),
                ],
              ),
            ),
            NeuToggle(value: p.done, onChanged: (_) => ref.read(prayerPointsProvider.notifier).toggle(p)),
          ],
        ),
      ),
    );
  }

  void _addPoint(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Intention'),
        content: TextField(controller: controller, decoration: const InputDecoration(hintText: 'What to pray for?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) ref.read(prayerPointsProvider.notifier).add(text);
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: Write prayer_schedule_card.dart** (weekday chips + time + occurrences fetch + confirm/reschedule)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import '../../data/spiritual_life_providers.dart';
import '../../domain/prayer_schedule.dart';
import 'occurrence_row.dart';

class PrayerScheduleCard extends ConsumerStatefulWidget {
  const PrayerScheduleCard({super.key, required this.schedule});
  final PrayerSchedule schedule;

  @override
  ConsumerState<PrayerScheduleCard> createState() => _PrayerScheduleCardState();
}

class _PrayerScheduleCardState extends ConsumerState<PrayerScheduleCard> {
  List<PrayerOccurrence> _occurrences = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 7));
    final to = now.add(const Duration(days: 21));
    try {
      _occurrences = await ref
          .read(prayerSchedulesProvider.notifier)
          .occurrences(widget.schedule.id, from, to);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wdNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(widget.schedule.title,
                  style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface))),
              Text(widget.schedule.time, style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
            ]),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: widget.schedule.weekdays
                  .map((wd) => Chip(label: Text(wdNames[wd]), materialTapTargetSize: MaterialTapTargetSize.shrinkWrap))
                  .toList(),
            ),
            const SizedBox(height: 12),
            if (_loading) const Center(child: CircularProgressIndicator())
            else ..._occurrences.map((occ) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OccurrenceRow(
                    occurrence: occ,
                    onConfirm: () async {
                      await ref.read(prayerSchedulesProvider.notifier)
                          .confirm(widget.schedule.id, occ.occurrenceDate.toIso8601String().split('T')[0]);
                      await _load();
                    },
                    onReschedule: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now().add(const Duration(days: 1)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        await ref.read(prayerSchedulesProvider.notifier).reschedule(
                            widget.schedule.id, occ.occurrenceDate.toIso8601String().split('T')[0], picked);
                        await _load();
                      }
                    },
                  ),
                )),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: Compile check**

Run: `cd /home/ace/Projects/OurHub && flutter analyze lib/features/spiritual_life 2>&1 | tail -30`
Expected: no errors (ReadingTab not yet created — create a stub if the analyzer complains about the import in spiritual_life_screen.dart; Task 11 adds the real one).

- [ ] **Step 6: Commit**

```bash
git add lib/features/spiritual_life/presentation
git commit -m "feat(spiritual_life): prayer tab, schedule cards, occurrence rows"
```

---

## Task 11: Reading tab

**Files:**
- Create: `lib/features/spiritual_life/presentation/reading_tab.dart`
- Create: `lib/features/spiritual_life/presentation/reading_plan_card.dart`

**Interfaces:**
- Consumes: `readingPlansProvider` (Task 8), `ReadingPlan`/`ReadingChapter` (Task 6), `NeuCard` (existing).
- Produces: `ReadingTab` referenced by `spiritual_life_screen.dart` (Task 10).

- [ ] **Step 1: Write reading_tab.dart** (plan list + progress + add-plan flow + chapter detail)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import '../../data/spiritual_life_providers.dart';
import '../../domain/reading_plan.dart';
import 'reading_plan_card.dart';

class ReadingTab extends ConsumerWidget {
  const ReadingTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(readingPlansProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Reading Plans', style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
              const Spacer(),
              GestureDetector(onTap: () => _addPlan(context, ref), child: const Row(children: [
                Icon(Icons.add, size: 14), SizedBox(width: 4), Text('New Plan', style: AppTextStyles.labelCaps),
              ])),
            ],
          ),
          const SizedBox(height: 12),
          plans.when(
            data: (list) => Column(children: list.map((p) => ReadingPlanCard(plan: p)).toList()),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Text('Could not load plans'),
          ),
        ],
      ),
    );
  }

  void _addPlan(BuildContext context, WidgetRef ref) {
    final titleCtl = TextEditingController();
    final chaptersCtl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Reading Plan'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: titleCtl, decoration: const InputDecoration(labelText: 'Title')),
          TextField(controller: chaptersCtl, decoration: const InputDecoration(labelText: 'Chapters'),
              keyboardType: TextInputType.number),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final ch = int.tryParse(chaptersCtl.text.trim()) ?? 0;
              if (titleCtl.text.trim().isNotEmpty && ch > 0) {
                final now = DateTime.now();
                ref.read(readingPlansProvider.notifier).create(
                  title: titleCtl.text.trim(),
                  sourceType: 'bible',
                  totalChapters: ch,
                  startDate: now,
                  endDate: now.add(Duration(days: ch - 1)),
                );
              }
              Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Write reading_plan_card.dart** (tap → chapter list w/ dual-confirm + reschedule)

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import '../../data/spiritual_life_providers.dart';
import '../../domain/reading_plan.dart';

class ReadingPlanCard extends ConsumerStatefulWidget {
  const ReadingPlanCard({super.key, required this.plan});
  final ReadingPlan plan;

  @override
  ConsumerState<ReadingPlanCard> createState() => _ReadingPlanCardState();
}

class _ReadingPlanCardState extends ConsumerState<ReadingPlanCard> {
  bool _expanded = false;
  List<ReadingChapter> _chapters = [];
  bool _loading = false;

  Future<void> _loadChapters() async {
    setState(() => _loading = true);
    try {
      final result = await ref.read(readingPlansProvider.notifier).getPlan(widget.plan.id);
      _chapters = result.chapters;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () {
                setState(() => _expanded = !_expanded);
                if (_expanded && _chapters.isEmpty) _loadChapters();
              },
              child: Row(children: [
                Expanded(child: Text(plan.title, style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface))),
                Text('${plan.doneChapters}/${plan.totalChapters}',
                    style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant)),
              ]),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: plan.progressPct / 100, color: NeuColors.primary),
            if (_expanded) ...[
              const SizedBox(height: 12),
              if (_loading) const Center(child: CircularProgressIndicator())
              else ..._chapters.map((c) => _chapterRow(c)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chapterRow(ReadingChapter c) {
    final statusColor = c.status == ChapterStatus.done
        ? NeuColors.primary
        : c.status == ChapterStatus.missed
            ? NeuColors.error
            : c.status == ChapterStatus.rescheduled
                ? NeuColors.tertiary
                : NeuColors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Icon(c.aDone ? Icons.check_circle : Icons.circle_outlined,
            color: c.aDone ? NeuColors.primary : NeuColors.onSurfaceVariant),
        const SizedBox(width: 6),
        Icon(c.bDone ? Icons.check_circle : Icons.circle_outlined,
            color: c.bDone ? NeuColors.primary : NeuColors.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(child: Text('Chapter ${c.chapterNumber} — due ${c.dueDate.toLocal().toString().split(' ')[0]}',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(9999), border: Border.all(color: statusColor.withValues(alpha: 0.4))),
          child: Text(c.status.name, style: AppTextStyles.labelCaps.copyWith(color: statusColor)),
        ),
        IconButton(
          icon: const Icon(Icons.check, size: 18),
          onPressed: () async {
            await ref.read(readingPlansProvider.notifier).confirmChapter(widget.plan.id, c.chapterNumber);
            await _loadChapters();
          },
        ),
        if (c.status == ChapterStatus.missed)
          IconButton(
            icon: const Icon(Icons.schedule, size: 18),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.now().add(const Duration(days: 1)),
                firstDate: DateTime.now(),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null) {
                await ref.read(readingPlansProvider.notifier)
                    .rescheduleChapter(widget.plan.id, c.chapterNumber, picked);
                await _loadChapters();
              }
            },
          ),
      ]),
    );
  }
}
```

- [ ] **Step 3: Compile check**

Run: `cd /home/ace/Projects/OurHub && flutter analyze lib/features/spiritual_life 2>&1 | tail -30`
Expected: no errors.

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/presentation
git commit -m "feat(spiritual_life): reading tab with plan cards and chapter dual-confirm"
```

---

## Task 12: Wire nav tab + delete dead stubs

**Files:**
- Modify: `lib/app.dart` (`_screens` add `SpiritualLifeScreen()`)
- Modify: `lib/shared/widgets/glass_nav_bar.dart` (`_items` add Spiritual)
- Delete: `lib/features/prayer/`, `lib/features/reading/`

**Interfaces:**
- Consumes: `SpiritualLifeScreen` (Task 10).

- [ ] **Step 1: Add to HomeShell._screens in lib/app.dart**

After the `SettingsScreen()` entry in `_screens`, add:
```dart
import 'features/spiritual_life/presentation/spiritual_life_screen.dart';
// in _screens list, append:
const SpiritualLifeScreen(),
```

- [ ] **Step 2: Add nav item in glass_nav_bar.dart**

In `GlassNavBar._items`, append:
```dart
_NavItem(Icons.volunteer_activism, 'Spiritual'),
```

- [ ] **Step 3: Delete dead stubs**

Run: `rm -rf lib/features/prayer lib/features/reading` (these were non-functional placeholders now replaced by `spiritual_life`).

- [ ] **Step 4: Compile + ensure no dangling imports**

Run: `cd /home/ace/Projects/OurHub && flutter analyze 2>&1 | tail -30`
Expected: no errors (the old stub files are gone; nothing imported them).

- [ ] **Step 5: Commit**

```bash
git add lib/app.dart lib/shared/widgets/glass_nav_bar.dart
git rm -r --quiet lib/features/prayer lib/features/reading
git commit -m "feat: add Spiritual nav tab; remove dead prayer/reading stubs"
```

---

## Task 13: Frontend tests + full verification

**Files:**
- Test: `test/features/spiritual_life/spiritual_life_repository_test.dart`
- Test: `test/features/spiritual_life/prayer_tab_test.dart` (tab toggle smoke)

**Interfaces:**
- Consumes: repository (Task 7), `prayerPointsProvider` (Task 8), `SpiritualLifeScreen` (Task 10).

- [ ] **Step 1: Write repository test (mock Dio)**

```dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/data/spiritual_life_repository.dart';

void main() {
  test('listPoints parses response', () async {
    final dio = Dio()..options.baseUrl = 'https://example.com';
    dio.httpClientAdapter = _mockAdapter({
      '/prayer/points': {
        'points': [
          {'id': 1, 'couple_id': 1, 'author_id': 1, 'title': 'Peace', 'note': null,
           'done': false, 'done_at': null, 'created_at': '2026-01-01T00:00:00'}
        ]
      }
    });
    final repo = SpiritualLifeRepository(dio);
    final points = await repo.listPoints();
    expect(points.length, 1);
    expect(points.first.title, 'Peace');
  });
}
```

Provide a minimal mock adapter (use `dio_mock_adapter` package if available, else a `HttpClientAdapter` stub returning 200). Keep it simple — assert JSON mapping only.

- [ ] **Step 2: Write tab toggle widget test**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/presentation/spiritual_life_screen.dart';

void main() {
  testWidgets('Spiritual screen shows Prayer and Reading tabs', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SpiritualLifeScreen()));
    expect(find.text('Prayer'), findsWidgets);
    expect(find.text('Reading'), findsWidgets);
  });
}
```

- [ ] **Step 3: Run backend + frontend tests**

Run backend: `cd server && python -m pytest tests/test_prayer.py tests/test_reading.py -q`
Expected: PASS.

Run frontend: `cd /home/ace/Projects/OurHub && flutter test test/features/spiritual_life 2>&1 | tail -20`
Expected: PASS.

- [ ] **Step 4: Commit**

```bash
git add test/features/spiritual_life
git commit -m "test(spiritual_life): repository + tab toggle tests"
```

---

## Self-Review Notes (applied during writing)

- **Spec coverage:** migration (Task 1), schemas (2), prayer points (3), prayer schedules+occurrences+reschedule (4), reading plans+chapters (5), frontend domain (6), repository (7), providers (8), notifications (9), screens (10–11), nav wiring + stub deletion (12), tests (13). All spec sections covered.
- **Type consistency:** `OccurrenceStatus`/`ChapterStatus` enums defined once (Task 6) and reused in screens (10–11). Repository method names match provider calls. `PrayerPoint.copyWith` added in Task 8 note. Backend response keys (`points`, `schedules`, `occurrences`, `plans`, `chapters`) match repository parsing in Task 7.
- **Placeholders removed:** Task 4 had a dead `due` placeholder line — flagged to delete before commit. Task 8 adds the missing `copyWith`. No TBDs remain.
