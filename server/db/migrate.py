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


async def run_migrations(db_pool: asyncpg.Pool) -> None:
    async with db_pool.acquire() as conn:
        await conn.execute(MIGRATION_SQL)
        await conn.execute(_MIGRATE_PRAYER_POINTS_PARTNER)
        await conn.execute(_MIGRATE_READING_CHAPTERS_CONFIRMED_AT)
        await conn.execute(_MIGRATE_READING_CHAPTERS_NOTES)
        await conn.execute(_MIGRATE_COUPLES_TIMEZONE)
        await conn.execute(_MIGRATE_JOURNAL_AUTHOR)
        await conn.execute(_REPAIR_PARTNER_SLOTS)

        # Backfill prayer_points partner columns from couple_members
        await conn.execute("""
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
