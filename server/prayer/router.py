from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    PrayerPointCreate,
    PrayerPointUpdate,
    PrayerPointResponse,
    ReminderToggleRequest,
)

prayer_router = APIRouter(prefix="/prayer", tags=["prayer"])

# SELECT list needs the `pp.` prefix (LEFT JOIN users); RETURNING lists must not.
PP_SELECT = "pp.id, pp.couple_id, pp.author_id, pp.title, pp.note, pp.done, pp.done_at, pp.created_at"
PP_RETURN = "id, couple_id, author_id, title, note, done, done_at, created_at"


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


async def _partner_ids(db: asyncpg.Connection, couple_id: int):
    rows = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1 ORDER BY user_id ASC",
        couple_id,
    )
    ids = [r["user_id"] for r in rows]
    return (ids[0], ids[1]) if len(ids) == 2 else (ids[0], ids[0])


def _row_to_point(row) -> PrayerPointResponse:
    return PrayerPointResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        author_id=row["author_id"],
        author_name=row["author_name"] if "author_name" in row else None,
        title=row["title"],
        note=row["note"],
        done=row["done"],
        done_at=row["done_at"],
        created_at=row["created_at"],
    )


@prayer_router.post("/points", response_model=PrayerPointResponse, status_code=201)
async def create_prayer_point(
    body: PrayerPointCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    row = await db.fetchrow(
        f"INSERT INTO prayer_points (couple_id, author_id, title, note) "
        f"VALUES ($1, $2, $3, $4) RETURNING {PP_RETURN}",
        couple_id,
        user_id,
        body.title,
        body.note,
    )
    return _row_to_point(row)


@prayer_router.get("/points", response_model=dict)
async def list_prayer_points(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        f"SELECT {PP_SELECT}, u.name AS author_name FROM prayer_points pp "
        f"LEFT JOIN users u ON u.id = pp.author_id "
        f"WHERE pp.couple_id = $1 ORDER BY pp.created_at DESC",
        couple_id,
    )
    return {"points": [_row_to_point(r) for r in rows]}


@prayer_router.patch("/points/{point_id}", response_model=PrayerPointResponse)
async def update_prayer_point(
    point_id: int,
    body: PrayerPointUpdate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    existing = await db.fetchrow(
        "SELECT id FROM prayer_points WHERE id = $1 AND couple_id = $2",
        point_id,
        couple_id,
    )
    if not existing:
        raise HTTPException(status_code=404, detail="Prayer point not found")

    sets, params, idx = [], [], 1
    for col, val in (("title", body.title), ("note", body.note), ("done", body.done)):
        if val is not None:
            sets.append(f"{col} = ${idx}")
            params.append(val)
            idx += 1
    if body.done is not None:
        sets.append(f"done_at = CASE WHEN ${idx} THEN NOW() ELSE NULL END")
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


@prayer_router.delete("/points/{point_id}", status_code=204)
async def delete_prayer_point(
    point_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    result = await db.execute(
        "DELETE FROM prayer_points WHERE id = $1 AND couple_id = $2",
        point_id,
        couple_id,
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Prayer point not found")
