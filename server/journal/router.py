from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Query
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    CreateJournalEntryRequest,
    JournalEntryResponse,
    JournalListResponse,
)

journal_router = APIRouter(prefix="/journal", tags=["journal"])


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
    from_date: str | None = Query(None, alias="from"),
    to_date: str | None = Query(None, alias="to"),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    conditions = ["je.couple_id = $1"]
    params: list = [couple_id]
    idx = 2

    if from_date:
        conditions.append(f"je.created_at >= ${idx}")
        params.append(datetime.fromisoformat(from_date.replace("Z", "+00:00")))
        idx += 1

    if to_date:
        conditions.append(f"je.created_at <= ${idx}")
        params.append(datetime.fromisoformat(to_date.replace("Z", "+00:00")))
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
        f"SELECT je.id, je.couple_id, je.author_id, je.text, je.mood, je.voice_url, je.image_urls, je.created_at, "
        f"cm.name as author_name, cm.favorite_color as author_favorite_color "
        f"FROM journal_entries je "
        f"JOIN couple_members cm ON cm.user_id = je.author_id "
        f"WHERE {where} "
        f"ORDER BY je.created_at DESC "
        f"LIMIT ${idx} OFFSET ${idx + 1}",
        *params,
    )

    entries = [
        JournalEntryResponse(
            id=r["id"],
            couple_id=r["couple_id"],
            author_id=r["author_id"],
            author_name=r["author_name"],
            author_favorite_color=r["author_favorite_color"],
            text=r["text"],
            mood=r["mood"],
            voice_url=r["voice_url"],
            image_urls=r["image_urls"] or [],
            created_at=r["created_at"],
        )
        for r in rows
    ]

    return JournalListResponse(
        entries=entries,
        total=total,
        page=page,
        has_more=(offset + per_page) < total,
    )


@journal_router.get("/entries/{entry_id}", response_model=JournalEntryResponse)
async def get_entry(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        "SELECT je.id, je.couple_id, je.author_id, je.text, je.mood, je.voice_url, je.image_urls, je.created_at, "
        "cm.name as author_name, cm.favorite_color as author_favorite_color "
        "FROM journal_entries je "
        "JOIN couple_members cm ON cm.user_id = je.author_id "
        "WHERE je.id = $1 AND je.couple_id = $2",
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
