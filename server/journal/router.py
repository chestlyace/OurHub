import json
from datetime import datetime, timezone, date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, WebSocket, WebSocketDisconnect
from websockets.exceptions import ConnectionClosed
import asyncpg

from auth.security import decode_token, get_current_user
from config import settings
import database as db_module
from database import get_db
from models import (
    CreateJournalEntryRequest,
    JournalEntryResponse,
    JournalListResponse,
    JournalStreakResponse,
    MediaConfigResponse,
    StreakCalendarResponse,
    StreakCalendarDay,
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


@journal_router.get("/streak", response_model=JournalStreakResponse)
async def get_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    members = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    if len(members) < 2:
        return JournalStreakResponse(current_streak=0, longest_streak=0)

    partner_ids = [m["user_id"] for m in members]

    rows = await db.fetch(
        "SELECT DATE(created_at) as day, author_id "
        "FROM journal_entries "
        "WHERE couple_id = $1 "
        "GROUP BY DATE(created_at), author_id",
        couple_id,
    )

    day_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in day_authors:
            day_authors[d] = set()
        day_authors[d].add(row["author_id"])

    complete_days = sorted(
        d for d, authors in day_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    if not complete_days:
        return JournalStreakResponse(current_streak=0, longest_streak=0)

    today = date.today()
    current_streak = 0
    check_date = today
    while check_date in day_authors and all(
        pid in day_authors[check_date] for pid in partner_ids
    ):
        current_streak += 1
        check_date -= timedelta(days=1)

    if current_streak == 0:
        yesterday = today - timedelta(days=1)
        check_date = yesterday
        while check_date in day_authors and all(
            pid in day_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)

    longest_streak = 1
    run = 1
    for i in range(1, len(complete_days)):
        if complete_days[i] - complete_days[i - 1] == timedelta(days=1):
            run += 1
            longest_streak = max(longest_streak, run)
        else:
            run = 1

    longest_streak = max(longest_streak, current_streak)

    return JournalStreakResponse(
        current_streak=current_streak,
        longest_streak=longest_streak,
    )


@journal_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def streak_calendar(
    month: int = Query(None, ge=1, le=12),
    year: int = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    today = date.today()
    target_month = month or today.month
    target_year = year or today.year

    first_day = date(target_year, target_month, 1)
    if target_month == 12:
        last_day = date(target_year + 1, 1, 1) - timedelta(days=1)
    else:
        last_day = date(target_year, target_month + 1, 1) - timedelta(days=1)

    members = await db.fetch(
        "SELECT user_id, name, favorite_color FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    partner_ids = [m["user_id"] for m in members]
    partners = [
        {"user_id": m["user_id"], "name": m["name"], "favorite_color": m["favorite_color"]}
        for m in members
    ]

    rows = await db.fetch(
        "SELECT DATE(created_at AT TIME ZONE 'Africa/Lagos') as day, author_id "
        "FROM journal_entries "
        "WHERE couple_id = $1 AND DATE(created_at AT TIME ZONE 'Africa/Lagos') BETWEEN $2 AND $3",
        couple_id,
        first_day,
        last_day,
    )

    day_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in day_authors:
            day_authors[d] = set()
        day_authors[d].add(row["author_id"])

    calendar_days = []
    current = first_day
    while current <= last_day:
        authors = list(day_authors.get(current, set()))
        is_complete = all(pid in authors for pid in partner_ids) and len(partner_ids) > 0
        calendar_days.append(
            StreakCalendarDay(
                date=current.isoformat(),
                authors=authors,
                is_complete=is_complete,
            )
        )
        current += timedelta(days=1)

    complete_days = sorted(
        d for d, authors in day_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    current_streak = 0
    if complete_days:
        check_date = today
        while check_date in day_authors and all(
            pid in day_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)

        if current_streak == 0:
            yesterday = today - timedelta(days=1)
            check_date = yesterday
            while check_date in day_authors and all(
                pid in day_authors[check_date] for pid in partner_ids
            ):
                current_streak += 1
                check_date -= timedelta(days=1)

    longest_streak = 1
    if complete_days:
        run = 1
        for i in range(1, len(complete_days)):
            if complete_days[i] - complete_days[i - 1] == timedelta(days=1):
                run += 1
                longest_streak = max(longest_streak, run)
            else:
                run = 1
        longest_streak = max(longest_streak, current_streak)

    return StreakCalendarResponse(
        days=calendar_days,
        current_streak=current_streak,
        longest_streak=longest_streak,
        total_complete_days=len(complete_days),
        partners=partners,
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


async def ws_journal(websocket: WebSocket, token: str = Query(...)):
    try:
        payload = decode_token(token)
        user_id = int(payload["sub"])
    except Exception:
        await websocket.close(code=4001, reason="Invalid token")
        return

    async with db_module.pool.acquire() as db:
        row = await db.fetchrow(
            "SELECT couple_id FROM couple_members WHERE user_id = $1",
            user_id,
        )
        if not row:
            await websocket.close(code=4004, reason="Not part of a couple")
            return
        couple_id = row["couple_id"]

    await websocket.accept()

    async with db_module.pool.acquire() as listener_conn:
        async def _on_notify(_conn, _pid, _channel, payload):
            try:
                data = json.loads(payload)
                if data.get("couple_id") == couple_id:
                    await websocket.send_json({"type": "new_entry", "entry_id": data["id"], "author_id": data.get("author_id"), "created_at": data.get("created_at")})
            except Exception:
                pass

        await listener_conn.add_listener("journal_entry", _on_notify)

        try:
            while True:
                await websocket.receive_text()
        except (WebSocketDisconnect, ConnectionClosed):
            pass
        finally:
            await listener_conn.remove_listener("journal_entry", _on_notify)
