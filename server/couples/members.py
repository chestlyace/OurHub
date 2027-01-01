from datetime import date, datetime
from zoneinfo import ZoneInfo

import asyncpg
from fastapi import HTTPException


async def couple_zone(db: asyncpg.Connection, couple_id: int) -> ZoneInfo:
    return ZoneInfo(await db.fetchval("SELECT timezone FROM couples WHERE id = $1", couple_id))


async def couple_today(db: asyncpg.Connection, couple_id: int) -> date:
    return datetime.now(await couple_zone(db, couple_id)).date()


async def partner_ids(db: asyncpg.Connection, couple_id: int) -> tuple[int, int]:
    """The members holding slots a and b. While there is only one, they hold both."""
    rows = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1 ORDER BY user_id ASC",
        couple_id,
    )
    return rows[0]["user_id"], rows[-1]["user_id"]


def slot_of(row, user_id: int, a_id: int) -> str:
    """Which slot of [row] belongs to the user. [row] is None if nothing was ticked yet."""
    if row and row["a_user_id"] == user_id:
        return "a"
    if row and row["b_user_id"] == user_id:
        return "b"
    return "a" if user_id == a_id else "b"


async def get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    couple_id = await db.fetchval(
        "SELECT couple_id FROM couple_members WHERE user_id = $1", user_id
    )
    if couple_id is None:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return couple_id


# Every table with a slot per partner, and how its rows belong to a couple.
_SLOT_TABLES = {
    "prayer_confirmations": "schedule_id IN (SELECT id FROM prayer_schedules WHERE couple_id = $1)",
    "reading_chapters": "plan_id IN (SELECT id FROM reading_plans WHERE couple_id = $1)",
}


async def reassign_slots(db: asyncpg.Connection, couple_id: int, newcomer_id: int) -> None:
    """Gives a new member their slot on unfinished items.

    Slots follow user IDs, so the other member may have to switch slot, taking
    their tick along. Items finished with an earlier partner stay as they are.
    """
    a_id, b_id = await partner_ids(db, couple_id)
    stayed_id = b_id if newcomer_id == a_id else a_id
    ticked = "((a_user_id = $4 AND a_done) OR (b_user_id = $4 AND b_done))"
    for table, belongs in _SLOT_TABLES.items():
        await db.execute(
            f"UPDATE {table} SET a_user_id = $2, b_user_id = $3, "
            f"a_done = ($4 = $2::bigint AND {ticked}), b_done = ($4 = $3::bigint AND {ticked}) "
            f"WHERE {belongs} AND a_user_id IS NOT NULL AND NOT (a_done AND b_done)",
            couple_id, a_id, b_id, stayed_id,
        )
