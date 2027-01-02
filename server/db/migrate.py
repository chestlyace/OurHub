import asyncpg

from db.changes import CHANGES_SQL
from db.notes import NOTES_SQL, copy_goals
from wallpapers.starters import WALLPAPERS_SQL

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

CREATE TABLE IF NOT EXISTS goals (
    id               BIGSERIAL PRIMARY KEY,
    couple_id        BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    owner_id         BIGINT REFERENCES users(id) ON DELETE CASCADE,
    title            TEXT NOT NULL,
    description      TEXT,
    period           TEXT NOT NULL DEFAULT 'monthly',
    deadline         DATE,
    reminder_cadence TEXT,
    reminder_hour    INT,
    reminder_minute  INT,
    created_by       BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT chk_goal_period CHECK (period IN ('weekly', 'monthly', 'yearly')),
    CONSTRAINT chk_reminder_cadence CHECK (reminder_cadence IN ('daily', 'weekly', 'monthly') OR reminder_cadence IS NULL)
);

CREATE INDEX IF NOT EXISTS idx_goals_couple_created
    ON goals(couple_id, created_at DESC);

CREATE TABLE IF NOT EXISTS goal_tasks (
    id         BIGSERIAL PRIMARY KEY,
    goal_id    BIGINT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
    title      TEXT NOT NULL,
    done       BOOLEAN NOT NULL DEFAULT FALSE,
    sort_order INT NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_goal_tasks_goal
    ON goal_tasks(goal_id, sort_order);

CREATE TABLE IF NOT EXISTS calendar_events (
    id                    BIGSERIAL PRIMARY KEY,
    couple_id             BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    created_by            BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title                 TEXT NOT NULL,
    start_at              TIMESTAMPTZ NOT NULL,
    end_at                TIMESTAMPTZ,
    all_day               BOOLEAN NOT NULL DEFAULT FALSE,
    location              TEXT,
    is_major              BOOLEAN NOT NULL DEFAULT FALSE,
    reminder_lead_minutes INT,
    google_event_id       TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_calendar_events_couple_start
    ON calendar_events(couple_id, start_at);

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
    notes                 TEXT,
    created_at            TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (plan_id, chapter_number)
);
CREATE INDEX IF NOT EXISTS idx_reading_chapters_plan
    ON reading_chapters(plan_id, chapter_number);

CREATE TABLE IF NOT EXISTS push_subscriptions (
    id         BIGSERIAL PRIMARY KEY,
    user_id    BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    endpoint   TEXT NOT NULL UNIQUE,
    p256dh     TEXT NOT NULL,
    auth       TEXT NOT NULL,
    timezone   TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS push_deliveries (
    subscription_id BIGINT NOT NULL REFERENCES push_subscriptions(id) ON DELETE CASCADE,
    tag             TEXT NOT NULL,
    fire_at         TIMESTAMPTZ NOT NULL,
    PRIMARY KEY (subscription_id, tag, fire_at)
);
"""

# -- prayer_points: per-partner confirmation columns --
_MIGRATE_PRAYER_POINTS_PARTNER = """
ALTER TABLE prayer_points
    ADD COLUMN IF NOT EXISTS a_user_id BIGINT REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS b_user_id BIGINT REFERENCES users(id),
    ADD COLUMN IF NOT EXISTS a_done BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS b_done BOOLEAN NOT NULL DEFAULT FALSE;
"""

# -- reading_chapters: consistency tracking timestamp --
_MIGRATE_READING_CHAPTERS_CONFIRMED_AT = """
ALTER TABLE reading_chapters
    ADD COLUMN IF NOT EXISTS confirmed_at TIMESTAMPTZ;
"""


# -- reading_chapters: shared per-day notes --
_MIGRATE_READING_CHAPTERS_NOTES = """
ALTER TABLE reading_chapters
    ADD COLUMN IF NOT EXISTS notes TEXT;
"""

# -- couples: the zone that prayer times and streak days are read in --
_MIGRATE_COUPLES_TIMEZONE = """
ALTER TABLE couples
    ADD COLUMN IF NOT EXISTS timezone TEXT NOT NULL DEFAULT 'Africa/Lagos';
"""

# -- journal_entries: the author's name and color, kept when they leave the couple --
_MIGRATE_JOURNAL_AUTHOR = """
ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS author_name TEXT,
    ADD COLUMN IF NOT EXISTS author_favorite_color TEXT;
"""

# -- journal_entries: the chat. Every change takes the couple's next number (rev), so a
# device that was away can ask for what came after the last number it has. Raising the
# counter locks the couple's row until commit, so numbers never appear out of order.
_MIGRATE_JOURNAL_CHAT = """
ALTER TABLE couples ADD COLUMN IF NOT EXISTS journal_rev BIGINT NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN IF NOT EXISTS last_seen_at TIMESTAMPTZ;
ALTER TABLE push_subscriptions ADD COLUMN IF NOT EXISTS show_text BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE journal_entries
    ADD COLUMN IF NOT EXISTS client_id UUID,
    ADD COLUMN IF NOT EXISTS rev BIGINT,
    ADD COLUMN IF NOT EXISTS reply_to_id BIGINT,
    ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS media JSONB;

CREATE TABLE IF NOT EXISTS journal_reactions (
    entry_id BIGINT NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE,
    user_id  BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    emoji    TEXT NOT NULL,
    PRIMARY KEY (entry_id, user_id)
);

CREATE TABLE IF NOT EXISTS journal_reads (
    couple_id    BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    user_id      BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    delivered_id BIGINT NOT NULL DEFAULT 0,
    read_id      BIGINT NOT NULL DEFAULT 0,
    PRIMARY KEY (couple_id, user_id)
);

-- Entries from before the chat count as read, and are numbered in order.
INSERT INTO journal_reads (couple_id, user_id, delivered_id, read_id)
    SELECT m.couple_id, m.user_id, MAX(e.id), MAX(e.id)
    FROM couple_members m JOIN journal_entries e USING (couple_id)
    WHERE e.rev IS NULL GROUP BY m.couple_id, m.user_id
    ON CONFLICT DO NOTHING;
UPDATE journal_entries e SET rev = numbered.rev
    FROM (SELECT id, ROW_NUMBER() OVER (PARTITION BY couple_id ORDER BY id) AS rev
          FROM journal_entries WHERE rev IS NULL) numbered
    WHERE e.id = numbered.id;
UPDATE couples c SET journal_rev = latest.rev
    FROM (SELECT couple_id, MAX(rev) AS rev FROM journal_entries GROUP BY couple_id) latest
    WHERE c.id = latest.couple_id AND c.journal_rev < latest.rev;

CREATE UNIQUE INDEX IF NOT EXISTS idx_journal_entries_client
    ON journal_entries(couple_id, author_id, client_id);
CREATE INDEX IF NOT EXISTS idx_journal_entries_couple_rev ON journal_entries(couple_id, rev);
CREATE INDEX IF NOT EXISTS idx_journal_entries_couple_id ON journal_entries(couple_id, id DESC);

-- Updates are numbered only when they name rev: "SET rev = rev, ...".
CREATE OR REPLACE FUNCTION number_journal_change() RETURNS trigger AS $$
BEGIN
    UPDATE couples SET journal_rev = journal_rev + 1
        WHERE id = NEW.couple_id RETURNING journal_rev INTO NEW.rev;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS journal_entry_number ON journal_entries;
CREATE TRIGGER journal_entry_number
    BEFORE INSERT OR UPDATE OF rev ON journal_entries
    FOR EACH ROW EXECUTE FUNCTION number_journal_change();

CREATE OR REPLACE FUNCTION notify_journal_entry() RETURNS trigger AS $$
BEGIN
    PERFORM pg_notify('journal_entry', json_build_object(
        'couple_id', NEW.couple_id,
        'id', NEW.id
    )::text);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS journal_entry_notify ON journal_entries;
CREATE TRIGGER journal_entry_notify
    AFTER INSERT OR UPDATE OF rev ON journal_entries
    FOR EACH ROW EXECUTE FUNCTION notify_journal_entry();
"""

_MIGRATE_ACCOUNTS = """
ALTER TABLE users
    ADD COLUMN IF NOT EXISTS recovery_hash TEXT,
    -- Sessions from before are over.
    ADD COLUMN IF NOT EXISTS sessions_from TIMESTAMPTZ;
"""

_MIGRATE_CALENDAR_REPEATS = """
ALTER TABLE calendar_events
    ADD COLUMN IF NOT EXISTS repeat TEXT
        CHECK (repeat IN ('daily', 'weekly', 'monthly', 'yearly')),
    ADD COLUMN IF NOT EXISTS repeat_until DATE;
"""

# -- prayer_schedules: since when its days and time are what they are now --
_MIGRATE_SCHEDULES_COUNT_FROM = """
ALTER TABLE prayer_schedules ADD COLUMN IF NOT EXISTS counts_from TIMESTAMPTZ;
UPDATE prayer_schedules SET counts_from = created_at WHERE counts_from IS NULL;
ALTER TABLE prayer_schedules
    ALTER COLUMN counts_from SET DEFAULT NOW(),
    ALTER COLUMN counts_from SET NOT NULL;
"""

_MIGRATE_READING_FIRST_CHAPTER = """
ALTER TABLE reading_plans
    ADD COLUMN IF NOT EXISTS first_chapter INT CHECK (first_chapter BETWEEN 1 AND 1189);
"""

# -- prayer_points: one tick per person and day. What was ticked before moves to the day both
# had, or else to the day the point was made, and is cleared so that it moves only once. --
_MIGRATE_POINT_DAYS = """
ALTER TABLE prayer_points ADD COLUMN IF NOT EXISTS answered_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS prayer_point_days (
    point_id BIGINT NOT NULL REFERENCES prayer_points(id) ON DELETE CASCADE,
    user_id  BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    day      DATE NOT NULL,
    PRIMARY KEY (point_id, day, user_id)
);

INSERT INTO prayer_point_days (point_id, user_id, day)
    SELECT p.id, ticked.user_id,
        (COALESCE(p.done_at, p.created_at) AT TIME ZONE c.timezone)::date
    FROM prayer_points p JOIN couples c ON c.id = p.couple_id
    CROSS JOIN LATERAL (
        SELECT p.a_user_id AS user_id WHERE p.a_done
        UNION SELECT p.b_user_id WHERE p.b_done
        -- From before each partner had their own tick.
        UNION SELECT MIN(m.user_id) FROM couple_members m
            WHERE m.couple_id = p.couple_id AND p.done AND p.a_user_id IS NULL
    ) ticked
    WHERE ticked.user_id IS NOT NULL
    ON CONFLICT DO NOTHING;
UPDATE prayer_points SET done = FALSE, a_done = FALSE, b_done = FALSE, done_at = NULL
    WHERE done OR a_done OR b_done OR done_at IS NOT NULL;
"""

_MIGRATE_QUESTIONS_AND_NEWS = """
ALTER TABLE push_subscriptions
    ADD COLUMN IF NOT EXISTS news BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS prompts BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS daily_answers (
    couple_id  BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    day        DATE NOT NULL,
    user_id    BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    question   TEXT NOT NULL,
    text       TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (couple_id, day, user_id)
);

CREATE TABLE IF NOT EXISTS news (
    id         BIGSERIAL PRIMARY KEY,
    couple_id  BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    author_id  BIGINT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind       TEXT NOT NULL,
    -- What follows the author's name.
    text       TEXT NOT NULL,
    tag        TEXT NOT NULL,
    -- What is told only once, so undoing and repeating something isn't news again.
    once       TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (couple_id, author_id, once)
);
CREATE INDEX IF NOT EXISTS idx_news_couple ON news(couple_id, id);
"""

# -- partner slots: rows made before the second partner joined name one user twice --
_REPAIR_PARTNER_SLOTS = """
CREATE TEMP TABLE pairs AS
    SELECT couple_id, MIN(user_id) AS a_id, MAX(user_id) AS b_id
    FROM couple_members GROUP BY couple_id HAVING COUNT(*) = 2;
UPDATE prayer_points t SET a_user_id = a_id, b_user_id = b_id
    FROM pairs WHERE t.couple_id = pairs.couple_id AND a_user_id = b_user_id;
UPDATE prayer_confirmations t SET a_user_id = a_id, b_user_id = b_id
    FROM prayer_schedules s JOIN pairs USING (couple_id)
    WHERE t.schedule_id = s.id AND a_user_id = b_user_id;
UPDATE reading_chapters t SET a_user_id = a_id, b_user_id = b_id
    FROM reading_plans p JOIN pairs USING (couple_id)
    WHERE t.plan_id = p.id AND a_user_id = b_user_id;
DROP TABLE pairs;
"""


_MIGRATE_PROFILES = """
ALTER TABLE couple_members
    ADD COLUMN IF NOT EXISTS photo_ref TEXT,
    ADD COLUMN IF NOT EXISTS about TEXT;
"""


async def run_migrations(db_pool: asyncpg.Pool) -> None:
    async with db_pool.acquire() as conn:
        await conn.execute(MIGRATION_SQL)
        await conn.execute(_MIGRATE_PRAYER_POINTS_PARTNER)
        await conn.execute(_MIGRATE_READING_CHAPTERS_CONFIRMED_AT)
        await conn.execute(_MIGRATE_READING_CHAPTERS_NOTES)
        await conn.execute(_MIGRATE_COUPLES_TIMEZONE)
        await conn.execute(_MIGRATE_JOURNAL_AUTHOR)
        await conn.execute(_MIGRATE_JOURNAL_CHAT)
        await conn.execute(_REPAIR_PARTNER_SLOTS)
        await conn.execute(NOTES_SQL)
        await copy_goals(conn)
        await conn.execute(_MIGRATE_ACCOUNTS)
        await conn.execute(_MIGRATE_CALENDAR_REPEATS)
        await conn.execute(_MIGRATE_SCHEDULES_COUNT_FROM)
        await conn.execute(_MIGRATE_READING_FIRST_CHAPTER)
        await conn.execute(_MIGRATE_POINT_DAYS)
        await conn.execute(_MIGRATE_QUESTIONS_AND_NEWS)
        await conn.execute(WALLPAPERS_SQL)
        await conn.execute(_MIGRATE_PROFILES)
        await conn.execute(CHANGES_SQL)
