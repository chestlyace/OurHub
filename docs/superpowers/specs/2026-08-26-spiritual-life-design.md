# Spiritual Life Tab — Design

_Date: 2026-08-26_

A new top-level tab ("Spiritual") for managing the couple's shared spiritual
life. It has two sections: **Prayer** and **Reading**. Both sections follow a
shared pattern of *shared commitments* where two partners must each confirm
participation, with rescheduling of anything not completed by both.

This feature is a new backend subsystem (new tables, routers, migrations) plus
a new frontend feature and a new nav tab. It is **Approach A (lazy/virtual
occurrences)** — occurrences and "missed" status are derived at read time; no
background job runner is introduced.

---

## 1. Requirements & decisions (settled)

- **Dual-confirm scope:** only *scheduled prayer occurrences* require BOTH
  partners to confirm. Prayer points are simpler shared intentions either
  partner may mark done individually.
- **Reading unit:** one unit per *chapter*. Each chapter requires both partners
  to confirm. A missed chapter is rescheduled.
- **Reschedule trigger:** a scheduled occurrence is **auto-missed** when its
  confirmation window closes without both confirmations; then **either** partner
  may manually pick a new date/time to reschedule it.
- **Confirmation window (prayer):** closes at `due_at + grace_minutes` (default
  60). Before that, both must confirm; after, it auto-misses.
- **Notifications:** local-only for v1 (per-device `LocalReminderService`),
  **server push deferred**. The server stores `reminder_enabled` flags so push
  can be layered on later with no schema change.
- **Reading cadence:** couple picks a **start date AND end date**; chapters are
  spread evenly across the span (clamped to shorter months, mirroring the goals
  feature). A missed chapter reschedules just that chapter; subsequent due dates
  stay as originally computed unless the couple edits the plan.

---

## 2. Backend data model (Postgres)

Appended to `server/db/migrate.py` `MIGRATION_SQL`. All tables are
`couple_id`-scoped and cascade-delete with their couple.

```sql
-- Simple shared prayer intentions; either partner may mark done.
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

-- Recurring prayer schedule. weekdays is an array of 0..6 (Mon..Sun).
CREATE TABLE IF NOT EXISTS prayer_schedules (
    id            BIGSERIAL PRIMARY KEY,
    couple_id     BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    created_by    BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title         TEXT NOT NULL,
    weekdays      INT[] NOT NULL,
    time          TIME NOT NULL,
    grace_minutes INT NOT NULL DEFAULT 60,
    reminder_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_weekdays CHECK (weekdays <@ ARRAY[0,1,2,3,4,5,6])
);
CREATE INDEX IF NOT EXISTS idx_prayer_schedules_couple
    ON prayer_schedules(couple_id, created_at DESC);

-- One row per occurrence, lazily created on first action for that date.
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

-- Reading plan. source_type in ('bible','book').
CREATE TABLE IF NOT EXISTS reading_plans (
    id              BIGSERIAL PRIMARY KEY,
    couple_id       BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    created_by      BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title           TEXT NOT NULL,
    source_type     TEXT NOT NULL,
    total_chapters  INT NOT NULL,
    start_date      DATE NOT NULL,
    end_date        DATE NOT NULL,
    reminder_enabled BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_source_type CHECK (source_type IN ('bible','book')),
    CONSTRAINT chk_reading_dates CHECK (end_date >= start_date),
    CONSTRAINT chk_total_chapters CHECK (total_chapters > 0)
);
CREATE INDEX IF NOT EXISTS idx_reading_plans_couple
    ON reading_plans(couple_id, created_at DESC);

-- One row per chapter, materialized at plan creation (finite).
CREATE TABLE IF NOT EXISTS reading_chapters (
    id                   BIGSERIAL PRIMARY KEY,
    plan_id              BIGINT NOT NULL REFERENCES reading_plans(id) ON DELETE CASCADE,
    chapter_number       INT NOT NULL,
    due_date             DATE NOT NULL,
    a_user_id            BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    b_user_id            BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    a_done               BOOLEAN NOT NULL DEFAULT FALSE,
    b_done               BOOLEAN NOT NULL DEFAULT FALSE,
    rescheduled_due_date DATE,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (plan_id, chapter_number)
);
CREATE INDEX IF NOT EXISTS idx_reading_chapters_plan
    ON reading_chapters(plan_id, chapter_number);
```

### Partner identity (A vs B)

The server derives A/B from `couple_members` row order: the member with the
lower `user_id` is A, the higher is B. The current user is known from the auth
token. A `/confirm` call flips that user's slot (`a_done` or `b_done`). The
frontend never renders or reasons about "A"/"B" labels — it shows "You" and
"Partner" based on `current_user_id` vs the two stored ids.

### Status derivation (read time, no job)

`effective_due_at = COALESCE(rescheduled_due_at, due_at)` (prayer) /
`COALESCE(rescheduled_due_date, due_date)` (reading). An item is **missed**
when `effective_due_at < now` **and** not both done. Otherwise: if both done →
`done`; if `rescheduled` → `rescheduled`; else `pending`. The confirmation row
for a prayer occurrence is created lazily on first confirm/reschedule so that
reschedule can be initiated even before anyone has confirmed.

### Reading due-date spread

Spread `total_chapters` across `[start_date, end_date]` by computing an even
step in days (`span_days / (total_chapters - 1)`, clamped to month lengths) so
chapter N's `due_date = start_date + N*step`, clamped to the end date on
shorter months (same clamping convention as the goals feature's monthly
reminder).

---

## 3. Backend API

New routers `server/prayer/router.py` and `server/reading/router.py`, both
registering with `APIRouter(prefix="/prayer", ...)` / `"/reading"`. Register in
`server/main.py`. Pydantic schemas added to `server/models.py`.

Shared helper pattern (mirrors `goals/router.py`): `_get_couple_id(db, user)`,
`_partner_ids(couple_id)` returning `(a_user_id, b_user_id, current_role)`.

### Prayer endpoints

| Method | Path | Purpose |
|---|---|---|
| POST | `/prayer/points` | add point. body `{title, note?}` |
| GET | `/prayer/points` | list couple's points (newest first) |
| PATCH | `/prayer/points/{id}` | `{title?, note?, done?}` |
| DELETE | `/prayer/points/{id}` | delete point |
| POST | `/prayer/schedules` | `{title, weekdays[], time "HH:MM", grace_minutes?}` |
| GET | `/prayer/schedules` | list schedules + rule |
| GET | `/prayer/schedules/{id}/occurrences?from=YYYY-MM-DD&to=YYYY-MM-DD` | **generated** occurrences in range, each with status + a_done/b_done + effective due |
| POST | `/prayer/schedules/{id}/occurrences/{date}/confirm` | current user confirms |
| POST | `/prayer/schedules/{id}/occurrences/{date}/reschedule` | `{to: ISO datetime}` |
| POST | `/prayer/schedules/{id}/reminder` | `{enabled: bool}` |

### Reading endpoints

| Method | Path | Purpose |
|---|---|---|
| POST | `/reading/plans` | `{title, source_type, total_chapters, start_date, end_date}` → materializes chapters |
| GET | `/reading/plans` | list plans + progress (`done_chapters / total_chapters`) |
| GET | `/reading/plans/{id}` | plan detail + ordered chapter list with per-chapter status |
| PATCH | `/reading/plans/{id}` | edit dates/chapters (re-spreads due dates) |
| DELETE | `/reading/plans/{id}` | delete plan + chapters |
| POST | `/reading/plans/{id}/chapters/{n}/confirm` | current user confirms chapter |
| POST | `/reading/plans/{id}/chapters/{n}/reschedule` | `{to: YYYY-MM-DD}` |
| POST | `/reading/plans/{id}/reminder` | `{enabled: bool}` |

**Occurrence list generation:** for each date in `[from, to]`, if the weekday
is in `weekdays`, emit an occurrence keyed by `occurrence_date`. Overlay any
existing `prayer_confirmations` row (create-on-read view only; do not insert).
Status derived per the rule above.

**Couple isolation:** every query joins/filters by `couple_id` derived from the
caller; a user can never read or write another couple's rows (mirrors goals).

---

## 4. Frontend (Flutter + Riverpod)

Replace the two dead stubs (`lib/features/prayer`, `lib/features/reading`) with
a single feature folder `lib/features/spiritual_life/`:

```
lib/features/spiritual_life/
  domain/
    prayer_point.dart
    prayer_schedule.dart        (+ PrayerOccurrence, OccurrenceStatus)
    reading_plan.dart           (+ ReadingChapter, ChapterStatus)
  data/
    spiritual_life_repository.dart
    spiritual_life_providers.dart
  presentation/
    spiritual_life_screen.dart   (tab root; inner TabBar: Prayer | Reading)
    prayer_tab.dart
    reading_tab.dart
    prayer_schedule_card.dart
    reading_plan_card.dart
    occurrence_row.dart           (dual-confirm circles + status pill)
```

### Nav integration
- `HomeShell._screens`: append `SpiritualLifeScreen()` (5th screen).
- `GlassNavBar._items`: append `_NavItem(Icons.volunteer_activism, 'Spiritual')`.

### Prayer tab
- **Prayer points:** list of `NeuCard`s (title, "Added by X"), a `NeuToggle`
  either partner taps to mark done, an "Add intention" affordance.
- **Prayer schedule:** list of schedules (weekday chips + time). A schedule
  expands to an occurrences view — each upcoming/past slot shows a status pill
  (pending / ✅ both done / ⚠️ missed / ↻ rescheduled) and two check-circles
  ("You", "Partner"). Tapping your circle confirms; a missed slot exposes a
  "Reschedule" date/time picker any partner can use.

### Reading tab
- List of plans (title, progress = both-confirmed chapters / total). Tap →
  chapter list with due dates, dual-confirm circles per chapter, reschedule on
  miss. Add-plan flow: pick `bible`/`book`, enter title + total chapters +
  start/end dates (due dates spread evenly).

---

## 5. Notifications

Extend `lib/core/services/reminder_service.dart` (`LocalReminderService`):
- `scheduleForPrayerSchedule(schedule)` — one repeating local notification per
  schedule at its weekday+time.
- `scheduleForReadingPlan(plan)` — one repeating daily notification across the
  plan's active window.
- `cancelForPrayerSchedule` / `cancelForReadingPlan` mirror the goal/event
  cancel helpers.
- Notification id space: reserve offsets (`prayer_*`, `reading_*`) so they never
  collide with goal (base) or event (`1000000+`) ids.

Server stores `reminder_enabled` flags so **server push (FCM/web-push) can be
added later** without a schema migration. On app open, the UI surfaces
freshly-missed items prominently (no background job exists yet to push a missed
alert).

---

## 6. Testing

- **Backend** `server/tests/test_prayer.py`, `server/tests/test_reading.py`
  (mirror `test_goals.py` fixtures/conftest):
  - create/list for points, schedules, plans.
  - dual-confirm requirement: one confirm ≠ done; both → done.
  - missed derivation at read time (occurrence past window, not both done).
  - reschedule moves `effective_due_at`/due_date and flips status.
  - couple isolation (cannot read other couple's rows).
  - reading chapter materialization count == total_chapters; due-date spread
    bounds.
- **Frontend**: repository + provider tests mirroring goals; one widget test
  for the Prayer|Reading tab toggle.

---

## 7. Out of scope (explicit)

- FCM / web-push server notifications (flagged for later).
- Historical prayer streaks / analytics.
- Sharing prayer points or plans across couples.
- Editing a prayer schedule's weekdays retroactively affecting past
  occurrences (past occurrences are frozen; only future generation changes).

---

## 8. Rollout

1. Append the 5 tables + indexes to `MIGRATION_SQL` (auto-runs on boot).
2. Add Pydantic schemas + two routers; register in `main.py`.
3. Backend tests green.
4. Frontend: domain entities, repository, providers, screens; nav tab.
5. Notification extensions + id-space offsets.
6. Frontend tests green; manual smoke of Prayer + Reading flows.
