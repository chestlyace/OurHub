# Spiritual Life Feature — UI Refinement & Logic Fixes

**Date**: 2026-08-26
**Status**: Approved
**Scope**: UI uniformity with existing app patterns + backend logic fixes

---

## Problem

The spiritual life feature (prayer + reading) has a complete backend and data layer but its UI looks like a prototype compared to the polished Goals and Journal screens. Key issues:

- Bare header ("Spiritual" text) vs the styled top bar in Goals/Journal
- Default Material TabBar vs the neumorphic pill segmented control pattern
- Prayer points use single-toggle `done` instead of per-partner `a_done`/`b_done`
- No empty states
- Creation forms are bare dialogs or missing entirely
- Progress bars use Material `LinearProgressIndicator` instead of NeuWell pattern
- No delete UI for prayer points

---

## Design Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Prayer point confirmation | `a_done` / `b_done` (both partners required) | Matches user spec: "both players have to mark the prayer as done" |
| Creation flow | Bottom sheet forms | Matches quality of Goal form screen |
| Tab bar style | NeuWell pill segmented control | Matches Goals filter pattern |
| Progress bar style | NeuWell extruded track | Matches Goals progress bar |

---

## 1. Header + Tab Bar (`spiritual_life_screen.dart`)

Replace the current bare header and Material TabBar.

### Header
- Row with NeuCard circle avatar (icon: `Icons.volunteer_activism`, size 24) + "Spiritual Life" display text
- Top padding: `SizedBox(height: 60)` + horizontal 20 (matching Goals)
- Optional StreakBadge on the right (reuse existing streak provider)

### Tab Bar
- Replace `TabBar` with a `NeuWell(borderRadius: 9999, padding: EdgeInsets.all(4))` wrapping a `Row` of 2 `Expanded` segments
- Each segment: "Prayer" / "Reading" text
- Active segment: `NeuColors.surfaceContainerHigh` background + `NeuShadows.extrudedSmall()` + bold weight
- Inactive segment: transparent + normal weight
- Use `DefaultTabController` still, but drive the active index from state to sync with the segmented control

### Body
- Replace `TabBarView` with `IndexedStack` inside the `Column` (same pattern as HomeShell)
- Or keep `TabBarView` but wrap content properly

### Files changed
- `lib/features/spiritual_life/presentation/spiritual_life_screen.dart`

---

## 2. Prayer Tab (`prayer_tab.dart`)

### Layout
```
Prayer Points section
  - Header row: "Prayer Points" headline + FAB (NeuButton, circle, Icons.add)
  - Empty state (NeuWell): icon + "No prayer points yet" message
  - List of PrayerPointCard widgets

Prayer Schedules section
  - Header row: "Prayer Schedules" headline + "+" add button
  - Empty state (NeuWell): icon + "No schedules yet" message
  - List of PrayerScheduleCard widgets
```

### PrayerPointCard (new widget or inline in prayer_tab)
- NeuCard with padding 16
- Title (headlineSm, onSurface)
- Optional note (bodyMd, onSurfaceVariant)
- "Added by {authorName}" (labelCaps, fontSize 13, onSurfaceVariant)
- Row of two confirmation circles: "You" + "Partner" (same pattern as OccurrenceRow)
- Each circle: `Icons.check_circle` (primary) or `Icons.circle_outlined` (onSurfaceVariant)
- Tap on own circle toggles own `a_done`/`b_done` via provider
- Long-press or swipe for delete option

### Add Prayer Point Bottom Sheet
- `showModalBottomSheet` with dark background styling
- Title TextField with `InputDecoration(hintText: 'What to pray for?')`
- Optional note TextField
- "Add" NeuPillButton at bottom
- Calls `prayerPointsProvider.notifier.add(title, note: note)`

### Prayer Schedule Card (existing, refined)
- NeuCard with padding 16
- Title + time in a Row (existing pattern, keep)
- Weekday chips: Replace Material `Chip` with neumorphic styled chips (NeuWell or custom container with border)
- Occurrence rows: Keep existing OccurrenceRow widget (already correct pattern)
- Reminder toggle: Add NeuToggle for `reminderEnabled` in the card header

### Add Prayer Schedule Bottom Sheet (new)
- Title TextField
- Weekday selector: Row of 7 neumorphic toggle circles (M T W T F S S), each togglable
- Time picker: Tap to open Material TimePicker, display selected time
- Grace minutes: TextField or slider (default 60)
- Reminder toggle: NeuToggle
- "Create" NeuPillButton
- Calls `prayerSchedulesProvider.notifier.create(title, weekdays, time)`

### Files changed
- `lib/features/spiritual_life/presentation/prayer_tab.dart`
- `lib/features/spiritual_life/presentation/prayer_schedule_card.dart` (minor: weekday chip styling + reminder toggle)
- New: `lib/features/spiritual_life/presentation/prayer_point_card.dart` (extract from prayer_tab)
- New: `lib/features/spiritual_life/presentation/add_prayer_point_sheet.dart`
- New: `lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart`

---

## 3. Reading Tab (`reading_tab.dart`)

### Layout
```
Reading Plans section
  - Header row: "Reading Plans" headline + "+" add button
  - Empty state (NeuWell): icon + "No reading plans yet" message
  - List of ReadingPlanCard widgets
```

### ReadingPlanCard (existing, refined)
- NeuCard with padding 16
- Title (headlineSm) + progress text "X/Y" (labelCaps) in header row
- Progress bar: Replace `LinearProgressIndicator` with NeuWell track + FractionallySizedBox fill (matching Goals pattern)
- Expandable chapter list (keep existing toggle)
- Chapter rows: Use NeuWell or subtle NeuCard for each row instead of flat Row
- Per-partner check circles (You/Partner) — keep existing pattern
- Status badge: Keep existing container with colored border
- Reschedule button: Keep for missed chapters

### Add Reading Plan Bottom Sheet (replace current dialog)
- Title TextField
- Source type: NeuWell segmented toggle ("Bible" / "Book")
- Total chapters: Number input
- Start date: Tap to open DatePicker
- End date: Tap to open DatePicker (validated >= start)
- Show calculated info: "{N} chapters over {M} days ({K}/day)"
- Reminder toggle: NeuToggle
- "Create" NeuPillButton
- Calls `readingPlansProvider.notifier.create(...)` with proper dates and source type

### Files changed
- `lib/features/spiritual_life/presentation/reading_tab.dart`
- `lib/features/spiritual_life/presentation/reading_plan_card.dart` (progress bar + chapter row styling)
- New: `lib/features/spiritual_life/presentation/add_reading_plan_sheet.dart`

---

## 4. Backend / Logic Changes

### 4a. Prayer Points → per-partner confirmation

**DB migration** (`server/db/migrate.py`):
```sql
ALTER TABLE prayer_points ADD COLUMN IF NOT EXISTS a_user_id BIGINT REFERENCES users(id);
ALTER TABLE prayer_points ADD COLUMN IF NOT EXISTS b_user_id BIGINT REFERENCES users(id);
ALTER TABLE prayer_points ADD COLUMN IF NOT EXISTS a_done BOOLEAN DEFAULT FALSE;
ALTER TABLE prayer_points ADD COLUMN IF NOT EXISTS b_done BOOLEAN DEFAULT FALSE;
```

Backfill for existing rows: set `a_user_id`/`b_user_id` from `couple_members`, set `a_done`/`b_done` from current `done` value.

Keep `done` column for backward compatibility or drop it after migration.

**Server changes** (`server/prayer/router.py`):
- `create_prayer_point`: Also insert `a_user_id`/`b_user_id` from partner IDs
- `list_prayer_points`: Return `a_done`, `b_done`, `a_user_id`, `b_user_id` in response
- `update_prayer_point`: Set current user's done flag (`a_done` or `b_done`) instead of global `done`
- Add `delete` already exists — verify it works

**Model changes** (`server/models.py`):
- `PrayerPointResponse`: Add `a_done`, `b_done` fields (keep `done` as computed: `a_done and b_done`)

**Client changes**:
- `PrayerPoint` model: Add `aDone`, `bDone` fields, keep `done` as computed getter
- `PrayerPointUpdate`: Change `done` to target specific user
- Provider `toggle()`: Pass user ID to determine which flag to toggle
- UI: Show two circles instead of single toggle

### 4b. Prayer schedule creation UI wiring

No server changes needed — the endpoint exists. Wire the new bottom sheet form to `PrayerSchedulesNotifier.create()`.

### 4c. Reading plan creation UI wiring

No server changes needed — the endpoint exists. Wire the new bottom sheet form to `ReadingPlansNotifier.create()` with proper `sourceType`, `startDate`, `endDate` params.

### 4d. Delete prayer points

Server endpoint `DELETE /prayer/points/{point_id}` already exists. Add UI trigger:
- Long-press on prayer point card → show delete confirmation
- Or swipe-to-dismiss with red delete action

### 4e. Reminder permission

`flutter_local_notifications` permission is already requested in `reminder_service.dart` `init()` which is called at app startup. No additional changes needed.

---

## 5. Shared Patterns to Extract

### Weekday Selector Widget
Used in both prayer schedule creation and potentially future features.
- Row of 7 neumorphic circles/chips
- Each shows day abbreviation (M T W T F S S)
- Toggle on/off with visual feedback
- Returns `List<int>` of selected weekday indices (0=Mon, 6=Sun)

### Neumorphic Progress Bar
Already exists in Goals. Extract to shared widget or copy the pattern:
```dart
NeuWell(
  borderRadius: 9999,
  child: ClipRRect(
    borderRadius: BorderRadius.circular(9999),
    child: SizedBox(
      height: 8,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: progress / 100,
        child: Container(
          decoration: BoxDecoration(
            color: NeuColors.primaryContainer,
            boxShadow: [BoxShadow(color: ..., blurRadius: 6)],
          ),
        ),
      ),
    ),
  ),
)
```

### Confirmation Row (You/Partner)
Already exists as `OccurrenceRow._check()`. Extract to shared widget for reuse in prayer points and reading chapters.
- Row of two check circles with labels
- Each circle tappable by the respective partner

---

## 6. Testing

### Server tests
- Test prayer point creation with a_done/b_done
- Test prayer point toggle by each partner independently
- Test prayer point only shows as "done" when both confirm
- Test reading plan creation with source type and dates
- Test existing endpoints still work after migration

### Client verification
- `flutter analyze` passes
- `flutter test` passes
- Visual verification: spiritual life tab matches Goals/Journal styling

---

## Files Summary

### Modified
| File | Change |
|------|--------|
| `lib/features/spiritual_life/presentation/spiritual_life_screen.dart` | Header + tab bar redesign |
| `lib/features/spiritual_life/presentation/prayer_tab.dart` | Layout + empty states + FAB + bottom sheets |
| `lib/features/spiritual_life/presentation/prayer_schedule_card.dart` | Weekday chip styling + reminder toggle |
| `lib/features/spiritual_life/presentation/reading_tab.dart` | Layout + empty states + bottom sheet |
| `lib/features/spiritual_life/presentation/reading_plan_card.dart` | Progress bar + chapter row styling |
| `lib/features/spiritual_life/presentation/occurrence_row.dart` | Extract _check to reusable widget |
| `lib/features/spiritual_life/domain/prayer_point.dart` | Add a_done/b_done fields |
| `lib/features/spiritual_life/data/spiritual_life_repository.dart` | Update toggle to pass user-specific done |
| `lib/features/spiritual_life/data/spiritual_life_providers.dart` | Update toggle logic for per-partner |
| `server/db/migrate.py` | Add prayer_points a_done/b_done columns |
| `server/prayer/router.py` | Update create/list/update for per-partner |
| `server/models.py` | Update PrayerPointResponse |

### New
| File | Purpose |
|------|---------|
| `lib/features/spiritual_life/presentation/prayer_point_card.dart` | Extracted prayer point card widget |
| `lib/features/spiritual_life/presentation/add_prayer_point_sheet.dart` | Bottom sheet form |
| `lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart` | Bottom sheet form |
| `lib/features/spiritual_life/presentation/add_reading_plan_sheet.dart` | Bottom sheet form |
| `lib/shared/widgets/neu_weekday_selector.dart` | Reusable weekday picker |
| `lib/shared/widgets/confirmation_row.dart` | Reusable You/Partner check row |
| `lib/shared/widgets/neu_progress_bar.dart` | Reusable neumorphic progress bar |
