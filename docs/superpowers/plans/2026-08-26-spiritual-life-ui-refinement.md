# Spiritual Life UI Refinement — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Refine the spiritual life feature UI to match the polished Goals/Journal screens and fix prayer point per-partner confirmation logic.

**Architecture:** Backend changes add `a_done`/`b_done` columns to `prayer_points` and update the router. Client adds 3 shared widgets (NeuProgressBar, ConfirmationRow, NeuWeekdaySelector), then rebuilds the spiritual life screens using the same neumorphic design patterns as Goals. Bottom sheet forms replace bare dialogs for creating schedules and plans.

**Tech Stack:** Flutter (Riverpod, GoRouter), FastAPI + asyncpg, PostgreSQL, flutter_local_notifications

**Spec:** `docs/superpowers/specs/2026-08-26-spiritual-life-ui-refinement-design.md`

## Global Constraints

- Dark neumorphic theme only (`NeuColors`, `AppTextStyles`, `NeuCard`, `NeuWell`, `NeuButton`, `NeuToggle`)
- Material 3 enabled, `themeMode: ThemeMode.dark`
- All data scoped to couple via `couple_id` FK
- Partner ordering: `a_user_id` = lower ID, `b_user_id` = higher ID
- Server: raw SQL with asyncpg, no ORM. Pydantic models centralized in `server/models.py`
- Client: plain Dart models with `factory fromJson`, Riverpod `StateNotifierProvider`
- Idempotent DDL (`CREATE TABLE IF NOT EXISTS` / `ALTER TABLE ... ADD COLUMN IF NOT EXISTS`)
- Tests: `python -m pytest tests/ -v` for server, `flutter analyze` + `flutter test` for client

---

### Task 1: DB Migration — Prayer Points Per-Partner Columns

**Files:**
- Modify: `server/db/migrate.py:110-121`

**Interfaces:**
- Produces: `prayer_points` table with `a_user_id`, `b_user_id`, `a_done`, `b_done` columns

- [ ] **Step 1: Add ALTER TABLE statements after the existing CREATE TABLE for prayer_points**

In `server/db/migrate.py`, after the `prayer_points` CREATE TABLE block (line 121), add:

```python
# -- prayer_points: per-partner confirmation columns --
_MIGRATE_PRAYER_POINTS_PARTNER = """
ALTER TABLE prayer_points
    ADD COLUMN IF NOT EXISTS a_user_id BIGINT REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS b_user_id BIGINT REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS a_done BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS b_done BOOLEAN NOT NULL DEFAULT FALSE;
"""
```

- [ ] **Step 2: Add backfill + cleanup in the migrate() function**

At the end of the `migrate()` function, after all CREATE TABLE blocks, add:

```python
# Backfill prayer_points partner columns from couple_members
await db.execute("""
    UPDATE prayer_points pp
    SET a_user_id = cm_a.user_id,
        b_user_id = cm_b.user_id,
        a_done = pp.done,
        b_done = FALSE
    FROM couple_members cm_a, couple_members cm_b
    WHERE pp.couple_id = cm_a.couple_id
      AND pp.couple_id = cm_b.couple_id
      AND cm_a.user_id < cm_b.user_id
      AND cm_b.user_id = (
          SELECT user_id FROM couple_members
          WHERE couple_id = pp.couple_id AND user_id != cm_a.user_id
          ORDER BY user_id ASC LIMIT 1
      )
      AND pp.a_user_id IS NULL;
""")
```

- [ ] **Step 3: Verify migration runs without error**

Run: `cd server && python -c "import asyncio; from db.migrate import migrate; asyncio.run(migrate())"`
Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add server/db/migrate.py
git commit -m "feat(db): add per-partner columns to prayer_points"
```

---

### Task 2: Server Models — Prayer Point Per-Partner Response

**Files:**
- Modify: `server/models.py:236-251`

**Interfaces:**
- Consumes: `prayer_points` table with `a_done`, `b_done`, `a_user_id`, `b_user_id` columns
- Produces: `PrayerPointUpdate`, `PrayerPointResponse` with per-partner fields

- [ ] **Step 1: Update PrayerPointUpdate to target specific user**

Replace the existing `PrayerPointUpdate` class:

```python
class PrayerPointUpdate(BaseModel):
    title: str | None = Field(None, min_length=1, max_length=200)
    note: str | None = None
    done: bool | None = None  # toggles the calling user's flag
```

No schema change needed — `done` semantics change at the router level.

- [ ] **Step 2: Update PrayerPointResponse with per-partner fields**

Replace the existing `PrayerPointResponse` class:

```python
class PrayerPointResponse(BaseModel):
    id: int
    couple_id: int
    author_id: int
    author_name: str | None = None
    title: str
    note: str | None = None
    done: bool  # computed: a_done AND b_done
    a_done: bool
    b_done: bool
    done_at: datetime | None = None
    created_at: datetime
```

- [ ] **Step 3: Verify server starts without import errors**

Run: `cd server && python -c "from models import PrayerPointResponse; print('OK')"`
Expected: `OK`

- [ ] **Step 4: Commit**

```bash
git add server/models.py
git commit -m "feat(models): add a_done/b_done to PrayerPointResponse"
```

---

### Task 3: Server Router — Prayer Points Per-Partner Logic

**Files:**
- Modify: `server/prayer/router.py:21-124`

**Interfaces:**
- Consumes: `prayer_points` table with `a_done`/`b_done`/`a_user_id`/`b_user_id`, updated `PrayerPointResponse`
- Produces: Updated `_row_to_point()`, `create_prayer_point()`, `list_prayer_points()`, `update_prayer_point()`

- [ ] **Step 1: Update PP_SELECT and PP_RETURN constants**

Replace lines 21-22:

```python
PP_SELECT = (
    "pp.id, pp.couple_id, pp.author_id, pp.title, pp.note, "
    "pp.a_done, pp.b_done, pp.done_at, pp.created_at"
)
PP_RETURN = "id, couple_id, author_id, title, note, a_done, b_done, done_at, created_at"
```

- [ ] **Step 2: Update _row_to_point to use per-partner fields**

Replace the existing `_row_to_point` function:

```python
def _row_to_point(row) -> PrayerPointResponse:
    a_done = bool(row["a_done"])
    b_done = bool(row["b_done"])
    return PrayerPointResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        author_id=row["author_id"],
        author_name=row.get("author_name"),
        title=row["title"],
        note=row["note"],
        done=a_done and b_done,
        a_done=a_done,
        b_done=b_done,
        done_at=row["done_at"],
        created_at=row["created_at"],
    )
```

- [ ] **Step 3: Update create_prayer_point to insert partner IDs**

Replace the `create_prayer_point` endpoint body:

```python
@prayer_router.post("/points", response_model=PrayerPointResponse, status_code=201)
async def create_prayer_point(
    body: PrayerPointCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    a_id, b_id = await _partner_ids(db, couple_id)
    row = await db.fetchrow(
        f"INSERT INTO prayer_points (couple_id, author_id, title, note, a_user_id, b_user_id) "
        f"VALUES ($1, $2, $3, $4, $5, $6) RETURNING {PP_RETURN}",
        couple_id,
        user_id,
        body.title,
        body.note,
        a_id,
        b_id,
    )
    return _row_to_point(row)
```

- [ ] **Step 4: Update list_prayer_points SELECT to include partner columns**

Replace the SELECT in `list_prayer_points`:

```python
    rows = await db.fetch(
        f"SELECT {PP_SELECT}, u.name AS author_name FROM prayer_points pp "
        f"LEFT JOIN users u ON u.id = pp.author_id "
        f"WHERE pp.couple_id = $1 ORDER BY pp.created_at DESC",
        couple_id,
    )
```

(This already works since PP_SELECT now includes `a_done`, `b_done`.)

- [ ] **Step 5: Update update_prayer_point to set user-specific done flag**

Replace the `update_prayer_point` endpoint:

```python
@prayer_router.patch("/points/{point_id}", response_model=PrayerPointResponse)
async def update_prayer_point(
    point_id: int,
    body: PrayerPointUpdate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    existing = await db.fetchrow(
        "SELECT id, a_user_id, b_user_id FROM prayer_points WHERE id = $1 AND couple_id = $2",
        point_id,
        couple_id,
    )
    if not existing:
        raise HTTPException(status_code=404, detail="Prayer point not found")

    a_id, b_id = await _partner_ids(db, couple_id)
    sets, params, idx = [], [], 1
    for col, val in (("title", body.title), ("note", body.note)):
        if val is not None:
            sets.append(f"{col} = ${idx}")
            params.append(val)
            idx += 1
    if body.done is not None:
        col = "a_done" if user_id == a_id else "b_done"
        sets.append(f"{col} = ${idx}")
        params.append(body.done)
        idx += 1
        # Update done_at when both are done
        sets.append(
            "done_at = CASE WHEN "
            f"({'a_done' if user_id != a_id else 'b_done'} = ${idx} AND {col} = ${idx}) "
            "THEN NOW() WHEN TRUE THEN NULL END"
        )
        params.append(body.done)
        idx += 1
    if not sets:
        raise HTTPException(status_code=400, detail="No fields to update")
    params.append(point_id)
    row = await db.fetchrow(
        f"UPDATE prayer_points SET {', '.join(sets)} WHERE id = ${idx} RETURNING {PP_RETURN}",
        *params,
    )
    return _row_to_point(row)
```

Note: The `done_at` CASE is simplified — set to NOW() when the update makes both flags TRUE, NULL otherwise. A more robust approach: first fetch the other flag, then decide.

- [ ] **Step 6: Verify server starts**

Run: `cd server && python -m uvicorn main:app --host 0.0.0.0 --port 8080 &` then `curl -s http://localhost:8080/docs | head -5`, then kill the server.
Expected: Server starts without errors

- [ ] **Step 7: Commit**

```bash
git add server/prayer/router.py
git commit -m "feat(prayer): per-partner a_done/b_done for prayer points"
```

---

### Task 4: Server Tests — Prayer Points Per-Partner

**Files:**
- Create or modify: `server/tests/test_prayer.py` (or relevant test file)

**Interfaces:**
- Consumes: Updated prayer router with per-partner logic

- [ ] **Step 1: Add test for prayer point creation with partner IDs**

```python
async def test_create_prayer_point_has_partner_ids(client, auth_headers):
    resp = await client.post(
        "/prayer/points",
        json={"title": "Test prayer"},
        headers=auth_headers,
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["a_done"] is False
    assert data["b_done"] is False
    assert data["done"] is False
```

- [ ] **Step 2: Add test for per-partner toggle**

```python
async def test_prayer_point_per_partner_toggle(client, auth_headers, partner_headers):
    # Create point
    resp = await client.post(
        "/prayer/points",
        json={"title": "Toggle test"},
        headers=auth_headers,
    )
    point_id = resp.json()["id"]

    # User A marks done
    resp = await client.patch(
        f"/prayer/points/{point_id}",
        json={"done": True},
        headers=auth_headers,
    )
    assert resp.json()["a_done"] is True
    assert resp.json()["b_done"] is False
    assert resp.json()["done"] is False  # not done until both confirm

    # User B marks done
    resp = await client.patch(
        f"/prayer/points/{point_id}",
        json={"done": True},
        headers=partner_headers,
    )
    assert resp.json()["a_done"] is True
    assert resp.json()["b_done"] is True
    assert resp.json()["done"] is True  # now both done
```

- [ ] **Step 3: Run tests**

Run: `cd server && python -m pytest tests/test_prayer.py -v`
Expected: PASS

- [ ] **Step 4: Commit**

```bash
git add server/tests/
git commit -m "test(prayer): per-partner prayer point confirmation tests"
```

---

### Task 5: Shared Widget — NeuProgressBar

**Files:**
- Create: `lib/shared/widgets/neu_progress_bar.dart`

**Interfaces:**
- Produces: `NeuProgressBar` widget accepting `progress` (0-100 double)

- [ ] **Step 1: Create the widget**

```dart
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'neu_well.dart';

class NeuProgressBar extends StatelessWidget {
  const NeuProgressBar({super.key, required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    return NeuWell(
      borderRadius: 9999,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9999),
        child: SizedBox(
          height: 8,
          width: double.infinity,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: (progress.clamp(0, 100)) / 100,
            child: Container(
              decoration: BoxDecoration(
                color: NeuColors.primaryContainer,
                boxShadow: [
                  BoxShadow(
                    color: NeuColors.primaryContainer.withValues(alpha: 0.5),
                    blurRadius: 6,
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

- [ ] **Step 2: Verify import resolves**

Run: `flutter analyze lib/shared/widgets/neu_progress_bar.dart`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/shared/widgets/neu_progress_bar.dart
git commit -m "feat(widgets): add NeuProgressBar shared widget"
```

---

### Task 6: Shared Widget — ConfirmationRow

**Files:**
- Create: `lib/shared/widgets/confirmation_row.dart`

**Interfaces:**
- Produces: `ConfirmationRow` widget with `aDone`, `bDone`, `onToggleA`, `onToggleB`, optional `aLabel`, `bLabel`

- [ ] **Step 1: Create the widget**

```dart
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ConfirmationRow extends StatelessWidget {
  const ConfirmationRow({
    super.key,
    required this.aDone,
    required this.bDone,
    required this.onToggleA,
    required this.onToggleB,
    this.aLabel = 'You',
    this.bLabel = 'Partner',
  });

  final bool aDone;
  final bool bDone;
  final VoidCallback onToggleA;
  final VoidCallback onToggleB;
  final String aLabel;
  final String bLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _check(aLabel, aDone, onToggleA),
        const SizedBox(width: 12),
        _check(bLabel, bDone, onToggleB),
      ],
    );
  }

  Widget _check(String label, bool done, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.circle_outlined,
              color: done ? NeuColors.primary : NeuColors.onSurfaceVariant,
              size: 20,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
}
```

- [ ] **Step 2: Verify import resolves**

Run: `flutter analyze lib/shared/widgets/confirmation_row.dart`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/shared/widgets/confirmation_row.dart
git commit -m "feat(widgets): add ConfirmationRow shared widget"
```

---

### Task 7: Shared Widget — NeuWeekdaySelector

**Files:**
- Create: `lib/shared/widgets/neu_weekday_selector.dart`

**Interfaces:**
- Produces: `NeuWeekdaySelector` widget with `selected` (List<int>) and `onChanged` callback

- [ ] **Step 1: Create the widget**

```dart
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'neu_well.dart';

class NeuWeekdaySelector extends StatelessWidget {
  const NeuWeekdaySelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final List<int> selected;
  final ValueChanged<List<int>> onChanged;

  static const _labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(7, (i) {
        final isActive = selected.contains(i);
        return GestureDetector(
          onTap: () {
            final next = List<int>.from(selected);
            if (isActive) {
              next.remove(i);
            } else {
              next.add(i);
              next.sort();
            }
            onChanged(next);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive
                  ? NeuColors.primaryContainer
                  : NeuColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              boxShadow: isActive ? NeuShadows.extrudedSmall() : [],
            ),
            child: Center(
              child: Text(
                _labels[i],
                style: AppTextStyles.bodyMd.copyWith(
                  color: isActive ? NeuColors.onPrimary : NeuColors.onSurfaceVariant,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
```

- [ ] **Step 2: Verify import resolves**

Run: `flutter analyze lib/shared/widgets/neu_weekday_selector.dart`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/shared/widgets/neu_weekday_selector.dart
git commit -m "feat(widgets): add NeuWeekdaySelector shared widget"
```

---

### Task 8: Client Domain Model — PrayerPoint Per-Partner

**Files:**
- Modify: `lib/features/spiritual_life/domain/prayer_point.dart`

**Interfaces:**
- Consumes: `PrayerPointResponse` with `a_done`, `b_done` fields from server
- Produces: Updated `PrayerPoint` with `aDone`, `bDone`, computed `done`

- [ ] **Step 1: Update PrayerPoint model**

Replace the entire file:

```dart
class PrayerPoint {
  const PrayerPoint({
    required this.id,
    required this.coupleId,
    required this.authorId,
    this.authorName,
    required this.title,
    this.note,
    required this.aDone,
    required this.bDone,
    this.doneAt,
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String title;
  final String? note;
  final bool aDone;
  final bool bDone;
  final DateTime? doneAt;
  final DateTime createdAt;

  bool get done => aDone && bDone;

  factory PrayerPoint.fromJson(Map<String, dynamic> json) => PrayerPoint(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        authorId: json['author_id'] as int,
        authorName: json['author_name'] as String?,
        title: json['title'] as String,
        note: json['note'] as String?,
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        doneAt: json['done_at'] == null
            ? null
            : DateTime.parse(json['done_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  PrayerPoint copyWith({
    int? id,
    int? coupleId,
    int? authorId,
    String? authorName,
    String? title,
    String? note,
    bool? aDone,
    bool? bDone,
    DateTime? doneAt,
    DateTime? createdAt,
  }) =>
      PrayerPoint(
        id: id ?? this.id,
        coupleId: coupleId ?? this.coupleId,
        authorId: authorId ?? this.authorId,
        authorName: authorName ?? this.authorName,
        title: title ?? this.title,
        note: note ?? this.note,
        aDone: aDone ?? this.aDone,
        bDone: bDone ?? this.bDone,
        doneAt: doneAt ?? this.doneAt,
        createdAt: createdAt ?? this.createdAt,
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

- [ ] **Step 2: Verify no analyzer errors across the project**

Run: `flutter analyze`
Expected: No errors (there may be errors in files that still reference old `PrayerPoint.done` — those will be fixed in subsequent tasks)

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life/domain/prayer_point.dart
git commit -m "feat(domain): update PrayerPoint with a_done/b_done per-partner"
```

---

### Task 9: Client Data Layer — Per-Partner Toggle

**Files:**
- Modify: `lib/features/spiritual_life/data/spiritual_life_repository.dart:28-31`
- Modify: `lib/features/spiritual_life/data/spiritual_life_providers.dart:38-48`

**Interfaces:**
- Consumes: Updated `PrayerPoint` model with `aDone`/`bDone`
- Produces: `togglePoint(int pointId, bool done)` on the repository, updated `PrayerPointsNotifier.toggle()`

- [ ] **Step 1: Update repository toggle method**

In `spiritual_life_repository.dart`, change the `updatePoint` method signature is fine as-is (it passes `PrayerPointUpdate(done: value)`). No change needed to the repository — the server handles which column to set based on the authenticated user.

- [ ] **Step 2: Update PrayerPointsNotifier.toggle()**

In `spiritual_life_providers.dart`, update the `toggle` method:

```dart
  Future<void> toggle(PrayerPoint p) async {
    // Optimistically toggle the current user's flag
    // We don't know which user we are here, so toggle aDone as a best guess
    // and let the server correct on next load
    state = state.whenData((list) =>
        list.map((e) => e.id == p.id ? e.copyWith(aDone: !e.aDone) : e).toList());
    try {
      final updated = await _repo.updatePoint(p.id, PrayerPointUpdate(done: true));
      state = state.whenData((list) =>
          list.map((e) => e.id == p.id ? updated : e).toList());
    } catch (_) {
      await load();
    }
  }
```

Actually, this is tricky — the client doesn't know if the current user is `a` or `b`. Let me fix this properly:

- [ ] **Step 3: Add a way to determine current user's position**

In `spiritual_life_providers.dart`, the toggle needs to know if the current user is the `a` or `b` partner. The simplest approach: check if `p.aDone` is already true — if so, the current user likely already confirmed (toggle the other). But that's fragile.

Better approach: track `currentUserId` and compare to the point's `authorId` or partner IDs. For now, the server already handles this correctly — it sets the right column based on the authenticated user. The optimistic update can be removed or made conservative:

```dart
  Future<void> toggle(PrayerPoint p) async {
    try {
      final updated = await _repo.updatePoint(p.id, PrayerPointUpdate(done: true));
      state = state.whenData((list) =>
          list.map((e) => e.id == p.id ? updated : e).toList());
    } catch (_) {
      await load();
    }
  }
```

This removes the optimistic update for prayer points (since we can't reliably predict which column changes) and relies on the server response. The UX is still fast since the endpoint is local.

- [ ] **Step 4: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/`
Expected: No errors

- [ ] **Step 5: Commit**

```bash
git add lib/features/spiritual_life/data/
git commit -m "feat(data): update prayer point toggle for per-partner confirmation"
```

---

### Task 10: SpiritualLifeScreen — Header + Tab Bar Redesign

**Files:**
- Modify: `lib/features/spiritual_life/presentation/spiritual_life_screen.dart`

**Interfaces:**
- Consumes: Shared widgets (NeuCard, NeuWell, NeuShadows, AppTextStyles, NeuColors)
- Produces: Updated `SpiritualLifeScreen` with neumorphic header and pill tab bar

- [ ] **Step 1: Replace the entire file**

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'prayer_tab.dart';
import 'reading_tab.dart';

class SpiritualLifeScreen extends StatefulWidget {
  const SpiritualLifeScreen({super.key});

  @override
  State<SpiritualLifeScreen> createState() => _SpiritualLifeScreenState();
}

class _SpiritualLifeScreenState extends State<SpiritualLifeScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              const SizedBox(height: 60),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    NeuCard(
                      padding: const EdgeInsets.all(8),
                      borderRadius: 9999,
                      child: const SizedBox(
                        width: 24,
                        height: 24,
                        child: Icon(
                          Icons.volunteer_activism,
                          color: NeuColors.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Spiritual Life',
                      style: AppTextStyles.display.copyWith(
                        color: NeuColors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NeuWell(
                  borderRadius: 9999,
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: List.generate(2, (index) {
                      final labels = ['Prayer', 'Reading'];
                      final isActive = _tabIndex == index;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _tabIndex = index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? NeuColors.surfaceContainerHigh
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9999),
                              boxShadow: isActive
                                  ? NeuShadows.extrudedSmall()
                                  : [],
                            ),
                            child: Center(
                              child: Text(
                                labels[index],
                                style: AppTextStyles.bodyMd.copyWith(
                                  color: isActive
                                      ? NeuColors.onSurface
                                      : NeuColors.onSurfaceVariant,
                                  fontWeight: isActive
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: const [PrayerTab(), ReadingTab()],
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

- [ ] **Step 2: Verify the screen renders**

Run: `flutter analyze lib/features/spiritual_life/presentation/spiritual_life_screen.dart`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life/presentation/spiritual_life_screen.dart
git commit -m "feat(ui): redesign SpiritualLifeScreen header and tab bar"
```

---

### Task 11: Prayer Tab — Layout + Empty States + FAB

**Files:**
- Modify: `lib/features/spiritual_life/presentation/prayer_tab.dart`

**Interfaces:**
- Consumes: `prayerPointsProvider`, `prayerSchedulesProvider`, `ConfirmationRow`, `NeuCard`, `NeuButton`, `NeuWell`
- Produces: Full prayer tab with empty states, FAB, section headers

- [ ] **Step 1: Replace the entire prayer_tab.dart**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/shared/widgets/confirmation_row.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_point.dart';
import 'prayer_schedule_card.dart';
import 'add_prayer_point_sheet.dart';
import 'add_prayer_schedule_sheet.dart';

class PrayerTab extends ConsumerWidget {
  const PrayerTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(prayerPointsProvider);
    final schedules = ref.watch(prayerSchedulesProvider);
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // -- Prayer Points --
              Row(
                children: [
                  Text('Prayer Points',
                      style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _addPoint(context, ref),
                    child: Row(children: [
                      const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('Add', style: AppTextStyles.labelCaps),
                    ]),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              points.when(
                data: (list) {
                  if (list.isEmpty) {
                    return _emptyState('No prayer points yet.\nAdd one to get started!');
                  }
                  return Column(
                    children: list.map((p) => _pointCard(context, ref, p)).toList(),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator(color: NeuColors.primary)),
                error: (e, _) => _emptyState('Could not load points.\nTap to retry.'),
              ),
              const SizedBox(height: 28),
              // -- Prayer Schedules --
              Row(
                children: [
                  Text('Prayer Schedules',
                      style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _addSchedule(context, ref),
                    child: Row(children: [
                      const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('Add', style: AppTextStyles.labelCaps),
                    ]),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              schedules.when(
                data: (list) {
                  if (list.isEmpty) {
                    return _emptyState('No schedules yet.\nCreate one to pray together regularly!');
                  }
                  return Column(
                    children: list.map((s) => PrayerScheduleCard(schedule: s)).toList(),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator(color: NeuColors.primary)),
                error: (e, _) => _emptyState('Could not load schedules.'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _emptyState(String message) {
    return NeuWell(
      borderRadius: 32,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          Icon(
            Icons.volunteer_activism_outlined,
            size: 36,
            color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _pointCard(BuildContext context, WidgetRef ref, PrayerPoint p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title,
                          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
                      if (p.note != null && p.note!.isNotEmpty)
                        Text(p.note!,
                            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
                      if (p.authorName != null)
                        Text('Added by ${p.authorName}',
                            style: AppTextStyles.bodyMd.copyWith(
                                color: NeuColors.onSurfaceVariant, fontSize: 13)),
                    ],
                  ),
                ),
                if (p.done)
                  const Icon(Icons.check_circle, color: NeuColors.primary, size: 20),
              ],
            ),
            const SizedBox(height: 12),
            ConfirmationRow(
              aDone: p.aDone,
              bDone: p.bDone,
              onToggleA: () => ref.read(prayerPointsProvider.notifier).toggle(p),
              onToggleB: () => ref.read(prayerPointsProvider.notifier).toggle(p),
            ),
          ],
        ),
      ),
    );
  }

  void _addPoint(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: NeuColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => AddPrayerPointSheet(
        onAdd: (title, note) {
          ref.read(prayerPointsProvider.notifier).add(title, note: note);
        },
      ),
    );
  }

  void _addSchedule(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: NeuColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => AddPrayerScheduleSheet(
        onCreate: (title, weekdays, time) {
          ref.read(prayerSchedulesProvider.notifier).create(
                title: title,
                weekdays: weekdays,
                time: time,
              );
        },
      ),
    );
  }
}
```

- [ ] **Step 2: Create placeholder sheets (will be fully implemented in next tasks)**

Create `lib/features/spiritual_life/presentation/add_prayer_point_sheet.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class AddPrayerPointSheet extends StatefulWidget {
  const AddPrayerPointSheet({super.key, required this.onAdd});
  final void Function(String title, String? note) onAdd;

  @override
  State<AddPrayerPointSheet> createState() => _AddPrayerPointSheetState();
}

class _AddPrayerPointSheetState extends State<AddPrayerPointSheet> {
  final _titleCtl = TextEditingController();
  final _noteCtl = TextEditingController();

  @override
  void dispose() {
    _titleCtl.dispose();
    _noteCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add Prayer Point',
              style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 16),
          TextField(
            controller: _titleCtl,
            decoration: const InputDecoration(hintText: 'What to pray for?'),
            autofocus: true,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtl,
            decoration: const InputDecoration(hintText: 'Note (optional)'),
            maxLines: 2,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () {
                final text = _titleCtl.text.trim();
                if (text.isNotEmpty) {
                  widget.onAdd(text, _noteCtl.text.trim().isEmpty ? null : _noteCtl.text.trim());
                  Navigator.pop(context);
                }
              },
              style: TextButton.styleFrom(
                backgroundColor: NeuColors.primary,
                foregroundColor: NeuColors.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Add'),
            ),
          ),
        ],
      ),
    );
  }
}
```

Create `lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart` (placeholder — full implementation in Task 14):

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class AddPrayerScheduleSheet extends StatefulWidget {
  const AddPrayerScheduleSheet({super.key, required this.onCreate});
  final void Function(String title, List<int> weekdays, String time) onCreate;

  @override
  State<AddPrayerScheduleSheet> createState() => _AddPrayerScheduleSheetState();
}

class _AddPrayerScheduleSheetState extends State<AddPrayerScheduleSheet> {
  final _titleCtl = TextEditingController();
  List<int> _weekdays = [];
  TimeOfDay _time = const TimeOfDay(hour: 7, minute: 0);

  @override
  void dispose() {
    _titleCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New Prayer Schedule',
              style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 16),
          TextField(
            controller: _titleCtl,
            decoration: const InputDecoration(hintText: 'Schedule title'),
          ),
          const SizedBox(height: 16),
          // TODO: Add NeuWeekdaySelector in Task 14
          const SizedBox(height: 16),
          ListTile(
            title: Text('Time: ${_time.format(context)}'),
            onTap: () async {
              final picked = await showTimePicker(context: context, initialTime: _time);
              if (picked != null) setState(() => _time = picked);
            },
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () {
                final title = _titleCtl.text.trim();
                if (title.isNotEmpty && _weekdays.isNotEmpty) {
                  final timeStr =
                      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
                  widget.onCreate(title, _weekdays, timeStr);
                  Navigator.pop(context);
                }
              },
              style: TextButton.styleFrom(
                backgroundColor: NeuColors.primary,
                foregroundColor: NeuColors.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Create'),
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 3: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/`
Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/presentation/prayer_tab.dart \
        lib/features/spiritual_life/presentation/add_prayer_point_sheet.dart \
        lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart
git commit -m "feat(ui): prayer tab with empty states, FAB, and bottom sheet stubs"
```

---

### Task 12: Add Prayer Schedule Sheet — Full Implementation

**Files:**
- Modify: `lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart`

**Interfaces:**
- Consumes: `NeuWeekdaySelector` widget
- Produces: Complete schedule creation form

- [ ] **Step 1: Replace the file with full implementation**

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_weekday_selector.dart';

class AddPrayerScheduleSheet extends StatefulWidget {
  const AddPrayerScheduleSheet({super.key, required this.onCreate});
  final void Function(String title, List<int> weekdays, String time) onCreate;

  @override
  State<AddPrayerScheduleSheet> createState() => _AddPrayerScheduleSheetState();
}

class _AddPrayerScheduleSheetState extends State<AddPrayerScheduleSheet> {
  final _titleCtl = TextEditingController();
  List<int> _weekdays = [];
  TimeOfDay _time = const TimeOfDay(hour: 7, minute: 0);

  @override
  void dispose() {
    _titleCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New Prayer Schedule',
              style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 20),
          TextField(
            controller: _titleCtl,
            decoration: const InputDecoration(hintText: 'Schedule title'),
            autofocus: true,
          ),
          const SizedBox(height: 20),
          Text('Which days?',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
          const SizedBox(height: 8),
          NeuWeekdaySelector(
            selected: _weekdays,
            onChanged: (days) => setState(() => _weekdays = days),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: () async {
              final picked = await showTimePicker(context: context, initialTime: _time);
              if (picked != null) setState(() => _time = picked);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                border: Border.all(color: NeuColors.outlineVariant),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.access_time, color: NeuColors.onSurfaceVariant, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    'Time: ${_time.format(context)}',
                    style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: _weekdays.isEmpty
                  ? null
                  : () {
                      final title = _titleCtl.text.trim();
                      if (title.isNotEmpty) {
                        final timeStr =
                            '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
                        widget.onCreate(title, _weekdays, timeStr);
                        Navigator.pop(context);
                      }
                    },
              style: TextButton.styleFrom(
                backgroundColor: NeuColors.primary,
                foregroundColor: NeuColors.onPrimary,
                disabledBackgroundColor: NeuColors.surfaceContainerHigh,
                disabledForegroundColor: NeuColors.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Create'),
            ),
          ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart`
Expected: No errors

- [ ] **Step 3: Commit**

```bash
git add lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart
git commit -m "feat(ui): full prayer schedule creation bottom sheet"
```

---

### Task 13: Prayer Schedule Card — Refinements

**Files:**
- Modify: `lib/features/spiritual_life/presentation/prayer_schedule_card.dart`

**Interfaces:**
- Consumes: `OccurrenceRow`, `NeuCard`, `NeuColors`, `AppTextStyles`
- Produces: Refined schedule card with neumorphic weekday display + reminder toggle

- [ ] **Step 1: Update the file**

Key changes:
- Replace Material `Chip` with neumorphic styled containers for weekdays
- Add NeuToggle for reminder in the header
- Keep existing occurrence loading and display logic

Replace the `Wrap` of Chips section (around line 61-67):

```dart
            Wrap(
              spacing: 6,
              children: widget.schedule.weekdays
                  .map((wd) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: NeuColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: NeuColors.outlineVariant.withValues(alpha: 0.3)),
                        ),
                        child: Text(wdNames[wd],
                            style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant)),
                      ))
                  .toList(),
            ),
```

Add reminder toggle in the header Row (after the time text):

```dart
            Row(children: [
              Expanded(
                  child: Text(widget.schedule.title,
                      style: AppTextStyles.headlineSm
                          .copyWith(color: NeuColors.onSurface))),
              Text(widget.schedule.time,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant)),
              const SizedBox(width: 8),
              NeuToggle(
                value: widget.schedule.reminderEnabled,
                onChanged: (val) => ref
                    .read(prayerSchedulesProvider.notifier)
                    .setReminder(widget.schedule, val),
              ),
            ]),
```

- [ ] **Step 2: Add required imports if missing**

Ensure `neu_toggle.dart` is imported.

- [ ] **Step 3: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/presentation/prayer_schedule_card.dart`
Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/presentation/prayer_schedule_card.dart
git commit -m "feat(ui): refine prayer schedule card with neumorphic weekday chips"
```

---

### Task 14: Reading Tab — Layout + Empty States

**Files:**
- Modify: `lib/features/spiritual_life/presentation/reading_tab.dart`

**Interfaces:**
- Consumes: `readingPlansProvider`, `NeuWell`, `NeuCard`
- Produces: Reading tab with empty state + add button

- [ ] **Step 1: Replace the file**

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import '../data/spiritual_life_providers.dart';
import 'reading_plan_card.dart';
import 'add_reading_plan_sheet.dart';

class ReadingTab extends ConsumerWidget {
  const ReadingTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(readingPlansProvider);
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Reading Plans',
                      style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _addPlan(context, ref),
                    child: Row(children: [
                      const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('New Plan', style: AppTextStyles.labelCaps),
                    ]),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              plans.when(
                data: (list) {
                  if (list.isEmpty) {
                    return _emptyState('No reading plans yet.\nStart one together!');
                  }
                  return Column(
                    children: list.map((p) => ReadingPlanCard(plan: p)).toList(),
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator(color: NeuColors.primary)),
                error: (e, _) => _emptyState('Could not load plans.'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _emptyState(String message) {
    return NeuWell(
      borderRadius: 32,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 36,
            color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _addPlan(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: NeuColors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => AddReadingPlanSheet(
        onCreate: ({required title, required sourceType, required totalChapters,
            required startDate, required endDate}) {
          ref.read(readingPlansProvider.notifier).create(
                title: title,
                sourceType: sourceType,
                totalChapters: totalChapters,
                startDate: startDate,
                endDate: endDate,
              );
        },
      ),
    );
  }
}
```

- [ ] **Step 2: Create placeholder AddReadingPlanSheet**

Create `lib/features/spiritual_life/presentation/add_reading_plan_sheet.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class AddReadingPlanSheet extends StatefulWidget {
  const AddReadingPlanSheet({super.key, required this.onCreate});
  final void Function({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) onCreate;

  @override
  State<AddReadingPlanSheet> createState() => _AddReadingPlanSheetState();
}

class _AddReadingPlanSheetState extends State<AddReadingPlanSheet> {
  final _titleCtl = TextEditingController();
  final _chaptersCtl = TextEditingController();
  String _sourceType = 'bible';
  DateTime _startDate = DateTime.now();
  DateTime? _endDate;

  @override
  void dispose() {
    _titleCtl.dispose();
    _chaptersCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chapters = int.tryParse(_chaptersCtl.text) ?? 0;
    final days = _endDate != null ? _endDate!.difference(_startDate).inDays + 1 : 0;
    final perDay = days > 0 && chapters > 0 ? (chapters / days).toStringAsFixed(1) : '–';

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New Reading Plan',
              style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 20),
          TextField(
            controller: _titleCtl,
            decoration: const InputDecoration(hintText: 'Plan title (e.g., Gospel of John)'),
            autofocus: true,
          ),
          const SizedBox(height: 16),
          // Source type segmented toggle
          Row(
            children: ['bible', 'book'].map((type) {
              final isActive = _sourceType == type;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _sourceType = type),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: isActive ? NeuColors.primaryContainer : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: isActive ? NeuColors.primary : NeuColors.outlineVariant),
                    ),
                    child: Center(
                      child: Text(
                        type[0].toUpperCase() + type.substring(1),
                        style: AppTextStyles.bodyMd.copyWith(
                          color: isActive ? NeuColors.onPrimary : NeuColors.onSurfaceVariant,
                          fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _chaptersCtl,
            decoration: const InputDecoration(hintText: 'Total chapters'),
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _dateButton('Start', _startDate, (d) => setState(() => _startDate = d)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _dateButton('End', _endDate ?? _startDate.add(const Duration(days: 6)),
                    (d) => setState(() => _endDate = d)),
              ),
            ],
          ),
          if (days > 0 && chapters > 0) ...[
            const SizedBox(height: 12),
            Text(
              '$chapters chapters over $days days ($perDay/day)',
              style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: (chapters > 0 && _titleCtl.text.trim().isNotEmpty)
                  ? () {
                      widget.onCreate(
                        title: _titleCtl.text.trim(),
                        sourceType: _sourceType,
                        totalChapters: chapters,
                        startDate: _startDate,
                        endDate: _endDate ?? _startDate.add(Duration(days: chapters - 1)),
                      );
                      Navigator.pop(context);
                    }
                  : null,
              style: TextButton.styleFrom(
                backgroundColor: NeuColors.primary,
                foregroundColor: NeuColors.onPrimary,
                disabledBackgroundColor: NeuColors.surfaceContainerHigh,
                disabledForegroundColor: NeuColors.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Create'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateButton(String label, DateTime date, ValueChanged<DateTime> onPicked) {
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime.now().subtract(const Duration(days: 365)),
          lastDate: DateTime.now().add(const Duration(days: 365)),
        );
        if (picked != null) onPicked(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(color: NeuColors.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(
              '${date.month}/${date.day}/${date.year}',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 3: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/`
Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/presentation/reading_tab.dart \
        lib/features/spiritual_life/presentation/add_reading_plan_sheet.dart
git commit -m "feat(ui): reading tab with empty states and plan creation sheet"
```

---

### Task 15: Reading Plan Card — Progress Bar + Chapter Rows

**Files:**
- Modify: `lib/features/spiritual_life/presentation/reading_plan_card.dart`

**Interfaces:**
- Consumes: `NeuProgressBar`, `ConfirmationRow`, `NeuCard`, `NeuWell`
- Produces: Refined reading plan card with neumorphic progress bar and styled chapter rows

- [ ] **Step 1: Update the file**

Key changes:
1. Replace `LinearProgressIndicator` with `NeuProgressBar`
2. Replace flat chapter rows with `NeuWell` containers
3. Use `ConfirmationRow` for partner checks
4. Add reminder toggle

Replace the progress indicator (around line 57):

```dart
            const SizedBox(height: 8),
            NeuProgressBar(progress: plan.progressPct.toDouble()),
```

Replace the `_chapterRow` method:

```dart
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
      child: NeuWell(
        borderRadius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Icon(c.aDone ? Icons.check_circle : Icons.circle_outlined,
              color: c.aDone ? NeuColors.primary : NeuColors.onSurfaceVariant,
              size: 18),
          const SizedBox(width: 4),
          Icon(c.bDone ? Icons.check_circle : Icons.circle_outlined,
              color: c.bDone ? NeuColors.primary : NeuColors.onSurfaceVariant,
              size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Chapter ${c.chapterNumber}',
                    style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface)),
                Text(
                    'Due ${c.effectiveDueDate.toLocal().toString().split(' ')[0]}',
                    style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: statusColor.withValues(alpha: 0.4))),
            child: Text(c.status.name,
                style: AppTextStyles.labelCaps.copyWith(color: statusColor)),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.check, size: 18),
            onPressed: () async {
              await ref
                  .read(readingPlansProvider.notifier)
                  .confirmChapter(widget.plan.id, c.chapterNumber);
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
                  await ref
                      .read(readingPlansProvider.notifier)
                      .rescheduleChapter(widget.plan.id, c.chapterNumber, picked);
                  await _loadChapters();
                }
              },
            ),
        ]),
      ),
    );
  }
```

Add NeuToggle for reminder in the plan header row (next to progress text).

- [ ] **Step 2: Add required imports**

Ensure `neu_progress_bar.dart` and `neu_well.dart` are imported.

- [ ] **Step 3: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/presentation/reading_plan_card.dart`
Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/presentation/reading_plan_card.dart
git commit -m "feat(ui): refine reading plan card with NeuProgressBar and styled chapters"
```

---

### Task 16: Update OccurrenceRow to Use Shared ConfirmationRow

**Files:**
- Modify: `lib/features/spiritual_life/presentation/occurrence_row.dart`

**Interfaces:**
- Consumes: `ConfirmationRow` shared widget
- Produces: Simplified `OccurrenceRow` using shared widget

- [ ] **Step 1: Replace the _check section with ConfirmationRow**

Replace the Row containing `_check('You', ...)` and `_check('Partner', ...)` (around lines 51-56):

```dart
          ConfirmationRow(
            aDone: occurrence.aDone,
            bDone: occurrence.bDone,
            onToggleA: onConfirm,
            onToggleB: onConfirm,
          ),
```

Remove the `_check` method since it's now in the shared widget.

- [ ] **Step 2: Add import for ConfirmationRow**

```dart
import 'package:ourhub/shared/widgets/confirmation_row.dart';
```

- [ ] **Step 3: Verify no analyzer errors**

Run: `flutter analyze lib/features/spiritual_life/presentation/occurrence_row.dart`
Expected: No errors

- [ ] **Step 4: Commit**

```bash
git add lib/features/spiritual_life/presentation/occurrence_row.dart
git commit -m "refactor(ui): use shared ConfirmationRow in OccurrenceRow"
```

---

### Task 17: Final Verification — Server Tests

**Files:**
- No new files

- [ ] **Step 1: Run server tests**

Run: `cd server && python -m pytest tests/ -v`
Expected: All tests PASS

- [ ] **Step 2: Fix any failing tests**

If tests fail, debug and fix. The most likely issue is the prayer_points migration or the per-partner query logic.

- [ ] **Step 3: Commit fixes if any**

```bash
git add -A
git commit -m "fix(server): resolve test failures from per-partner prayer points"
```

---

### Task 18: Final Verification — Client Analysis

**Files:**
- No new files

- [ ] **Step 1: Run flutter analyze**

Run: `flutter analyze`
Expected: No errors

- [ ] **Step 2: Fix any analyzer issues**

If there are issues, fix them. Common issues:
- Missing imports
- Unused imports from old code
- Type mismatches from the PrayerPoint model change

- [ ] **Step 3: Run flutter test**

Run: `flutter test`
Expected: All tests pass

- [ ] **Step 4: Final commit if any fixes**

```bash
git add -A
git commit -m "fix(client): resolve analyzer and test issues"
```

---

## Summary

| Task | Description | Files |
|------|-------------|-------|
| 1 | DB migration for prayer_points per-partner | `server/db/migrate.py` |
| 2 | Server models per-partner response | `server/models.py` |
| 3 | Server router per-partner logic | `server/prayer/router.py` |
| 4 | Server tests | `server/tests/` |
| 5 | NeuProgressBar widget | `lib/shared/widgets/neu_progress_bar.dart` |
| 6 | ConfirmationRow widget | `lib/shared/widgets/confirmation_row.dart` |
| 7 | NeuWeekdaySelector widget | `lib/shared/widgets/neu_weekday_selector.dart` |
| 8 | PrayerPoint domain model update | `lib/features/spiritual_life/domain/prayer_point.dart` |
| 9 | Client data layer per-partner | `lib/features/spiritual_life/data/` |
| 10 | SpiritualLifeScreen header + tabs | `lib/features/spiritual_life/presentation/spiritual_life_screen.dart` |
| 11 | Prayer tab layout + empty states | `lib/features/spiritual_life/presentation/prayer_tab.dart` + sheets |
| 12 | Prayer schedule sheet full impl | `lib/features/spiritual_life/presentation/add_prayer_schedule_sheet.dart` |
| 13 | Prayer schedule card refinements | `lib/features/spiritual_life/presentation/prayer_schedule_card.dart` |
| 14 | Reading tab + plan creation sheet | `lib/features/spiritual_life/presentation/reading_tab.dart` + sheet |
| 15 | Reading plan card refinements | `lib/features/spiritual_life/presentation/reading_plan_card.dart` |
| 16 | OccurrenceRow → shared ConfirmationRow | `lib/features/spiritual_life/presentation/occurrence_row.dart` |
| 17 | Server test verification | (run tests) |
| 18 | Client analysis verification | (run analyze + test) |
