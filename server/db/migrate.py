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
"""


async def run_migrations(db_pool: asyncpg.Pool) -> None:
    async with db_pool.acquire() as conn:
        await conn.execute(MIGRATION_SQL)
