import asyncio
import logging
from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo

import asyncpg

from couples.members import couple_today, couple_zone
from journal import media
from models import WallpaperResponse, WallpapersResponse
from wallpapers.starters import STARTERS

logger = logging.getLogger(__name__)

_INTERVAL = 3600

# How many of the coming changes an app is told, for when it is offline.
_CHANGES_AHEAD = 30


def _monday(day: date) -> date:
    return day - timedelta(days=day.weekday())


def steps_between(since: date, today: date, every: str) -> int:
    if every == "never":
        return 0
    if every == "weekly":
        since, today = _monday(since), _monday(today)
    days = max((today - since).days, 0)
    return days // 7 if every == "weekly" else days


def change_times(
    since: date, every: str, zone: ZoneInfo, count: int = _CHANGES_AHEAD
) -> list[datetime]:
    """When the pictures after the one of [since] begin."""
    if every == "never":
        return []
    first, days = (_monday(since), 7) if every == "weekly" else (since, 1)
    return [
        datetime.combine(first + timedelta(days=days * n), time(), zone).astimezone(timezone.utc)
        for n in range(1, count + 1)
    ]


async def seed(db: asyncpg.Connection, couple_id: int) -> None:
    await db.execute("INSERT INTO couple_wallpaper (couple_id) VALUES ($1)", couple_id)
    await db.execute(
        "INSERT INTO wallpapers (couple_id, ref, position) "
        "SELECT $1, ref, n FROM unnest($2::text[]) WITH ORDINALITY AS s(ref, n)",
        couple_id,
        list(STARTERS),
    )


async def _pictures(db: asyncpg.Connection, couple_id: int) -> list[asyncpg.Record]:
    return await db.fetch(
        "SELECT * FROM wallpapers WHERE couple_id = $1 AND removed_at IS NULL "
        "ORDER BY position, id",
        couple_id,
    )


async def _today(
    db: asyncpg.Connection, couple_id: int, ids: list[int]
) -> tuple[int | None, str, date]:
    """The picture of today, how often it changes, and what day it is for the couple."""
    row = await db.fetchrow(
        "SELECT current_id, every, since FROM couple_wallpaper WHERE couple_id = $1", couple_id
    )
    today = await couple_today(db, couple_id)
    current = row["current_id"]
    if current in ids:
        steps = steps_between(row["since"], today, row["every"])
        current = ids[(ids.index(current) + steps) % len(ids)]
    else:
        current = None
    return current, row["every"], today


async def settle(db: asyncpg.Connection, couple_id: int) -> tuple[int | None, list[int]]:
    """Writes down today's picture, so that the gallery can change without changing it.

    Returns it and the whole gallery, in order.
    """
    ids = [row["id"] for row in await _pictures(db, couple_id)]
    current, _, today = await _today(db, couple_id, ids)
    await db.execute(
        "UPDATE couple_wallpaper SET current_id = $2, since = $3 WHERE couple_id = $1",
        couple_id,
        current,
        today,
    )
    return current, ids


async def fetch_wallpapers(db: asyncpg.Connection, couple_id: int) -> WallpapersResponse:
    pictures = await _pictures(db, couple_id)
    current, every, today = await _today(db, couple_id, [row["id"] for row in pictures])
    return WallpapersResponse(
        current_id=current,
        every=every,
        changes=change_times(today, every, await couple_zone(db, couple_id)) if current else [],
        pictures=[WallpaperResponse(**row) for row in pictures],
    )


async def photos_of_couple(db: asyncpg.Connection, couple_id: int) -> list[str]:
    """Also those that were removed but could not be deleted yet."""
    rows = await db.fetch(
        "SELECT ref FROM wallpapers WHERE couple_id = $1 AND ref <> ALL($2::text[])",
        couple_id,
        list(STARTERS),
    )
    return [row["ref"] for row in rows]


async def purge_removed(pool: asyncpg.Pool) -> None:
    """Deletes the photos of removed wallpapers. Whatever fails is tried again next time."""
    for row in await pool.fetch(
        "SELECT id, ref FROM wallpapers WHERE removed_at IS NOT NULL ORDER BY removed_at LIMIT 50"
    ):
        if await media.delete_photos([row["ref"]]):
            await pool.execute("DELETE FROM wallpapers WHERE id = $1", row["id"])
        else:
            # Behind the others, so that it never keeps them waiting.
            await pool.execute("UPDATE wallpapers SET removed_at = NOW() WHERE id = $1", row["id"])


async def run_cleanup(pool: asyncpg.Pool) -> None:
    while True:
        try:
            await purge_removed(pool)
        except Exception:
            logger.exception("Removing deleted wallpapers failed")
        await asyncio.sleep(_INTERVAL)
