from fastapi import APIRouter, Depends, HTTPException, Query
import asyncpg

import streaks
from auth.security import get_current_user
from config import settings
from database import get_db
from models import (
    CreateJournalEntryRequest,
    JournalEntryResponse,
    JournalListResponse,
    MediaConfigResponse,
    StreakCalendarResponse,
    StreakResponse,
    UtcDatetime,
)

journal_router = APIRouter(prefix="/journal", tags=["journal"])

# A member's current name and color, or those they had when they left the couple.
ENTRY_SELECT = (
    "SELECT je.id, je.couple_id, je.author_id, je.text, je.mood, je.voice_url, je.image_urls, "
    "je.created_at, COALESCE(cm.name, je.author_name) AS author_name, "
    "CASE WHEN cm.id IS NULL THEN je.author_favorite_color ELSE cm.favorite_color END "
    "AS author_favorite_color "
    "FROM journal_entries je LEFT JOIN couple_members cm "
    "ON cm.user_id = je.author_id AND cm.couple_id = je.couple_id "
)


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


def _row_to_entry(row, author_name=None, author_favorite_color=None) -> JournalEntryResponse:
    return JournalEntryResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        author_id=row["author_id"],
        author_name=author_name,
        author_favorite_color=author_favorite_color,
        text=row["text"],
        mood=row["mood"],
        voice_url=row["voice_url"],
        image_urls=row["image_urls"] or [],
        created_at=row["created_at"],
    )


@journal_router.post("/entries", response_model=JournalEntryResponse, status_code=201)
async def create_entry(
    body: CreateJournalEntryRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        "INSERT INTO journal_entries (couple_id, author_id, text, mood, voice_url, image_urls) "
        "VALUES ($1, $2, $3, $4, $5, $6) "
        "RETURNING id, couple_id, author_id, text, mood, voice_url, image_urls, created_at",
        couple_id,
        user_id,
        body.text,
        body.mood,
        body.voice_url,
        body.image_urls,
    )

    member = await db.fetchrow(
        "SELECT name, favorite_color FROM couple_members WHERE user_id = $1",
        user_id,
    )

    return _row_to_entry(row, member["name"], member["favorite_color"])


@journal_router.get("/entries", response_model=JournalListResponse)
async def list_entries(
    page: int = Query(1, ge=1),
    per_page: int = Query(20, ge=1, le=100),
    from_date: UtcDatetime | None = Query(None, alias="from"),
    to_date: UtcDatetime | None = Query(None, alias="to"),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    conditions = ["je.couple_id = $1"]
    params: list = [couple_id]
    idx = 2

    if from_date:
        conditions.append(f"je.created_at >= ${idx}")
        params.append(from_date)
        idx += 1

    if to_date:
        conditions.append(f"je.created_at <= ${idx}")
        params.append(to_date)
        idx += 1

    where = " AND ".join(conditions)

    count_row = await db.fetchrow(
        f"SELECT COUNT(*) as total FROM journal_entries je WHERE {where}",
        *params,
    )
    total = count_row["total"]

    offset = (page - 1) * per_page
    params.extend([per_page, offset])

    rows = await db.fetch(
        f"{ENTRY_SELECT} WHERE {where} "
        f"ORDER BY je.created_at DESC, je.id DESC "
        f"LIMIT ${idx} OFFSET ${idx + 1}",
        *params,
    )

    entries = [_row_to_entry(r, r["author_name"], r["author_favorite_color"]) for r in rows]

    return JournalListResponse(
        entries=entries,
        total=total,
        page=page,
        has_more=(offset + per_page) < total,
    )


async def _activity(db: asyncpg.Connection, couple_id: int, zone):
    return await db.fetch(
        "SELECT DISTINCT (created_at AT TIME ZONE $2)::date AS day, author_id AS user_id "
        "FROM journal_entries WHERE couple_id = $1",
        couple_id,
        str(zone),
    )


@journal_router.get("/streak", response_model=StreakResponse)
async def journal_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await streaks.streak(db, await _get_couple_id(db, user_id), _activity)


@journal_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def journal_streak_calendar(
    month: int | None = Query(None, ge=1, le=12),
    year: int | None = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await streaks.streak_calendar(
        db, await _get_couple_id(db, user_id), _activity, month, year
    )


@journal_router.get("/entries/{entry_id}", response_model=JournalEntryResponse)
async def get_entry(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        f"{ENTRY_SELECT} WHERE je.id = $1 AND je.couple_id = $2",
        entry_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Entry not found")

    return _row_to_entry(row, row["author_name"], row["author_favorite_color"])


@journal_router.delete("/entries/{entry_id}", status_code=204)
async def delete_entry(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        "SELECT id FROM journal_entries WHERE id = $1 AND couple_id = $2",
        entry_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Entry not found")

    owner = await db.fetchval(
        "SELECT author_id FROM journal_entries WHERE id = $1",
        entry_id,
    )
    if owner != user_id:
        raise HTTPException(status_code=403, detail="Can only delete your own entries")

    await db.execute("DELETE FROM journal_entries WHERE id = $1", entry_id)


@journal_router.post("/media/sign", response_model=MediaConfigResponse)
async def media_sign(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await _get_couple_id(db, user_id)

    return MediaConfigResponse(
        cloud_name=settings.cloudinary_cloud_name,
        upload_preset=settings.cloudinary_upload_preset,
    )
