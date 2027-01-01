from datetime import date, datetime, timedelta

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
import asyncpg

import database
from auth.security import get_current_user
from couples.members import couple_zone
from database import get_db
from models import (
    CreateCalendarEventRequest,
    UpdateCalendarEventRequest,
    CalendarEventResponse,
    CalendarEventListResponse,
    GoogleExportRequest,
)
from news.tell import tell_partner

calendar_router = APIRouter(prefix="/calendar", tags=["calendar"])

EVENT_COLUMNS = (
    "id, couple_id, created_by, title, start_at, end_at, all_day, "
    "location, is_major, reminder_lead_minutes, google_event_id, repeat, repeat_until"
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


async def _check_repeat_until(
    db: asyncpg.Connection, couple_id: int, start_at: datetime, repeat_until: date | None
) -> None:
    # The app counts in the days of its device, where it may still be the day before.
    zone = await couple_zone(db, couple_id)
    first = start_at.astimezone(zone).date() - timedelta(days=1)
    if repeat_until and repeat_until < first:
        raise HTTPException(
            status_code=422, detail="An event can't stop repeating before it starts."
        )


@calendar_router.post("", response_model=CalendarEventResponse, status_code=201)
async def create_event(
    body: CreateCalendarEventRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    couple_id = await _get_couple_id(db, user_id)
    repeat_until = body.repeat_until if body.repeat else None
    await _check_repeat_until(db, couple_id, body.start_at, repeat_until)

    row = await db.fetchrow(
        "INSERT INTO calendar_events "
        "(couple_id, created_by, title, start_at, end_at, all_day, location, is_major, "
        "reminder_lead_minutes, repeat, repeat_until) "
        "VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11) "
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
        body.repeat,
        repeat_until,
    )
    event = f"event-{row['id']}"
    background.add_task(
        tell_partner, database.pool, couple_id, user_id, "event",
        f"added an event: {row['title']}", event, once=f"{event}-added",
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
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    couple_id = await _get_couple_id(db, user_id)

    before = await db.fetchrow(
        f"SELECT {EVENT_COLUMNS} FROM calendar_events WHERE id = $1 AND couple_id = $2",
        event_id,
        couple_id,
    )
    if not before:
        raise HTTPException(status_code=404, detail="Event not found")

    nullable_columns = {"end_at", "location", "reminder_lead_minutes", "repeat", "repeat_until"}
    changes = {
        column: value
        for column, value in body.model_dump(exclude_unset=True).items()
        if value is not None or column in nullable_columns
    }
    after = {**before, **changes}
    if after["end_at"] and after["end_at"] < after["start_at"]:
        raise HTTPException(status_code=422, detail="end_at must not be before start_at")
    changes["repeat_until"] = after["repeat_until"] if after["repeat"] else None
    await _check_repeat_until(db, couple_id, after["start_at"], changes["repeat_until"])

    assignments = ", ".join(f"{column} = ${i}" for i, column in enumerate(changes, 3))
    row = await db.fetchrow(
        f"UPDATE calendar_events SET {assignments} WHERE id = $1 AND couple_id = $2 "
        f"RETURNING {EVENT_COLUMNS}",
        event_id,
        couple_id,
        *changes.values(),
    )
    if not row:
        raise HTTPException(status_code=404, detail="Event not found")
    # A reminder is no news.
    if any(row[c] != before[c] for c in changes if c != "reminder_lead_minutes"):
        event = f"event-{event_id}"
        background.add_task(
            tell_partner, database.pool, couple_id, user_id, "event",
            f"changed an event: {row['title']}", event, once=f"{event}-changed",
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
