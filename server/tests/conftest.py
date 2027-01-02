from collections.abc import AsyncGenerator
import os

import asyncpg
import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient

from config import settings
from db.migrate import run_migrations


def _admin_url() -> str:
    password = os.environ["POSTGRES_PASSWORD"]
    return f"postgresql://postgres:{password}@localhost:5432/postgres"


@pytest_asyncio.fixture(scope="session", autouse=True)
async def setup_db():
    test_url = settings.database_url.rsplit("/", 1)[0] + "/ourhub_test"
    admin_conn = await asyncpg.connect(_admin_url())
    try:
        await admin_conn.execute("DROP DATABASE IF EXISTS ourhub_test WITH (FORCE)")
        await admin_conn.execute("CREATE DATABASE ourhub_test OWNER ourhub")
    finally:
        await admin_conn.close()

    import database
    database.pool = await asyncpg.create_pool(test_url)
    await run_migrations(database.pool)
    yield
    await database.pool.close()
    admin_conn = await asyncpg.connect(_admin_url())
    await admin_conn.execute("DROP DATABASE IF EXISTS ourhub_test")
    await admin_conn.close()


@pytest_asyncio.fixture
async def client() -> AsyncGenerator[AsyncClient, None]:
    from main import app
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac


@pytest_asyncio.fixture
async def db() -> AsyncGenerator[asyncpg.Connection, None]:
    import database
    async with database.pool.acquire() as conn:
        yield conn


@pytest_asyncio.fixture(autouse=True)
async def clean_tables(db: asyncpg.Connection):
    yield
    await db.execute("DELETE FROM push_deliveries")
    await db.execute("DELETE FROM push_subscriptions")
    await db.execute("DELETE FROM news")
    await db.execute("DELETE FROM daily_answers")
    await db.execute("DELETE FROM reading_chapters")
    await db.execute("DELETE FROM reading_plans")
    await db.execute("DELETE FROM prayer_confirmations")
    await db.execute("DELETE FROM prayer_schedules")
    await db.execute("DELETE FROM prayer_point_days")
    await db.execute("DELETE FROM prayer_points")
    await db.execute("DELETE FROM journal_reactions")
    await db.execute("DELETE FROM journal_reads")
    await db.execute("DELETE FROM journal_entries")
    await db.execute("DELETE FROM note_comments")
    await db.execute("DELETE FROM note_tasks")
    await db.execute("DELETE FROM note_changes")
    await db.execute("DELETE FROM note_pages")
    await db.execute("DELETE FROM goal_tasks")
    await db.execute("DELETE FROM goals")
    await db.execute("DELETE FROM calendar_events")
    await db.execute("DELETE FROM couple_wallpaper")
    await db.execute("DELETE FROM wallpapers")
    await db.execute("DELETE FROM couple_members")
    await db.execute("DELETE FROM couples")
    await db.execute("DELETE FROM users")
