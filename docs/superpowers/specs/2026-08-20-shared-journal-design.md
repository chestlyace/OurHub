# Shared Journal — Design Spec

## Overview

The Shared Journal is the core loop of the OurHub couples app. Both partners write daily entries (text, mood, voice notes, images) that appear in a shared feed. A streak system rewards mutual daily engagement. Realtime updates via WebSocket + Postgres LISTEN/NOTIFY make new entries appear instantly on the partner's screen.

## Goals

- Both partners can journal to each other daily, offline or online
- Feed feels alive — new entries appear without refresh
- Streak system encourages mutual daily engagement
- Media (voice notes, images) stored via Cloudinary
- Server-side filtering by day/time/month
- Author accent-color styling differentiates partners visually

---

## Database Schema

### Table: `journal_entries`

```sql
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

CREATE INDEX idx_journal_entries_couple_created
    ON journal_entries(couple_id, created_at DESC);
```

### Trigger: `journal_entry_notify`

Fires on every INSERT. Sends a `pg_notify` with the entry's `couple_id`, `author_id`, `id`, and `created_at`. The WebSocket handler filters by `couple_id` to only notify the relevant couple.

```sql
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

CREATE TRIGGER journal_entry_notify
    AFTER INSERT ON journal_entries
    FOR EACH ROW EXECUTE FUNCTION notify_journal_entry();
```

---

## Server Endpoints

### Router: `server/journal/router.py`

Prefix: `/journal`, Tags: `["journal"]`

All endpoints require JWT auth (`get_current_user` → `user_id`).

#### `POST /journal/entries` — Create Entry

**Request:**
```json
{
  "text": "Today was amazing...",
  "mood": "happy",
  "voiceUrl": "https://res.cloudinary.com/...",
  "imageUrls": ["https://res.cloudinary.com/..."]
}
```

**Logic:**
1. Look up `couple_id` from `couple_members` where `user_id = current`
2. Insert into `journal_entries` with `author_id = current user`
3. Return the created entry

**Response (201):**
```json
{
  "id": 5,
  "coupleId": 1,
  "authorId": 2,
  "text": "Today was amazing...",
  "mood": "happy",
  "voiceUrl": "https://res.cloudinary.com/...",
  "imageUrls": ["https://res.cloudinary.com/..."],
  "createdAt": "2026-08-20T14:30:00Z"
}
```

#### `GET /journal/entries` — List Entries

**Query params:**
- `from` (ISO 8601, optional) — filter entries created at or after this time
- `to` (ISO 8601, optional) — filter entries created at or before this time
- `page` (int, default 1)
- `limit` (int, default 20, max 50)

**Logic:**
1. Look up `couple_id` from `couple_members`
2. Query `journal_entries` WHERE `couple_id = ?` with optional `created_at >= from` AND `created_at <= to`
3. JOIN `couple_members` on `author_id` to get `author_name` and `author_favorite_color`
4. ORDER BY `created_at DESC`
5. Paginate with OFFSET/LIMIT

**Response (200):**
```json
{
  "entries": [
    {
      "id": 5,
      "coupleId": 1,
      "authorId": 2,
      "authorName": "Alex",
      "authorFavoriteColor": "#adc6ff",
      "text": "Today was amazing...",
      "mood": "happy",
      "voiceUrl": null,
      "imageUrls": [],
      "createdAt": "2026-08-20T14:30:00Z"
    }
  ],
  "total": 42,
  "page": 1,
  "hasMore": true
}
```

#### `GET /journal/entries/{entry_id}` — Get Single Entry

Returns one entry with author info. Used by the realtime handler to fetch the full entry after receiving a notification.

#### `DELETE /journal/entries/{entry_id}` — Delete Entry

Only the author can delete their own entry. Returns 204.

#### `GET /journal/streak` — Get Streak

**Logic:**
1. Look up `couple_id`
2. Query distinct `DATE(created_at)` for this couple, grouped by date
3. For each date, check that BOTH `author_id`s have at least one entry
4. Count consecutive complete days backward from today (or yesterday if today is incomplete)
5. Track longest streak

**Response (200):**
```json
{
  "currentStreak": 5,
  "longestStreak": 12
}
```

#### `POST /journal/media/sign` — Get Cloudinary Upload Signature

**Response (200):**
```json
{
  "signature": "...",
  "timestamp": 1692540600,
  "apiKey": "...",
  "cloudName": "..."
}
```

Client uses this to sign uploads directly to Cloudinary. Server stores only the resulting URLs.

---

## WebSocket: Realtime

### Endpoint: `WS /ws/journal?token=<access_token>`

**Connection flow:**
1. Client connects with JWT as query param
2. Server decodes token → `user_id` → looks up `couple_id` via `couple_members`
3. Server starts `LISTEN journal_entry` on a dedicated Postgres connection
4. On each `NOTIFY`, server checks `couple_id` match
5. If match, sends JSON to the WebSocket client

**Message format:**
```json
{
  "type": "new_entry",
  "entryId": 5,
  "authorId": 2,
  "createdAt": "2026-08-20T14:30:00Z"
}
```

**Client receives** → fetches full entry via `GET /journal/entries/{id}` → prepends to feed.

**Reconnection:** Exponential backoff (1s, 2s, 4s, 8s, max 30s). On reconnect, re-subscribe to LISTEN.

---

## Client Architecture

### Files

```
lib/features/journal/
├── domain/
│   └── journal_entry.dart          # JournalEntry, JournalStreak, JournalFilter models
├── data/
│   ├── journal_repository.dart     # API calls (create, list, delete, streak, media sign)
│   ├── journal_providers.dart      # Riverpod providers
│   └── journal_realtime_service.dart # WebSocket connection + stream
└── presentation/
    ├── journal_feed_screen.dart    # Feed list (rewired to real data)
    ├── new_entry_screen.dart       # Compose screen (text, mood, voice, image)
    ├── filter_journal_sheet.dart   # Bottom sheet filter
    └── widgets/
        ├── journal_entry_card.dart  # Entry card with author color
        └── streak_banner.dart       # Streak display at top of feed
```

### Providers

```dart
final journalRepositoryProvider = Provider<JournalRepository>((ref) => ...);

// Feed state
final journalFeedProvider = StateNotifierProvider<JournalFeedNotifier, AsyncValue<List<JournalEntry>>>((ref) => ...);

// Streak
final journalStreakProvider = FutureProvider<JournalStreak>((ref) => ...);

// Active filters
final journalFilterProvider = StateProvider<JournalFilter>((ref) => ...);

// Realtime events stream
final journalRealtimeProvider = StreamProvider<JournalRealtimeEvent>((ref) => ...);
```

### `JournalFeedNotifier`

Extends `StateNotifier<AsyncValue<List<JournalEntry>>>`.

Methods:
- `loadFirstPage()` — fetch page 1, set state
- `loadMore()` — fetch next page, append
- `prependEntry(JournalEntry)` — add entry at top (from realtime or after compose)
- `applyFilter(JournalFilter)` — update filter, refetch page 1
- `refresh()` — pull-to-refresh, refetch page 1

### Screens

#### `JournalFeedScreen` (ConsumerStatefulWidget)
- Streak banner at top (fire icon + count)
- Filter FAB (opens `FilterJournalSheet`)
- `ListView.builder` of `JournalEntryCard` widgets
- `RefreshIndicator` for pull-to-refresh
- Subscribes to `journalRealtimeProvider` — on `new_entry`, fetches full entry and prepends
- FAB → navigates to `/journal/new`

#### `NewEntryScreen` (ConsumerStatefulWidget)
- Auto-focus text field (full screen, neumorphic well)
- Mood chip row (selectable: happy, calm, grateful, excited, reflective, etc.)
- Attachment bar: mic button (record → Cloudinary upload), image button (pick → Cloudinary upload), emoji button
- Attached media preview chips ( removable )
- "Post" NeuPillButton → calls `createEntry()` → pops back to feed, entry appears at top

#### `FilterJournalSheet` (StatelessWidget)
- Day segment: calendar date picker
- Time segment: Morning / Afternoon / Evening / All Day
- Month segment: month picker (scrollable)
- "Apply" button → sets `journalFilterProvider` → feed refetches with `from`/`to` params
- "Clear" button → resets to no filter

### Author Accent-Color Styling

Each `JournalEntryCard` reads `authorFavoriteColor` from the entry model (populated by the API join on `couple_members.favorite_color`). The card's left accent bar and author name text use this color. This replaces the current hardcoded `tertiaryContainer`/`primaryContainer` logic.

---

## Offline Support

- **Compose:** Text entry + mood + media URLs are queued locally (SharedPreferences or SQLite). On reconnect, queued entries are synced to the server.
- **Feed:** HTTP polling on pull-to-refresh. WebSocket is bonus — if offline, the feed still works via manual refresh.
- **Media:** Cloudinary uploads require network. If offline, media is queued and uploaded when back online.

---

## Testing

### Server (`server/tests/test_journal.py`)
- Create entry → verify DB row + response
- List entries → verify pagination, ordering, author info
- List with from/to filters → verify correct subset
- Delete own entry → verify removal
- Delete partner's entry → verify 403
- Streak calculation → verify with known date patterns
- Media signature → verify response fields

### Client
- Unit tests for `JournalFeedNotifier` (mock repository)
- Widget tests for `JournalFeedScreen`, `NewEntryScreen`, `FilterJournalSheet`
- Integration test: create entry → appears in feed

---

## Implementation Order

1. **DB schema + trigger** — `server/db/migrate.py` additions
2. **Server models** — `server/models.py` Pydantic schemas for journal
3. **Server router** — `server/journal/router.py` with all endpoints
4. **Server tests** — `server/tests/test_journal.py`
5. **Client repository** — `journal_repository.dart`
6. **Client providers** — `journal_providers.dart`
7. **Client domain model** — update `journal_entry.dart` with full fields
8. **Feed screen** — rewire `journal_feed_screen.dart` to real data
9. **Compose screen** — rewire `new_entry_screen.dart` with text + Cloudinary media
10. **Filter sheet** — rewire `filter_journal_sheet.dart` with server-side from/to
11. **Streak** — server endpoint + client streak banner
12. **Realtime** — WebSocket endpoint + Postgres LISTEN/NOTIFY + client service
13. **Offline queue** — local storage for queued entries
14. **Author accent-color styling** — wire favorite_color to card styling
