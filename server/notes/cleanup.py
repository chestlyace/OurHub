import asyncio
import logging
from uuid import UUID

import asyncpg

from journal import media
from notes import delta

logger = logging.getLogger(__name__)

KEEP_DELETED_DAYS = 30
_INTERVAL = 3600


def _photos(deltas: list[asyncpg.Record]) -> set[str]:
    return {ref for row in deltas for ref in delta.embeds(delta.parse(row["delta"]), "image")}


async def photos_of_couple(db: asyncpg.Connection, couple_id: int) -> list[str]:
    return list(_photos(await db.fetch(
        "SELECT delta FROM note_changes WHERE couple_id = $1 AND strpos(delta, '\"image\"') > 0",
        couple_id,
    )))


async def _photos_only_in(db: asyncpg.Pool, page_id: UUID) -> list[str]:
    """Templates and pages made from them share their photos."""
    refs = _photos(await db.fetch(
        "SELECT delta FROM note_changes WHERE page_id = $1 AND strpos(delta, '\"image\"') > 0",
        page_id,
    ))
    return [
        ref for ref in refs
        if not await db.fetchval(
            "SELECT 1 FROM note_changes c JOIN note_pages p ON p.id = c.page_id "
            "WHERE p.couple_id = (SELECT couple_id FROM note_pages WHERE id = $1) "
            "AND c.page_id <> $1 AND strpos(c.delta, $2) > 0 LIMIT 1",
            page_id,
            ref,
        )
    ]


async def purge_deleted(pool: asyncpg.Pool) -> None:
    """Empties pages deleted a while ago. The row stays, so an old goal isn't copied again."""
    for row in await pool.fetch(
        "SELECT id, couple_id FROM note_pages WHERE purged_at IS NULL "
        "AND deleted_at < NOW() - make_interval(days => $1) LIMIT 50",
        KEEP_DELETED_DAYS,
    ):
        # From here on it can't be brought back, so its photos may go.
        async with pool.acquire() as db, db.transaction():
            await db.execute(
                "SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", row["couple_id"]
            )
            await db.execute(
                "UPDATE note_pages SET purged_at = NOW() WHERE id = $1 "
                "AND deleted_at < NOW() - make_interval(days => $2)",
                row["id"],
                KEEP_DELETED_DAYS,
            )
    # Those that still have their text: removing the photos may have failed before.
    for row in await pool.fetch(
        "SELECT id FROM note_pages WHERE purged_at IS NOT NULL AND content <> '[]' LIMIT 50"
    ):
        page_id = row["id"]
        if not await media.delete_photos(await _photos_only_in(pool, page_id)):
            continue
        async with pool.acquire() as db, db.transaction():
            await db.execute(
                "UPDATE note_pages SET content = '[]', title = '' WHERE id = $1", page_id
            )
            for table in ("note_tasks", "note_comments"):
                await db.execute(f"DELETE FROM {table} WHERE page_id = $1", page_id)
            # The deletion itself stays, for devices that haven't heard of it.
            await db.execute(
                "DELETE FROM note_changes WHERE page_id = $1 AND rev IS DISTINCT FROM ("
                "SELECT MAX(rev) FROM note_changes WHERE page_id = $1 AND strpos(props, $2) > 0)",
                page_id,
                '"deleted":true',
            )
            await db.execute(
                "UPDATE note_changes SET delta = '[]', props = $2, given = NULL, content = NULL "
                "WHERE page_id = $1",
                page_id,
                '{"deleted":true}',
            )


async def run_cleanup(pool: asyncpg.Pool) -> None:
    while True:
        try:
            await purge_deleted(pool)
        except Exception:
            logger.exception("Removing deleted notes failed")
        await asyncio.sleep(_INTERVAL)
