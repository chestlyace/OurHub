import json
from itertools import groupby
from uuid import uuid4

import asyncpg

# One number per couple for all changes to pages and comments, so a device that was away
# can ask for everything after the last number it has.
# Deltas and contents are JSON as text: half an emoji, which typing can produce, is not
# valid in JSONB.
NOTES_SQL = """
ALTER TABLE couples ADD COLUMN IF NOT EXISTS notes_rev BIGINT NOT NULL DEFAULT 0;
ALTER TABLE push_subscriptions ADD COLUMN IF NOT EXISTS notes BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS note_pages (
    id               UUID PRIMARY KEY,
    couple_id        BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    goal_id          BIGINT UNIQUE,
    rev              BIGINT NOT NULL,
    content          TEXT NOT NULL,
    title            TEXT NOT NULL DEFAULT '',
    kind             TEXT NOT NULL DEFAULT 'page',
    owner_id         BIGINT REFERENCES users(id) ON DELETE SET NULL,
    period           TEXT,
    deadline         DATE,
    reminder_cadence TEXT,
    reminder_hour    INT,
    reminder_minute  INT,
    is_template      BOOLEAN NOT NULL DEFAULT FALSE,
    created_by       BIGINT REFERENCES users(id) ON DELETE SET NULL,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_by       BIGINT REFERENCES users(id) ON DELETE SET NULL,
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at       TIMESTAMPTZ,
    purged_at        TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_note_pages_couple ON note_pages(couple_id);

CREATE TABLE IF NOT EXISTS note_changes (
    couple_id  BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    rev        BIGINT NOT NULL,
    page_id    UUID NOT NULL REFERENCES note_pages(id) ON DELETE CASCADE,
    author_id  BIGINT REFERENCES users(id) ON DELETE SET NULL,
    client_id  UUID NOT NULL,
    delta      TEXT NOT NULL,
    props      TEXT NOT NULL,
    -- The task this change gave to the partner, and the page after it, kept now and then.
    given      TEXT,
    content    TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (couple_id, rev),
    UNIQUE (page_id, client_id)
);
CREATE INDEX IF NOT EXISTS idx_note_changes_page ON note_changes(page_id, rev);

-- The tasks with a reminder, read from the pages' text whenever it changes.
CREATE TABLE IF NOT EXISTS note_tasks (
    page_id   UUID NOT NULL REFERENCES note_pages(id) ON DELETE CASCADE,
    position  INT NOT NULL,
    text      TEXT NOT NULL,
    done      BOOLEAN NOT NULL,
    person_id BIGINT,
    due_on    DATE,
    remind_at TIME,
    PRIMARY KEY (page_id, position)
);

CREATE TABLE IF NOT EXISTS note_comments (
    id          UUID PRIMARY KEY,
    couple_id   BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    page_id     UUID NOT NULL REFERENCES note_pages(id) ON DELETE CASCADE,
    parent_id   UUID REFERENCES note_comments(id) ON DELETE CASCADE,
    rev         BIGINT NOT NULL,
    created_rev BIGINT NOT NULL,
    author_id   BIGINT REFERENCES users(id) ON DELETE SET NULL,
    text        TEXT NOT NULL,
    quote       TEXT NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    edited_at   TIMESTAMPTZ,
    resolved_at TIMESTAMPTZ,
    deleted_at  TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_note_comments_couple_rev ON note_comments(couple_id, rev);
CREATE INDEX IF NOT EXISTS idx_note_comments_page ON note_comments(page_id);
"""

_COPIED = ("title", "owner_id", "period", "deadline", "reminder_cadence", "reminder_hour",
           "reminder_minute")


def _page_text(description: str | None, tasks: list[asyncpg.Record]) -> str:
    ops = []
    lines = (description or "").strip().replace("\r\n", "\n")
    if lines:
        ops.append({"insert": lines + "\n"})
    for task in tasks:
        ops.append({"insert": " ".join(task["title"].split()) or " "})
        state = "checked" if task["done"] else "unchecked"
        ops.append({"insert": "\n", "attributes": {"list": state}})
    return json.dumps(ops or [{"insert": "\n"}], separators=(",", ":"))


async def copy_goals(conn: asyncpg.Connection) -> None:
    """Makes a page of every goal that has none yet. The goals stay as they are."""
    waiting = (
        "FROM goals g WHERE NOT EXISTS (SELECT 1 FROM note_pages p WHERE p.goal_id = g.id)"
    )
    for couple in await conn.fetch(f"SELECT DISTINCT g.couple_id {waiting}"):
        couple_id = couple["couple_id"]
        async with conn.transaction():
            await conn.execute("SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", couple_id)
            goals = await conn.fetch(
                f"SELECT g.* {waiting} AND g.couple_id = $1 ORDER BY g.id", couple_id
            )
            tasks = {
                goal_id: list(rows)
                for goal_id, rows in groupby(
                    await conn.fetch(
                        "SELECT goal_id, title, done FROM goal_tasks WHERE goal_id = ANY($1) "
                        "ORDER BY goal_id, sort_order, id",
                        [g["id"] for g in goals],
                    ),
                    key=lambda row: row["goal_id"],
                )
            }
            for goal in goals:
                await _copy_goal(conn, goal, tasks.get(goal["id"], []))


async def _copy_goal(conn: asyncpg.Connection, goal: asyncpg.Record, tasks: list) -> None:
    page_id, content = uuid4(), _page_text(goal["description"], tasks)
    props = {"kind": "goal", **{name: goal[name] for name in _COPIED}}
    rev = await conn.fetchval(
        "UPDATE couples SET notes_rev = notes_rev + 1 WHERE id = $1 RETURNING notes_rev",
        goal["couple_id"],
    )
    await conn.execute(
        "INSERT INTO note_pages (id, couple_id, goal_id, rev, content, kind, "
        f"{', '.join(_COPIED)}, created_by, created_at, updated_by, updated_at) "
        "VALUES ($1, $2, $3, $4, $5, 'goal', $6, $7, $8, $9, $10, $11, $12, $13, $14, $13, $14)",
        page_id, goal["couple_id"], goal["id"], rev, content,
        *(goal[name] for name in _COPIED), goal["created_by"], goal["created_at"],
    )
    await conn.execute(
        "INSERT INTO note_changes (couple_id, rev, page_id, author_id, client_id, delta, props) "
        "VALUES ($1, $2, $3, $4, $5, $6, $7)",
        goal["couple_id"], rev, page_id, goal["created_by"], uuid4(), content,
        json.dumps(props, default=str),
    )
