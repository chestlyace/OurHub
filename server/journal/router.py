from calendar import isleap
from datetime import date, datetime, time

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, Response
from fastapi.responses import StreamingResponse
import asyncpg

import database
import streaks
from auth.security import get_current_user
from couples.members import couple_zone
from database import get_db
from journal import live, media
from journal.entries import ENTRY_SELECT, fetch_entry, fetch_receipts, to_response
from models import (
    CreateJournalEntryRequest,
    EditJournalEntryRequest,
    JournalEntryResponse,
    JournalMemoriesResponse,
    JournalMood,
    JournalMoodsResponse,
    JournalPageResponse,
    JournalReceipt,
    ReactionRequest,
    SignUploadRequest,
    SignUploadResponse,
    StreakCalendarResponse,
    StreakResponse,
    UpdateReceiptRequest,
)
from push.messages import push_message

journal_router = APIRouter(prefix="/journal", tags=["journal"])


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


async def _lock_couple(db: asyncpg.Connection, couple_id: int, user_id: int) -> None:
    """Allows one change at a time, so IDs, change numbers and commits share one order.

    Every change takes this lock first. The user may have left while waiting for it.
    """
    await db.execute("SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", couple_id)
    if await _get_couple_id(db, user_id) != couple_id:
        raise HTTPException(status_code=404, detail="Not part of a couple")


async def _author_of(db: asyncpg.Connection, couple_id: int, entry_id: int) -> asyncpg.Record:
    """The entry's author and whether it was deleted."""
    row = await db.fetchrow(
        "SELECT author_id, deleted_at IS NOT NULL AS deleted FROM journal_entries "
        "WHERE id = $1 AND couple_id = $2",
        entry_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Entry not found")
    return row


@journal_router.post("/entries", response_model=JournalEntryResponse, status_code=201)
async def create_entry(
    body: CreateJournalEntryRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    # Given back before the notification is sent, which needs a connection itself.
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    couple_id = await _get_couple_id(db, user_id)
    for ref in [*body.image_urls, *([body.voice_url] if body.voice_url else [])]:
        if not media.belongs_to(ref, couple_id):
            raise HTTPException(status_code=422, detail="Unknown photo or voice note")

    async with db.transaction():
        await _lock_couple(db, couple_id, user_id)
        entry_id = body.client_id and await db.fetchval(
            "SELECT id FROM journal_entries "
            "WHERE couple_id = $1 AND author_id = $2 AND client_id = $3",
            couple_id,
            user_id,
            body.client_id,
        )
        is_new = not entry_id
        if is_new:
            if body.reply_to_id and not await db.fetchval(
                "SELECT 1 FROM journal_entries WHERE id = $1 AND couple_id = $2",
                body.reply_to_id,
                couple_id,
            ):
                raise HTTPException(status_code=422, detail="The message replied to was not found")
            entry_id = await db.fetchval(
                "INSERT INTO journal_entries (couple_id, author_id, client_id, text, mood, "
                "voice_url, image_urls, media, reply_to_id) "
                "VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING id",
                couple_id,
                user_id,
                body.client_id,
                body.text,
                body.mood,
                body.voice_url,
                body.image_urls,
                body.media.model_dump_json() if body.media else None,
                body.reply_to_id,
            )
    entry = await fetch_entry(db, couple_id, entry_id)
    if is_new:
        background.add_task(push_message, database.pool, entry)
    return entry


@journal_router.get("/entries", response_model=JournalPageResponse)
async def list_entries(
    before: int | None = Query(None, ge=1),
    limit: int = Query(50, ge=1, le=500),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """Entries older than [before], newest first. Later changes follow from /sync after [rev]."""
    couple_id = await _get_couple_id(db, user_id)
    # Read before the entries, so a change made in between is sent again, not missed.
    rev = await db.fetchval("SELECT journal_rev FROM couples WHERE id = $1", couple_id)
    rows = await db.fetch(
        f"{ENTRY_SELECT} WHERE je.couple_id = $1 AND je.deleted_at IS NULL "
        "AND ($2::bigint IS NULL OR je.id < $2) ORDER BY je.id DESC LIMIT $3",
        couple_id,
        before,
        limit + 1,
    )
    return JournalPageResponse(
        entries=[to_response(r) for r in rows[:limit]],
        has_more=len(rows) > limit,
        rev=rev,
        receipts=await fetch_receipts(db, couple_id),
    )


@journal_router.get("/sync", response_model=JournalPageResponse)
async def sync_entries(
    after: int = Query(ge=0),
    limit: int = Query(200, ge=1, le=500),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """Everything added, edited, reacted to or deleted after change number [after]."""
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        f"{ENTRY_SELECT} WHERE je.couple_id = $1 AND je.rev > $2 ORDER BY je.rev LIMIT $3",
        couple_id,
        after,
        limit + 1,
    )
    page = rows[:limit]
    return JournalPageResponse(
        entries=[to_response(r) for r in page],
        has_more=len(rows) > limit,
        rev=page[-1]["rev"] if page else after,
        receipts=await fetch_receipts(db, couple_id),
    )


@journal_router.get("/search", response_model=list[JournalEntryResponse])
async def search_entries(
    q: str = Query(min_length=1, max_length=100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        f"{ENTRY_SELECT} WHERE je.couple_id = $1 AND je.deleted_at IS NULL "
        "AND strpos(lower(je.text), lower($2)) > 0 ORDER BY je.id DESC LIMIT 50",
        couple_id,
        q,
    )
    return [to_response(r) for r in rows]


@journal_router.get("/memories", response_model=JournalMemoriesResponse)
async def memories(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """What was written on this day in earlier years, newest first."""
    couple_id = await _get_couple_id(db, user_id)
    zone = await couple_zone(db, couple_id)
    today = datetime.now(zone).date()
    days = [f"{today:%m-%d}"]
    if days == ["02-28"] and not isleap(today.year):
        days.append("02-29")
    rows = await db.fetch(
        f"{ENTRY_SELECT} WHERE je.couple_id = $1 AND je.deleted_at IS NULL "
        "AND (je.text <> '' OR je.voice_url IS NOT NULL OR cardinality(je.image_urls) > 0) "
        "AND to_char(je.created_at AT TIME ZONE $2, 'MM-DD') = ANY($3) AND je.created_at < $4 "
        "ORDER BY je.created_at DESC, je.id DESC LIMIT 20",
        couple_id,
        str(zone),
        days,
        datetime.combine(today, time(), zone),
    )
    return JournalMemoriesResponse(entries=[to_response(r) for r in rows])


@journal_router.get("/moods", response_model=JournalMoodsResponse)
async def moods(
    month: int | None = Query(None, ge=1, le=12),
    year: int | None = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """Every mood of a month, oldest first."""
    couple_id = await _get_couple_id(db, user_id)
    zone = await couple_zone(db, couple_id)
    today = datetime.now(zone).date()
    first = date(year or today.year, month or today.month, 1)
    rows = await db.fetch(
        "SELECT (created_at AT TIME ZONE $2)::date AS day, author_id AS user_id, mood, "
        "id AS entry_id FROM journal_entries "
        "WHERE couple_id = $1 AND deleted_at IS NULL AND mood <> '' "
        "AND date_trunc('month', created_at AT TIME ZONE $2)::date = $3 ORDER BY created_at, id",
        couple_id,
        str(zone),
        first,
    )
    return JournalMoodsResponse(moods=[JournalMood(**r) for r in rows])


@journal_router.put("/receipts", status_code=204, response_class=Response)
async def update_receipt(
    body: UpdateReceiptRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    newest = await db.fetchval(
        "SELECT COALESCE(MAX(id), 0) FROM journal_entries WHERE couple_id = $1", couple_id
    )
    read_id = min(body.read_id, newest)
    row = await db.fetchrow(
        "INSERT INTO journal_reads AS r (couple_id, user_id, delivered_id, read_id) "
        "VALUES ($1, $2, $3, $4) ON CONFLICT (couple_id, user_id) DO UPDATE "
        "SET delivered_id = GREATEST(r.delivered_id, EXCLUDED.delivered_id), "
        "read_id = GREATEST(r.read_id, EXCLUDED.read_id) "
        "WHERE r.delivered_id < EXCLUDED.delivered_id OR r.read_id < EXCLUDED.read_id "
        "RETURNING user_id, delivered_id, read_id",
        couple_id,
        user_id,
        max(min(body.delivered_id, newest), read_id),
        read_id,
    )
    if row:
        live.broadcast(couple_id, {"type": "receipt", **JournalReceipt(**row).model_dump()})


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
    entry = await fetch_entry(db, await _get_couple_id(db, user_id), entry_id)
    if not entry or entry.deleted:
        raise HTTPException(status_code=404, detail="Entry not found")
    return entry


@journal_router.patch("/entries/{entry_id}", response_model=JournalEntryResponse)
async def edit_entry(
    entry_id: int,
    body: EditJournalEntryRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    async with db.transaction():
        await _lock_couple(db, couple_id, user_id)
        row = await _author_of(db, couple_id, entry_id)
        if row["deleted"]:
            raise HTTPException(status_code=404, detail="Entry not found")
        if row["author_id"] != user_id:
            raise HTTPException(status_code=403, detail="Can only edit your own entries")
        if not await db.fetchval(
            "SELECT $2 <> '' OR mood IS NOT NULL OR voice_url IS NOT NULL "
            "OR COALESCE(cardinality(image_urls), 0) > 0 FROM journal_entries WHERE id = $1",
            entry_id,
            body.text.strip(),
        ):
            raise HTTPException(status_code=422, detail="A message cannot be empty")
        await db.execute(
            "UPDATE journal_entries SET rev = rev, text = $2, edited_at = NOW() WHERE id = $1",
            entry_id,
            body.text,
        )
    return await fetch_entry(db, couple_id, entry_id)


@journal_router.delete("/entries/{entry_id}", status_code=204)
async def delete_entry(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """Leaves an empty marker: the partner's device learns of it, and the day keeps its streak."""
    couple_id = await _get_couple_id(db, user_id)
    async with db.transaction():
        await _lock_couple(db, couple_id, user_id)
        row = await _author_of(db, couple_id, entry_id)
        if row["author_id"] != user_id:
            raise HTTPException(status_code=403, detail="Can only delete your own entries")
        if row["deleted"]:
            return
        await db.execute("DELETE FROM journal_reactions WHERE entry_id = $1", entry_id)
        await db.execute(
            "UPDATE journal_entries SET rev = rev, text = '', mood = NULL, media = NULL, "
            "reply_to_id = NULL, edited_at = NULL, deleted_at = NOW() WHERE id = $1",
            entry_id,
        )


async def _react(
    db: asyncpg.Connection, user_id: int, entry_id: int, emoji: str | None
) -> JournalEntryResponse:
    couple_id = await _get_couple_id(db, user_id)
    async with db.transaction():
        await _lock_couple(db, couple_id, user_id)
        if (await _author_of(db, couple_id, entry_id))["deleted"]:
            raise HTTPException(status_code=404, detail="Entry not found")
        if emoji is None:
            await db.execute(
                "DELETE FROM journal_reactions WHERE entry_id = $1 AND user_id = $2",
                entry_id,
                user_id,
            )
        else:
            await db.execute(
                "INSERT INTO journal_reactions (entry_id, user_id, emoji) VALUES ($1, $2, $3) "
                "ON CONFLICT (entry_id, user_id) DO UPDATE SET emoji = EXCLUDED.emoji",
                entry_id,
                user_id,
                emoji,
            )
        await db.execute("UPDATE journal_entries SET rev = rev WHERE id = $1", entry_id)
    return await fetch_entry(db, couple_id, entry_id)


@journal_router.put("/entries/{entry_id}/reaction", response_model=JournalEntryResponse)
async def react(
    entry_id: int,
    body: ReactionRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _react(db, user_id, entry_id, body.emoji)


@journal_router.delete("/entries/{entry_id}/reaction", response_model=JournalEntryResponse)
async def remove_reaction(
    entry_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _react(db, user_id, entry_id, None)


@journal_router.post("/media/sign", response_model=SignUploadResponse)
async def sign_upload(
    body: SignUploadRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    return media.sign_upload(couple_id, body.kind)


@journal_router.get("/media/{couple_id}/{name}")
async def get_media(
    couple_id: int,
    name: str,
    variant: media.Variant = "original",
    user_id: int = Depends(get_current_user),
):
    # Not get_db: it would hold a database connection for the whole download.
    if await _get_couple_id(database.pool, user_id) != couple_id:
        raise HTTPException(status_code=404, detail="File not found")
    content, media_type = await media.open_file(f"{media.FOLDER}/{couple_id}/{name}", variant)
    return StreamingResponse(
        content,
        media_type=media_type,
        headers={"Cache-Control": "private, max-age=31536000, immutable"},
    )
