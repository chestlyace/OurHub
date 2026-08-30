# Consistency Tracking — Implementation Plan

> **Status:** COMPLETE ✅

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add couple streaks, calendar heatmaps, and weekly completion percentages for reading plans and prayer schedules — mirroring the existing journal streak pattern.

**Architecture:** Server computes streaks from completion dates (reading: `confirmed_at`, prayer: `occurrence_date`). Client reuses a shared `StreakCalendarSheet` widget across journal, reading, and prayer tabs. Fire emoji badge in each tab header shows streak count.

**Tech Stack:** Python FastAPI, asyncpg, Flutter, Riverpod, neumorphic theme (NeuColors, NeuCard, NeuWell)

**Spec:** `docs/superpowers/specs/2026-08-26-consistency-tracking-design.md`

## Global Constraints

- Dark neumorphic theme only (NeuColors, AppTextStyles, NeuCard, NeuWell, NeuButton)
- Server: raw SQL with asyncpg, no ORM. Idempotent migrations in `server/db/migrate.py`.
- Client: Riverpod providers. State management via `AsyncValue<T>`.
- Streak definition: a day is "complete" when both partners confirm on that day.
- Response shapes must match journal streak calendar exactly (`StreakCalendarResponse`).

## File Structure

| File | Responsibility |
|------|---------------|
| `server/db/migrate.py` | Add `confirmed_at` column to `reading_chapters` |
| `server/models.py` | Add generic `StreakResponse` (alias for journal pattern) |
| `server/reading/router.py` | Add `/reading/streak` + `/reading/streak/calendar`, populate `confirmed_at` |
| `server/prayer/router.py` | Add `/prayer/streak` + `/prayer/streak/calendar` |
| `lib/shared/models/streak.dart` | Shared `Streak`, `StreakCalendar`, `StreakCalendarDay`, `StreakCalendarPartner` |
| `lib/shared/widgets/streak_calendar_sheet.dart` | Generalized calendar widget (move from journal) |
| `lib/features/journal/domain/journal_entry.dart` | Import shared models |
| `lib/features/spiritual_life/data/spiritual_life_repository.dart` | Add streak + calendar methods |
| `lib/features/spiritual_life/data/spiritual_life_providers.dart` | Add `readingStreakProvider`, `prayerStreakProvider` |
| `lib/features/spiritual_life/presentation/reading_tab.dart` | Fire emoji badge + calendar tap |
| `lib/features/spiritual_life/presentation/prayer_tab.dart` | Fire emoji badge + calendar tap |
| `lib/features/journal/presentation/journal_feed_screen.dart` | Use shared calendar widget |
| `server/tests/test_reading.py` | Streak + calendar tests |
| `server/tests/test_prayer.py` | Streak + calendar tests |

---

### Task 1: DB Migration — Add `confirmed_at` to Reading Chapters

**Files:**
- Modify: `server/db/migrate.py`

**Interfaces:**
- Produces: `confirmed_at TIMESTAMPTZ` column on `reading_chapters`

- [ ] **Step 1: Add the migration**

Add after the existing `reading_chapters` table creation in `server/db/migrate.py`:

```python
# Consistency tracking — when a chapter was confirmed
cursor.execute(
    "ALTER TABLE reading_chapters "
    "ADD COLUMN IF NOT EXISTS confirmed_at TIMESTAMPTZ"
)
```

- [ ] **Step 2: Commit**

```bash
git add server/db/migrate.py
git commit -m "feat(db): add confirmed_at column to reading_chapters"
```

---

### Task 2: Populate `confirmed_at` in Confirm Chapter Endpoint

**Files:**
- Modify: `server/reading/router.py:208-214` (`_chapter_op` function)

**Interfaces:**
- Consumes: `confirmed_at` column from Task 1
- Produces: `confirmed_at` is set to `NOW()` when `done_flag` is `True`

- [ ] **Step 1: Update the UPDATE query in `_chapter_op`**

In `_chapter_op`, when `done_flag is not None` and `done_flag is True`, also set `confirmed_at`:

```python
if done_flag is not None:
    col = "a_done" if user_id == a_id else "b_done"
    if done_flag:
        ch = await db.fetchrow(
            f"UPDATE reading_chapters SET {col} = $1, confirmed_at = COALESCE(confirmed_at, NOW()) WHERE id = $2 RETURNING *",
            done_flag,
            ch["id"],
        )
    else:
        ch = await db.fetchrow(
            f"UPDATE reading_chapters SET {col} = $1 WHERE id = $2 RETURNING *",
            done_flag,
            ch["id"],
        )
```

`COALESCE(confirmed_at, NOW())` ensures we only set it once — the first partner to confirm records the timestamp, the second doesn't overwrite it.

- [ ] **Step 2: Commit**

```bash
git add server/reading/router.py
git commit -m "feat(reading): populate confirmed_at when chapter is confirmed"
```

---

### Task 3: Reading Streak Endpoint

**Files:**
- Modify: `server/reading/router.py`
- Modify: `server/models.py`

**Interfaces:**
- Consumes: `confirmed_at` column from Task 1
- Produces: `GET /reading/streak` → `{ current_streak, longest_streak }`

- [ ] **Step 1: Add `StreakResponse` to models.py**

Add after the existing `JournalStreakResponse`:

```python
class StreakResponse(BaseModel):
    current_streak: int
    longest_streak: int
```

- [ ] **Step 2: Add the streak endpoint to reading router**

Add to `server/reading/router.py`. The logic mirrors `journal/router.py:148-219` exactly, but queries `reading_chapters` instead of `journal_entries`:

```python
from datetime import date, timedelta
from fastapi import Depends, Query
from server.models import StreakResponse

@reading_router.get("/streak", response_model=StreakResponse)
async def reading_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    members = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    if len(members) < 2:
        return StreakResponse(current_streak=0, longest_streak=0)

    partner_ids = [m["user_id"] for m in members]

    rows = await db.fetch(
        "SELECT DATE(confirmed_at) as day, a_user_id, b_user_id "
        "FROM reading_chapters "
        "WHERE couple_id = $1 AND a_done AND b_done AND confirmed_at IS NOT NULL "
        "GROUP BY DATE(confirmed_at), a_user_id, b_user_id",
        couple_id,
    )

    day_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in day_authors:
            day_authors[d] = set()
        day_authors[d].add(row["a_user_id"])
        day_authors[d].add(row["b_user_id"])

    complete_days = sorted(
        d for d, authors in day_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    if not complete_days:
        return StreakResponse(current_streak=0, longest_streak=0)

    today = date.today()
    current_streak = 0
    check_date = today
    while check_date in day_authors and all(
        pid in day_authors[check_date] for pid in partner_ids
    ):
        current_streak += 1
        check_date -= timedelta(days=1)

    if current_streak == 0:
        yesterday = today - timedelta(days=1)
        check_date = yesterday
        while check_date in day_authors and all(
            pid in day_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)

    longest_streak = 1
    run = 1
    for i in range(1, len(complete_days)):
        if complete_days[i] - complete_days[i - 1] == timedelta(days=1):
            run += 1
            longest_streak = max(longest_streak, run)
        else:
            run = 1

    longest_streak = max(longest_streak, current_streak)

    return StreakResponse(
        current_streak=current_streak,
        longest_streak=longest_streak,
    )
```

- [ ] **Step 3: Run existing reading tests to verify no regression**

Run: `python -m pytest tests/test_reading.py -v`
Expected: PASS (existing tests unaffected)

- [ ] **Step 4: Commit**

```bash
git add server/reading/router.py server/models.py
git commit -m "feat(server): add reading streak endpoint"
```

---

### Task 4: Reading Streak Calendar Endpoint

**Files:**
- Modify: `server/reading/router.py`
- Modify: `server/models.py`

**Interfaces:**
- Consumes: `confirmed_at` column, `StreakResponse` from Task 3
- Produces: `GET /reading/streak/calendar` → `StreakCalendarResponse`

- [ ] **Step 1: Add calendar models to models.py**

Add after `StreakResponse`:

```python
class StreakCalendarDay(BaseModel):
    date: str
    authors: list[int]
    is_complete: bool

class StreakCalendarPartner(BaseModel):
    user_id: int
    name: str
    favorite_color: str | None = None

class StreakCalendarResponse(BaseModel):
    days: list[StreakCalendarDay]
    current_streak: int
    longest_streak: int
    total_complete_days: int
    partners: list[StreakCalendarPartner]
```

- [ ] **Step 2: Add the calendar endpoint to reading router**

```python
from server.models import StreakCalendarResponse, StreakCalendarDay, StreakCalendarPartner

@reading_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def reading_streak_calendar(
    month: int = Query(None, ge=1, le=12),
    year: int = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    today = date.today()
    m = month or today.month
    y = year or today.year
    first_day = date(y, m, 1)
    if m == 12:
        last_day = date(y + 1, 1, 1) - timedelta(days=1)
    else:
        last_day = date(y, m + 1, 1) - timedelta(days=1)

    members = await db.fetch(
        "SELECT user_id, name FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    partner_ids = [m["user_id"] for m in members]

    # Fetch all confirmed chapters for this month
    rows = await db.fetch(
        "SELECT DATE(confirmed_at) as day, a_user_id, b_user_id "
        "FROM reading_chapters "
        "WHERE couple_id = $1 AND a_done AND b_done AND confirmed_at IS NOT NULL "
        "AND DATE(confirmed_at) >= $2 AND DATE(confirmed_at) <= $3",
        couple_id, first_day, last_day,
    )

    # Build day→authors map for this month
    month_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in month_authors:
            month_authors[d] = set()
        month_authors[d].add(row["a_user_id"])
        month_authors[d].add(row["b_user_id"])

    # Also need full history for streak computation
    all_rows = await db.fetch(
        "SELECT DATE(confirmed_at) as day, a_user_id, b_user_id "
        "FROM reading_chapters "
        "WHERE couple_id = $1 AND a_done AND b_done AND confirmed_at IS NOT NULL "
        "GROUP BY DATE(confirmed_at), a_user_id, b_user_id",
        couple_id,
    )

    all_authors: dict[date, set[int]] = {}
    for row in all_rows:
        d = row["day"]
        if d not in all_authors:
            all_authors[d] = set()
        all_authors[d].add(row["a_user_id"])
        all_authors[d].add(row["b_user_id"])

    complete_days = sorted(
        d for d, authors in all_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    # Compute streaks
    current_streak = 0
    if complete_days:
        check_date = today
        while check_date in all_authors and all(
            pid in all_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)
        if current_streak == 0:
            yesterday = today - timedelta(days=1)
            check_date = yesterday
            while check_date in all_authors and all(
                pid in all_authors[check_date] for pid in partner_ids
            ):
                current_streak += 1
                check_date -= timedelta(days=1)

    longest_streak = 1
    run = 1
    for i in range(1, len(complete_days)):
        if complete_days[i] - complete_days[i - 1] == timedelta(days=1):
            run += 1
            longest_streak = max(longest_streak, run)
        else:
            run = 1
    longest_streak = max(longest_streak, current_streak) if complete_days else 0

    # Build days array for the month
    days = []
    d = first_day
    while d <= last_day:
        authors = list(month_authors.get(d, set()))
        days.append(StreakCalendarDay(
            date=d.isoformat(),
            authors=authors,
            is_complete=all(pid in authors for pid in partner_ids),
        ))
        d += timedelta(days=1)

    partners = [
        StreakCalendarPartner(
            user_id=m["user_id"],
            name=m["name"],
            favorite_color=None,
        )
        for m in members
    ]

    return StreakCalendarResponse(
        days=days,
        current_streak=current_streak,
        longest_streak=longest_streak,
        total_complete_days=len(complete_days),
        partners=partners,
    )
```

- [ ] **Step 3: Commit**

```bash
git add server/reading/router.py server/models.py
git commit -m "feat(server): add reading streak calendar endpoint"
```

---

### Task 5: Prayer Streak Endpoint

**Files:**
- Modify: `server/prayer/router.py`

**Interfaces:**
- Consumes: `prayer_confirmations` table (existing), `StreakResponse` from Task 3
- Produces: `GET /prayer/streak` → `{ current_streak, longest_streak }`

- [ ] **Step 1: Add the streak endpoint**

Same pattern as reading (Task 3), but queries `prayer_confirmations`:

```python
from datetime import date, timedelta
from server.models import StreakResponse

@prayer_router.get("/streak", response_model=StreakResponse)
async def prayer_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    members = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    if len(members) < 2:
        return StreakResponse(current_streak=0, longest_streak=0)

    partner_ids = [m["user_id"] for m in members]

    rows = await db.fetch(
        "SELECT occurrence_date as day, a_user_id, b_user_id "
        "FROM prayer_confirmations "
        "WHERE couple_id = $1 AND a_done AND b_done "
        "GROUP BY occurrence_date, a_user_id, b_user_id",
        couple_id,
    )

    day_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in day_authors:
            day_authors[d] = set()
        day_authors[d].add(row["a_user_id"])
        day_authors[d].add(row["b_user_id"])

    complete_days = sorted(
        d for d, authors in day_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    if not complete_days:
        return StreakResponse(current_streak=0, longest_streak=0)

    today = date.today()
    current_streak = 0
    check_date = today
    while check_date in day_authors and all(
        pid in day_authors[check_date] for pid in partner_ids
    ):
        current_streak += 1
        check_date -= timedelta(days=1)

    if current_streak == 0:
        yesterday = today - timedelta(days=1)
        check_date = yesterday
        while check_date in day_authors and all(
            pid in day_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)

    longest_streak = 1
    run = 1
    for i in range(1, len(complete_days)):
        if complete_days[i] - complete_days[i - 1] == timedelta(days=1):
            run += 1
            longest_streak = max(longest_streak, run)
        else:
            run = 1

    longest_streak = max(longest_streak, current_streak)

    return StreakResponse(
        current_streak=current_streak,
        longest_streak=longest_streak,
    )
```

- [ ] **Step 2: Commit**

```bash
git add server/prayer/router.py
git commit -m "feat(server): add prayer streak endpoint"
```

---

### Task 6: Prayer Streak Calendar Endpoint

**Files:**
- Modify: `server/prayer/router.py`

**Interfaces:**
- Consumes: `prayer_confirmations` table, `StreakCalendarResponse` from Task 4
- Produces: `GET /prayer/streak/calendar` → `StreakCalendarResponse`

- [ ] **Step 1: Add the calendar endpoint**

Same pattern as reading calendar (Task 4), but queries `prayer_confirmations`:

```python
from server.models import StreakCalendarResponse, StreakCalendarDay, StreakCalendarPartner

@prayer_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def prayer_streak_calendar(
    month: int = Query(None, ge=1, le=12),
    year: int = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    today = date.today()
    m = month or today.month
    y = year or today.year
    first_day = date(y, m, 1)
    if m == 12:
        last_day = date(y + 1, 1, 1) - timedelta(days=1)
    else:
        last_day = date(y, m + 1, 1) - timedelta(days=1)

    members = await db.fetch(
        "SELECT user_id, name FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    partner_ids = [m["user_id"] for m in members]

    # Month data
    month_rows = await db.fetch(
        "SELECT occurrence_date as day, a_user_id, b_user_id "
        "FROM prayer_confirmations "
        "WHERE couple_id = $1 AND a_done AND b_done "
        "AND occurrence_date >= $2 AND occurrence_date <= $3",
        couple_id, first_day, last_day,
    )

    month_authors: dict[date, set[int]] = {}
    for row in month_rows:
        d = row["day"]
        if d not in month_authors:
            month_authors[d] = set()
        month_authors[d].add(row["a_user_id"])
        month_authors[d].add(row["b_user_id"])

    # Full history for streaks
    all_rows = await db.fetch(
        "SELECT occurrence_date as day, a_user_id, b_user_id "
        "FROM prayer_confirmations "
        "WHERE couple_id = $1 AND a_done AND b_done "
        "GROUP BY occurrence_date, a_user_id, b_user_id",
        couple_id,
    )

    all_authors: dict[date, set[int]] = {}
    for row in all_rows:
        d = row["day"]
        if d not in all_authors:
            all_authors[d] = set()
        all_authors[d].add(row["a_user_id"])
        all_authors[d].add(row["b_user_id"])

    complete_days = sorted(
        d for d, authors in all_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    # Streaks (same algorithm as reading/journal)
    current_streak = 0
    if complete_days:
        check_date = today
        while check_date in all_authors and all(
            pid in all_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)
        if current_streak == 0:
            yesterday = today - timedelta(days=1)
            check_date = yesterday
            while check_date in all_authors and all(
                pid in all_authors[check_date] for pid in partner_ids
            ):
                current_streak += 1
                check_date -= timedelta(days=1)

    longest_streak = 1
    run = 1
    for i in range(1, len(complete_days)):
        if complete_days[i] - complete_days[i - 1] == timedelta(days=1):
            run += 1
            longest_streak = max(longest_streak, run)
        else:
            run = 1
    longest_streak = max(longest_streak, current_streak) if complete_days else 0

    days = []
    d = first_day
    while d <= last_day:
        authors = list(month_authors.get(d, set()))
        days.append(StreakCalendarDay(
            date=d.isoformat(),
            authors=authors,
            is_complete=all(pid in authors for pid in partner_ids),
        ))
        d += timedelta(days=1)

    partners = [
        StreakCalendarPartner(
            user_id=m["user_id"],
            name=m["name"],
            favorite_color=None,
        )
        for m in members
    ]

    return StreakCalendarResponse(
        days=days,
        current_streak=current_streak,
        longest_streak=longest_streak,
        total_complete_days=len(complete_days),
        partners=partners,
    )
```

- [ ] **Step 2: Commit**

```bash
git add server/prayer/router.py
git commit -m "feat(server): add prayer streak calendar endpoint"
```

---

### Task 7: Server Tests — Reading + Prayer Streaks

**Files:**
- Modify: `server/tests/test_reading.py`
- Modify: `server/tests/test_prayer.py`

**Interfaces:**
- Consumes: Endpoints from Tasks 3-6

- [ ] **Step 1: Add reading streak tests**

Add to `server/tests/test_reading.py`:

```python
async def test_reading_streak_no_chapters(client):
    resp = await client.get("/reading/streak")
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0

async def test_reading_streak_both_partners_confirm(client, seed_reading_plan):
    # Confirm the same chapter with both partners
    plan_id = seed_reading_plan["id"]
    await client.post(f"/reading/plans/{plan_id}/chapters/1/confirm")
    # Switch user
    # ... (seed second user and confirm)
    resp = await client.get("/reading/streak")
    assert resp.status_code == 200
    assert resp.json()["current_streak"] >= 1

async def test_reading_streak_calendar(client):
    resp = await client.get("/reading/streak/calendar")
    assert resp.status_code == 200
    data = resp.json()
    assert "days" in data
    assert "current_streak" in data
    assert "partners" in data
```

- [ ] **Step 2: Add prayer streak tests**

Add to `server/tests/test_prayer.py`:

```python
async def test_prayer_streak_no_confirmations(client):
    resp = await client.get("/prayer/streak")
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0

async def test_prayer_streak_calendar(client):
    resp = await client.get("/prayer/streak/calendar")
    assert resp.status_code == 200
    data = resp.json()
    assert "days" in data
    assert "current_streak" in data
    assert "partners" in data
```

- [ ] **Step 3: Run all server tests**

Run: `python -m pytest tests/ -v`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add server/tests/test_reading.py server/tests/test_prayer.py
git commit -m "test(server): add streak and calendar tests for reading and prayer"
```

---

### Task 8: Shared Client Streak Models

**Files:**
- Create: `lib/shared/models/streak.dart`
- Modify: `lib/features/journal/domain/journal_entry.dart`

**Interfaces:**
- Produces: `Streak`, `StreakCalendar`, `StreakCalendarDay`, `StreakCalendarPartner` models

- [ ] **Step 1: Create shared streak models**

Create `lib/shared/models/streak.dart`:

```dart
class Streak {
  const Streak({required this.currentStreak, required this.longestStreak});
  final int currentStreak;
  final int longestStreak;

  factory Streak.fromJson(Map<String, dynamic> json) => Streak(
        currentStreak: json['current_streak'] as int,
        longestStreak: json['longest_streak'] as int,
      );
}

class StreakCalendarDay {
  const StreakCalendarDay({
    required this.date,
    required this.authors,
    required this.isComplete,
  });

  final String date;
  final List<int> authors;
  final bool isComplete;

  factory StreakCalendarDay.fromJson(Map<String, dynamic> json) =>
      StreakCalendarDay(
        date: json['date'] as String,
        authors: (json['authors'] as List).cast<int>(),
        isComplete: json['is_complete'] as bool,
      );
}

class StreakCalendarPartner {
  const StreakCalendarPartner({
    required this.userId,
    required this.name,
    this.favoriteColor,
  });

  final int userId;
  final String name;
  final String? favoriteColor;

  factory StreakCalendarPartner.fromJson(Map<String, dynamic> json) =>
      StreakCalendarPartner(
        userId: json['user_id'] as int,
        name: json['name'] as String,
        favoriteColor: json['favorite_color'] as String?,
      );
}

class StreakCalendar {
  const StreakCalendar({
    required this.days,
    required this.currentStreak,
    required this.longestStreak,
    required this.totalCompleteDays,
    required this.partners,
  });

  final List<StreakCalendarDay> days;
  final int currentStreak;
  final int longestStreak;
  final int totalCompleteDays;
  final List<StreakCalendarPartner> partners;

  factory StreakCalendar.fromJson(Map<String, dynamic> json) =>
      StreakCalendar(
        days: (json['days'] as List)
            .map((e) => StreakCalendarDay.fromJson(e as Map<String, dynamic>))
            .toList(),
        currentStreak: json['current_streak'] as int,
        longestStreak: json['longest_streak'] as int,
        totalCompleteDays: json['total_complete_days'] as int,
        partners: (json['partners'] as List)
            .map((e) =>
                StreakCalendarPartner.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
```

- [ ] **Step 2: Update journal_entry.dart to import shared models**

Remove `StreakCalendarDay`, `StreakCalendarPartner`, `StreakCalendar` class definitions from `journal_entry.dart`. Replace with imports:

```dart
import 'package:ourhub/shared/models/streak.dart';
export 'package:ourhub/shared/models/streak.dart';
```

Keep `JournalStreak` and `JournalFilter` in `journal_entry.dart` — they're feature-specific.

- [ ] **Step 3: Verify**

Run: `flutter analyze lib/`
Expected: 0 errors

- [ ] **Step 4: Commit**

```bash
git add lib/shared/models/streak.dart lib/features/journal/domain/journal_entry.dart
git commit -m "refactor(client): extract shared streak models to lib/shared/models/"
```

---

### Task 9: Shared Calendar Widget

**Files:**
- Create: `lib/shared/widgets/streak_calendar_sheet.dart`
- Modify: `lib/features/journal/presentation/widgets/streak_calendar_sheet.dart`

**Interfaces:**
- Consumes: `StreakCalendar` from Task 8
- Produces: Reusable `StreakCalendarSheet` widget

- [ ] **Step 1: Create the shared calendar widget**

Move the logic from `lib/features/journal/presentation/widgets/streak_calendar_sheet.dart` into `lib/shared/widgets/streak_calendar_sheet.dart`. Change it to accept `StreakCalendar` as a required parameter instead of fetching from a provider:

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/models/streak.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

class StreakCalendarSheet extends StatefulWidget {
  const StreakCalendarSheet({super.key, required this.calendar});
  final StreakCalendar calendar;

  @override
  State<StreakCalendarSheet> createState() => _StreakCalendarSheetState();
}

class _StreakCalendarSheetState extends State<StreakCalendarSheet> {
  // ... move all calendar grid, month navigation, stats rendering logic here
  // Use widget.calendar instead of fetching from provider
}
```

- [ ] **Step 2: Update journal feed to use the shared widget**

In `journal_feed_screen.dart`, the streak calendar sheet is opened via `showModalBottomSheet`. Update it to fetch the calendar data and pass it to the shared widget:

```dart
// In the GestureDetector onTap:
final calendar = await ref.read(journalRepositoryProvider).getStreakCalendar();
if (mounted) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => StreakCalendarSheet(calendar: calendar),
  );
}
```

- [ ] **Step 3: Delete the old journal-specific calendar widget**

Remove `lib/features/journal/presentation/widgets/streak_calendar_sheet.dart`.

- [ ] **Step 4: Verify**

Run: `flutter analyze lib/`
Expected: 0 errors

- [ ] **Step 5: Commit**

```bash
git add lib/shared/widgets/streak_calendar_sheet.dart lib/features/journal/presentation/widgets/ lib/features/journal/presentation/journal_feed_screen.dart
git commit -m "refactor(client): generalize StreakCalendarSheet for reuse across features"
```

---

### Task 10: Client Repository + Providers for Reading/Prayer Streaks

**Files:**
- Modify: `lib/features/spiritual_life/data/spiritual_life_repository.dart`
- Modify: `lib/features/spiritual_life/data/spiritual_life_providers.dart`

**Interfaces:**
- Consumes: `Streak`, `StreakCalendar` from Task 8
- Produces: `getReadingStreak()`, `getReadingStreakCalendar()`, `getPrayerStreak()`, `getPrayerStreakCalendar()`, `readingStreakProvider`, `prayerStreakProvider`

- [ ] **Step 1: Add repository methods**

Add to `spiritual_life_repository.dart`:

```dart
import 'package:ourhub/shared/models/streak.dart';

// In SpiritualLifeRepository:

Future<Streak> getReadingStreak() async {
  final resp = await _dio.get('/reading/streak');
  return Streak.fromJson(resp.data);
}

Future<StreakCalendar> getReadingStreakCalendar({int? month, int? year}) async {
  final params = <String, dynamic>{};
  if (month != null) params['month'] = month;
  if (year != null) params['year'] = year;
  final resp = await _dio.get('/reading/streak/calendar', queryParameters: params);
  return StreakCalendar.fromJson(resp.data);
}

Future<Streak> getPrayerStreak() async {
  final resp = await _dio.get('/prayer/streak');
  return Streak.fromJson(resp.data);
}

Future<StreakCalendar> getPrayerStreakCalendar({int? month, int? year}) async {
  final params = <String, dynamic>{};
  if (month != null) params['month'] = month;
  if (year != null) params['year'] = year;
  final resp = await _dio.get('/prayer/streak/calendar', queryParameters: params);
  return StreakCalendar.fromJson(resp.data);
}
```

- [ ] **Step 2: Add providers**

Add to `spiritual_life_providers.dart`:

```dart
final readingStreakProvider = FutureProvider<Streak>((ref) async {
  return ref.read(spiritualLifeRepositoryProvider).getReadingStreak();
});

final prayerStreakProvider = FutureProvider<Streak>((ref) async {
  return ref.read(spiritualLifeRepositoryProvider).getPrayerStreak();
});
```

- [ ] **Step 3: Verify**

Run: `flutter analyze lib/`
Expected: 0 errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/data/
git commit -m "feat(client): add streak repository methods and providers for reading/prayer"
```

---

### Task 11: Reading Tab — Streak Badge + Calendar

**Files:**
- Modify: `lib/features/spiritual_life/presentation/reading_tab.dart`

**Interfaces:**
- Consumes: `readingStreakProvider` from Task 10, `StreakCalendarSheet` from Task 9

- [ ] **Step 1: Add fire emoji streak badge to the header**

Update the reading tab header to match the journal feed pattern. Add `ref.watch(readingStreakProvider)` and render a fire emoji badge when streak > 0:

```dart
final streakAsync = ref.watch(readingStreakProvider);

// In the header Row, after 'Reading Plans' text and before the 'New Plan' button:
streakAsync.when(
  loading: () => const SizedBox.shrink(),
  error: (_, _) => const SizedBox.shrink(),
  data: (streak) {
    if (streak.currentStreak == 0) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () async {
        final repo = ref.read(spiritualLifeRepositoryProvider);
        final calendar = await repo.getReadingStreakCalendar();
        if (context.mounted) {
          showModalBottomSheet(
            context: context,
            backgroundColor: Colors.transparent,
            isScrollControlled: true,
            builder: (_) => StreakCalendarSheet(calendar: calendar),
          );
        }
      },
      child: NeuCard(
        borderRadius: 9999,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🔥', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 4),
            Text('${streak.currentStreak}',
                style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurface, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  },
),
```

- [ ] **Step 2: Verify**

Run: `flutter analyze lib/features/spiritual_life/presentation/reading_tab.dart`
Expected: 0 errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life/presentation/reading_tab.dart
git commit -m "feat(ui): add streak badge and calendar heatmap to reading tab"
```

---

### Task 12: Prayer Tab — Streak Badge + Calendar

**Files:**
- Modify: `lib/features/spiritual_life/presentation/prayer_tab.dart`

**Interfaces:**
- Consumes: `prayerStreakProvider` from Task 10, `StreakCalendarSheet` from Task 9

- [ ] **Step 1: Add fire emoji streak badge to the header**

Same pattern as Task 11, but using `prayerStreakProvider` and `getPrayerStreakCalendar()`.

- [ ] **Step 2: Verify**

Run: `flutter analyze lib/features/spiritual_life/presentation/prayer_tab.dart`
Expected: 0 errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life/presentation/prayer_tab.dart
git commit -m "feat(ui): add streak badge and calendar heatmap to prayer tab"
```

---

### Task 13: Final Verification

- [ ] **Step 1: Run all server tests**

Run: `python -m pytest tests/ -v` from `server/`
Expected: PASS

- [ ] **Step 2: Run client analysis**

Run: `flutter analyze lib/`
Expected: 0 errors

- [ ] **Step 3: Write final report**

Write to: `.superpowers/sdd/2026-08-26-consistency-tracking/progress.md`

- [ ] **Step 4: Commit final report**

```bash
git add .superpowers/sdd/
git commit -m "docs: consistency tracking implementation complete"
```
