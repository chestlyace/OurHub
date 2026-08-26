# Consistency Tracking — Reading Plans & Prayer Schedules

## Overview

Add couple streaks, calendar heatmaps, and weekly completion percentages for reading plans and prayer schedules — mirroring the existing journal streak pattern.

## Goals

- Both partners can see their consistency at a glance (streak count in the tab header)
- Tap to open a full calendar heatmap showing which days were completed
- Reuse the existing journal streak UI pattern (fire emoji badge + StreakCalendarSheet)
- Minimal schema changes — only what's necessary

## Current State

| Feature | Streak-ready? | Calendar-ready? | Gap |
|---------|--------------|-----------------|-----|
| Journal | ✅ Full implementation | ✅ Full implementation | Reference pattern |
| Prayer | ✅ Query possible | ✅ `occurrence_date` usable | Needs server endpoints + client |
| Reading | ❌ No completion timestamp | ❌ No completion timestamp | Needs schema change + server + client |

## Design

### 1. Schema Change — Reading

Add `confirmed_at TIMESTAMPTZ` to `reading_chapters`:

```sql
ALTER TABLE reading_chapters ADD COLUMN confirmed_at TIMESTAMPTZ;
```

Populated in `confirm_chapter` endpoint when `a_done` or `b_done` is set to `true`. This records *when* the chapter was completed, enabling date-based streak queries.

**Migration:** Idempotent `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` in `server/db/migrate.py`.

### 2. Streak Definition

A day is "complete" for a feature when **at least one item** has **both partners confirmed** on that day:

- **Reading:** At least one chapter has `a_done AND b_done` AND `DATE(confirmed_at) = target_date`
- **Prayer:** At least one schedule has a confirmation with `a_done AND b_done` AND `occurrence_date = target_date`

`current_streak`: Consecutive complete days ending at today (or yesterday if today isn't complete yet).

`longest_streak`: Longest run of consecutive complete days in the history.

### 3. Server Endpoints (4 new)

#### `GET /reading/streak`

**Response:**
```json
{
  "current_streak": 5,
  "longest_streak": 12
}
```

**Query logic:**
1. Fetch all `(DATE(confirmed_at), author_id)` pairs from `reading_chapters` where `a_done AND b_done`
2. Group by date → identify complete days (both partner user_ids present)
3. Count consecutive complete days backwards from today
4. Find longest consecutive run

#### `GET /reading/streak/calendar?month=&year=`

**Response:**
```json
{
  "days": [
    { "date": "2026-08-01", "authors": [1, 2], "is_complete": true },
    { "date": "2026-08-02", "authors": [1],    "is_complete": false }
  ],
  "current_streak": 5,
  "longest_streak": 12,
  "total_complete_days": 18,
  "partners": [
    { "user_id": 1, "name": "Alice", "favorite_color": "#FF6B6B" },
    { "user_id": 2, "name": "Bob",   "favorite_color": "#4ECDC4" }
  ]
}
```

**Query logic:**
1. Compute first/last day of target month
2. Fetch all `reading_chapters` where `confirmed_at` is in that month, with `a_done`, `b_done`, `a_user_id`, `b_user_id`
3. For each chapter where both are done, bucket by `DATE(confirmed_at)`
4. For each day of the month, determine `authors` (list of user_ids who confirmed) and `is_complete`
5. Compute `current_streak` and `longest_streak` from the full history

#### `GET /prayer/streak`

Same response shape as reading. Query logic:
1. Fetch all `(occurrence_date, a_user_id, b_user_id)` from `prayer_confirmations` where `a_done AND b_done`
2. Group by date → identify complete days
3. Count consecutive complete days

#### `GET /prayer/streak/calendar?month=&year=`

Same response shape as reading calendar. Query logic:
1. Fetch all `prayer_confirmations` for the target month
2. For each day, determine which schedules had both partners confirm
3. Build calendar days array

### 4. Pydantic Models (Server)

Reuse the existing journal streak models in `server/models.py`:

```python
# Already exists — reuse for reading and prayer
class JournalStreakResponse(BaseModel):
    current_streak: int
    longest_streak: int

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

Rename or alias these to be generic (e.g., `StreakResponse`, `StreakCalendarResponse`) or keep the `Journal` prefix and reuse them directly. Both approaches work — keeping the prefix is simpler (no rename), adding aliases is cleaner.

### 5. Client — Shared Streak Models

Move `StreakCalendarDay`, `StreakCalendarPartner`, `StreakCalendar` out of `journal_entry.dart` into `lib/shared/models/streak.dart`. The journal, reading, and prayer features all use the same models.

Keep `JournalStreak` in `journal_entry.dart` (it's feature-specific). Create `ReadingStreak` and `PrayerStreak` in their respective domain files, or just use a shared `Streak` model:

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
```

### 6. Client — Repository Methods

**Reading (`spiritual_life_repository.dart`):**
- `getStreak()` → `GET /reading/streak` → `Streak`
- `getStreakCalendar({month, year})` → `GET /reading/streak/calendar` → `StreakCalendar`

**Prayer (`spiritual_life_repository.dart`):**
- `getStreak()` → `GET /prayer/streak` → `Streak`
- `getStreakCalendar({month, year})` → `GET /prayer/streak/calendar` → `StreakCalendar`

### 7. Client — Providers

**Reading:**
```dart
final readingStreakProvider = FutureProvider<Streak>((ref) async {
  return ref.read(spiritualLifeRepositoryProvider).getReadingStreak();
});
```

**Prayer:**
```dart
final prayerStreakProvider = FutureProvider<Streak>((ref) async {
  return ref.read(spiritualLifeRepositoryProvider).getPrayerStreak();
});
```

### 8. Client — Shared Calendar Widget

Generalize `StreakCalendarSheet` to accept `StreakCalendar` as a required parameter:

```dart
class StreakCalendarSheet extends StatelessWidget {
  const StreakCalendarSheet({super.key, required this.calendar});
  final StreakCalendar calendar;
  // ... renders the same calendar grid, stats row, partner legend
}
```

The journal feed creates the sheet by fetching from `journalStreakProvider`. Reading and prayer tabs create it by fetching from their respective providers. The widget itself is data-driven — it doesn't know which feature it belongs to.

### 9. Client — UI Integration

#### Reading Tab Header
```
┌──────────────────────────────────────────┐
│  Reading Plans          🔥 5             │
│  [View All]  [Current Plan]              │
└──────────────────────────────────────────┘
```

Fire emoji badge appears when `currentStreak > 0`. Tap opens `StreakCalendarSheet`.

#### Prayer Tab Header
```
┌──────────────────────────────────────────┐
│  Prayer                🔥 3              │
│  [Schedules]  [Points]                   │
└──────────────────────────────────────────┘
```

Same pattern — fire emoji badge in the top bar, tap to open calendar.

### 10. Files Changed

| File | Change |
|------|--------|
| `server/db/migrate.py` | Add `confirmed_at` column to `reading_chapters` |
| `server/models.py` | Add alias models or reuse `JournalStreakResponse` |
| `server/reading/router.py` | Add `/reading/streak` + `/reading/streak/calendar` endpoints, populate `confirmed_at` in `confirm_chapter` |
| `server/prayer/router.py` | Add `/prayer/streak` + `/prayer/streak/calendar` endpoints |
| `lib/shared/models/streak.dart` | New — shared `Streak`, `StreakCalendar`, `StreakCalendarDay`, `StreakCalendarPartner` |
| `lib/features/journal/domain/journal_entry.dart` | Import shared models instead of defining locally |
| `lib/features/spiritual_life/domain/reading_plan.dart` | Add `ReadingStreak` or import shared `Streak` |
| `lib/features/spiritual_life/domain/prayer_schedule.dart` | Add `PrayerStreak` or import shared `Streak` |
| `lib/features/spiritual_life/data/spiritual_life_repository.dart` | Add `getReadingStreak`, `getReadingStreakCalendar`, `getPrayerStreak`, `getPrayerStreakCalendar` |
| `lib/features/spiritual_life/data/spiritual_life_providers.dart` | Add `readingStreakProvider`, `prayerStreakProvider` |
| `lib/shared/widgets/streak_calendar_sheet.dart` | New — generalized version (move from journal) |
| `lib/features/spiritual_life/presentation/reading_tab.dart` | Add fire emoji badge + calendar tap |
| `lib/features/spiritual_life/presentation/prayer_tab.dart` | Add fire emoji badge + calendar tap |
| `lib/features/journal/presentation/journal_feed_screen.dart` | Update to use shared calendar widget |
| `server/tests/test_reading.py` | Add streak + calendar tests |
| `server/tests/test_prayer.py` | Add streak + calendar tests |

## Testing

- Server: Streak computation with various date patterns (consecutive, gaps, single partner only)
- Server: Calendar heatmap with month boundaries
- Client: `flutter analyze` passes
- Manual: Streak badge shows in reading/prayer headers, calendar opens on tap
