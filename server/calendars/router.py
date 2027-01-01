from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    CreateCalendarEventRequest,
    UpdateCalendarEventRequest,
    CalendarEventResponse,
    CalendarEventListResponse,
    GoogleExportRequest,
)

calendar_router = APIRouter(prefix="/calendar", tags=["calendar"])

EVENT_COLUMNS = (
    "id, couple_id, created_by, title, start_at, end_at, all_day, "
    "location, is_major, reminder_lead_minutes, google_event_id"
)


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


def _row_to_event(row) -> CalendarEventResponse:
    return CalendarEventResponse(**dict(row))


@calendar_router.post("", response_model=CalendarEventResponse, status_code=201)
async def create_event(
    body: CreateCalendarEventRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        "INSERT INTO calendar_events "
        "(couple_id, created_by, title, start_at, end_at, all_day, location, is_major, reminder_lead_minutes) "
        "VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) "
        f"RETURNING {EVENT_COLUMNS}",
        couple_id,
        user_id,
        body.title,
        body.start_at,
        body.end_at,
        body.all_day,
        body.location,
        body.is_major,
        body.reminder_lead_minutes,
    )
    return _row_to_event(row)


@calendar_router.get("", response_model=CalendarEventListResponse)
async def list_events(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    rows = await db.fetch(
        f"SELECT {EVENT_COLUMNS} FROM calendar_events "
        "WHERE couple_id = $1 ORDER BY start_at",
        couple_id,
    )
    events = [_row_to_event(r) for r in rows]
    return CalendarEventListResponse(events=events, total=len(events))


@calendar_router.patch("/{event_id}", response_model=CalendarEventResponse)
async def update_event(
    event_id: int,
    body: UpdateCalendarEventRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    existing = await db.fetchrow(
        "SELECT id, start_at, end_at FROM calendar_events WHERE id = $1 AND couple_id = $2",
        event_id,
        couple_id,
    )
    if not existing:
        raise HTTPException(status_code=404, detail="Event not found")

    provided = body.model_fields_set
    start_at = body.start_at or existing["start_at"]
    end_at = body.end_at if "end_at" in provided else existing["end_at"]
    if end_at and end_at < start_at:
        raise HTTPException(status_code=422, detail="end_at must not be before start_at")

    nullable_columns = {"end_at", "location", "reminder_lead_minutes"}
    sets: list[str] = []
    params: list = []
    idx = 1
    for column, value in (
        ("title", body.title),
        ("start_at", body.start_at),
        ("end_at", body.end_at),
        ("all_day", body.all_day),
        ("location", body.location),
        ("is_major", body.is_major),
        ("reminder_lead_minutes", body.reminder_lead_minutes),
    ):
        if column in provided and (value is not None or column in nullable_columns):
            sets.append(f"{column} = ${idx}")
            params.append(value)
            idx += 1

    if sets:
        params.append(event_id)
        await db.execute(
            f"UPDATE calendar_events SET {', '.join(sets)} WHERE id = ${idx}",
            *params,
        )

    row = await db.fetchrow(
        f"SELECT {EVENT_COLUMNS} FROM calendar_events WHERE id = $1",
        event_id,
    )
    return _row_to_event(row)


@calendar_router.delete("/{event_id}", status_code=204)
async def delete_event(
    event_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    result = await db.execute(
        "DELETE FROM calendar_events WHERE id = $1 AND couple_id = $2",
        event_id,
        couple_id,
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Event not found")


@calendar_router.post("/{event_id}/google-exported", response_model=CalendarEventResponse)
async def mark_google_exported(
    event_id: int,
    body: GoogleExportRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    row = await db.fetchrow(
        f"UPDATE calendar_events SET google_event_id = $1 "
        f"WHERE id = $2 AND couple_id = $3 RETURNING {EVENT_COLUMNS}",
        body.google_event_id,
        event_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Event not found")
    return _row_to_event(row)
