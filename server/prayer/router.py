import datetime as dt
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from pydantic import Field
import asyncpg

import streaks
from auth.security import get_current_user
from couples.members import couple_zone, partner_ids, slot_of
from database import get_db
from models import (
    PrayerPointCreate,
    PrayerPointUpdate,
    PrayerPointResponse,
    PrayerScheduleCreate,
    PrayerScheduleResponse,
    PrayerOccurrenceResponse,
    PrayerRescheduleRequest,
    ReminderToggleRequest,
    StreakCalendarResponse,
    StreakResponse,
)

prayer_router = APIRouter(prefix="/prayer", tags=["prayer"])

# Bounded so that adding a time and zone can't run off the calendar.
OccurrenceDate = Annotated[dt.date, Field(ge=dt.date(2000, 1, 1), le=dt.date(2100, 1, 1))]
MAX_RANGE = dt.timedelta(days=366)

# SELECT list needs the `pp.` prefix (LEFT JOIN users); RETURNING lists must not.
PP_SELECT = (
    "pp.id, pp.couple_id, pp.author_id, pp.title, pp.note, "
    "pp.a_user_id, pp.b_user_id, pp.a_done, pp.b_done, pp.done_at, pp.created_at"
)
PP_RETURN = PP_SELECT.replace("pp.", "")


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


def _row_to_point(row, user_id: int, a_id: int) -> PrayerPointResponse:
    a_done = bool(row["a_done"])
    b_done = bool(row["b_done"])
    return PrayerPointResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        author_id=row["author_id"],
        author_name=row.get("author_name"),
        title=row["title"],
        note=row["note"],
        done=a_done and b_done,
        a_done=a_done,
        b_done=b_done,
        my_slot=slot_of(row, user_id, a_id),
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
    a_id, b_id = await partner_ids(db, couple_id)
    row = await db.fetchrow(
        f"INSERT INTO prayer_points (couple_id, author_id, title, note, a_user_id, b_user_id) "
        f"VALUES ($1, $2, $3, $4, $5, $6) RETURNING {PP_RETURN}",
        couple_id,
        user_id,
        body.title,
        body.note,
        a_id,
        b_id,
    )
    return _row_to_point(row, user_id, a_id)


@prayer_router.get("/points", response_model=dict)
async def list_prayer_points(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        f"SELECT {PP_SELECT}, cm.name AS author_name FROM prayer_points pp "
        f"LEFT JOIN couple_members cm ON cm.user_id = pp.author_id AND cm.couple_id = pp.couple_id "
        f"WHERE pp.couple_id = $1 ORDER BY pp.created_at DESC",
        couple_id,
    )
    a_id, _ = await partner_ids(db, couple_id)
    return {"points": [_row_to_point(r, user_id, a_id) for r in rows]}


@prayer_router.patch("/points/{point_id}", response_model=PrayerPointResponse)
async def update_prayer_point(
    point_id: int,
    body: PrayerPointUpdate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    existing = await db.fetchrow(
        "SELECT a_user_id, b_user_id FROM prayer_points WHERE id = $1 AND couple_id = $2",
        point_id,
        couple_id,
    )
    if not existing:
        raise HTTPException(status_code=404, detail="Prayer point not found")

    a_id, _ = await partner_ids(db, couple_id)
    sets, params, idx = [], [], 1
    for col, val in (("title", body.title), ("note", body.note)):
        if val is not None:
            sets.append(f"{col} = ${idx}")
            params.append(val)
            idx += 1
    if body.done is not None:
        col = f"{slot_of(existing, user_id, a_id)}_done"
        sets.append(f"{col} = ${idx}")
        params.append(body.done)
        idx += 1
    if not sets:
        raise HTTPException(status_code=400, detail="No fields to update")
    params.append(point_id)
    async with db.transaction():
        row = await db.fetchrow(
            f"UPDATE prayer_points SET {', '.join(sets)} WHERE id = ${idx} RETURNING {PP_RETURN}",
            *params,
        )
        if body.done is not None:
            await db.execute(
                "UPDATE prayer_points SET done_at = CASE WHEN a_done AND b_done THEN NOW() ELSE NULL END WHERE id = $1",
                point_id,
            )
            row = await db.fetchrow(
                f"SELECT {PP_SELECT}, cm.name AS author_name FROM prayer_points pp "
                f"LEFT JOIN couple_members cm ON cm.user_id = pp.author_id AND cm.couple_id = pp.couple_id "
                f"WHERE pp.id = $1",
                point_id,
            )
    return _row_to_point(row, user_id, a_id)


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


SCHED_COLUMNS = (
    "s.id, s.couple_id, s.created_by, s.title, s.weekdays, s.time, "
    "s.grace_minutes, s.reminder_enabled"
)

# INSERT ... RETURNING has no FROM clause, so the s. alias is invalid there
SCHED_RETURN_COLUMNS = (
    "id, couple_id, created_by, title, weekdays, time, "
    "grace_minutes, reminder_enabled"
)


# python weekday() Mon=0 .. Sun=6 matches our stored 0..6
def _gen_occurrences(weekdays, from_d, to_d):
    out = []
    d = from_d
    while d <= to_d:
        if d.weekday() in weekdays:
            out.append(d)
        d += dt.timedelta(days=1)
    return out


def _status(effective_due, a_done, b_done, rescheduled, now):
    if a_done and b_done:
        return "done"
    if rescheduled:
        return "rescheduled"
    if effective_due < now:
        return "missed"
    return "pending"


@prayer_router.post("/schedules", response_model=PrayerScheduleResponse, status_code=201)
async def create_schedule(
    body: PrayerScheduleCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    row = await db.fetchrow(
        f"INSERT INTO prayer_schedules (couple_id, created_by, title, weekdays, time, grace_minutes) "
        f"VALUES ($1, $2, $3, $4, $5, $6) RETURNING {SCHED_RETURN_COLUMNS}",
        couple_id,
        user_id,
        body.title,
        body.weekdays,
        body.time,
        body.grace_minutes,
    )
    return _row_to_sched(row)


@prayer_router.get("/schedules", response_model=dict)
async def list_schedules(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        f"SELECT {SCHED_COLUMNS} FROM prayer_schedules s WHERE s.couple_id = $1 ORDER BY s.created_at DESC",
        couple_id,
    )
    return {"schedules": [_row_to_sched(r) for r in rows]}


@prayer_router.delete("/schedules/{schedule_id}", status_code=204, response_class=Response)
async def delete_schedule(
    schedule_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    result = await db.execute(
        "DELETE FROM prayer_schedules WHERE id = $1 AND couple_id = $2",
        schedule_id,
        couple_id,
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Schedule not found")


async def _get_schedule(db: asyncpg.Connection, schedule_id: int, couple_id: int):
    sched = await db.fetchrow(
        f"SELECT {SCHED_COLUMNS} FROM prayer_schedules s WHERE s.id = $1 AND s.couple_id = $2",
        schedule_id,
        couple_id,
    )
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    return sched


@prayer_router.get("/schedules/{schedule_id}/occurrences", response_model=dict)
async def list_occurrences(
    schedule_id: int,
    from_: OccurrenceDate | None = Query(None, alias="from"),
    to: OccurrenceDate | None = Query(None),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    sched = await _get_schedule(db, schedule_id, couple_id)
    zone = await couple_zone(db, couple_id)
    from_d = from_ or dt.datetime.now(zone).date()
    to_d = to or from_d
    if to_d - from_d > MAX_RANGE:
        raise HTTPException(status_code=422, detail="The range can't be longer than a year")
    conf_rows = await db.fetch(
        "SELECT * FROM prayer_confirmations WHERE schedule_id = $1 "
        "AND occurrence_date >= $2 AND occurrence_date <= $3",
        schedule_id,
        from_d,
        to_d,
    )
    conf_by_date = {r["occurrence_date"]: r for r in conf_rows}
    a_id, _ = await partner_ids(db, couple_id)
    return {
        "occurrences": [
            _to_occurrence(d, conf_by_date.get(d), sched, zone, user_id, a_id)
            for d in _gen_occurrences(sched["weekdays"], from_d, to_d)
        ]
    }


async def _update_occurrence(db, schedule_id, day, user_id, change):
    """Applies change(slot) -> (SQL assignments, values) to the day's row, creating it if needed."""
    couple_id = await _get_couple_id(db, user_id)
    sched = await _get_schedule(db, schedule_id, couple_id)
    a_id, b_id = await partner_ids(db, couple_id)
    async with db.transaction():
        # The no-op update returns, and locks, the row when it already exists.
        conf = await db.fetchrow(
            "INSERT INTO prayer_confirmations (schedule_id, occurrence_date, a_user_id, b_user_id) "
            "VALUES ($1, $2, $3, $4) ON CONFLICT (schedule_id, occurrence_date) "
            "DO UPDATE SET schedule_id = EXCLUDED.schedule_id RETURNING *",
            schedule_id,
            day,
            a_id,
            b_id,
        )
        assignments, values = change(slot_of(conf, user_id, a_id))
        conf = await db.fetchrow(
            f"UPDATE prayer_confirmations SET {assignments} WHERE id = $1 RETURNING *",
            conf["id"],
            *values,
        )
    zone = await couple_zone(db, couple_id)
    return _to_occurrence(day, conf, sched, zone, user_id, a_id)


@prayer_router.post(
    "/schedules/{schedule_id}/occurrences/{occurrence_date}/confirm",
    response_model=PrayerOccurrenceResponse,
)
async def confirm_occurrence(
    schedule_id: int,
    occurrence_date: OccurrenceDate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _update_occurrence(
        db, schedule_id, occurrence_date, user_id, lambda slot: (f"{slot}_done = TRUE", ())
    )


@prayer_router.delete(
    "/schedules/{schedule_id}/occurrences/{occurrence_date}/confirm",
    response_model=PrayerOccurrenceResponse,
)
async def unconfirm_occurrence(
    schedule_id: int,
    occurrence_date: OccurrenceDate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _update_occurrence(
        db, schedule_id, occurrence_date, user_id, lambda slot: (f"{slot}_done = FALSE", ())
    )


@prayer_router.post(
    "/schedules/{schedule_id}/occurrences/{occurrence_date}/reschedule",
    response_model=PrayerOccurrenceResponse,
)
async def reschedule_occurrence(
    schedule_id: int,
    occurrence_date: OccurrenceDate,
    body: PrayerRescheduleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _update_occurrence(
        db,
        schedule_id,
        occurrence_date,
        user_id,
        lambda _: ("rescheduled = TRUE, rescheduled_due_at = $2", (body.to,)),
    )


@prayer_router.post("/schedules/{schedule_id}/reminder", response_model=PrayerScheduleResponse)
async def toggle_reminder(
    schedule_id: int,
    body: ReminderToggleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    row = await db.fetchrow(
        f"UPDATE prayer_schedules SET reminder_enabled = $1 WHERE id = $2 AND couple_id = $3 "
        f"RETURNING {SCHED_RETURN_COLUMNS}",
        body.enabled,
        schedule_id,
        couple_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Schedule not found")
    return _row_to_sched(row)


def _row_to_sched(row) -> PrayerScheduleResponse:
    return PrayerScheduleResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        created_by=row["created_by"],
        title=row["title"],
        weekdays=row["weekdays"],
        time=row["time"].strftime("%H:%M"),
        grace_minutes=row["grace_minutes"],
        reminder_enabled=row["reminder_enabled"],
    )


def _to_occurrence(day, conf, sched, zone, user_id, a_id) -> PrayerOccurrenceResponse:
    start = dt.datetime.combine(day, sched["time"], tzinfo=zone).astimezone(dt.timezone.utc)
    due = start + dt.timedelta(minutes=sched["grace_minutes"])
    a_done = bool(conf and conf["a_done"])
    b_done = bool(conf and conf["b_done"])
    rescheduled = bool(conf and conf["rescheduled"])
    effective = (conf and conf["rescheduled_due_at"]) or due
    now = dt.datetime.now(dt.timezone.utc)
    return PrayerOccurrenceResponse(
        occurrence_date=day.isoformat(),
        due_at=due.isoformat(),
        effective_due_at=effective.isoformat(),
        status=_status(effective, a_done, b_done, rescheduled, now),
        a_done=a_done,
        b_done=b_done,
        my_slot=slot_of(conf, user_id, a_id),
        rescheduled=rescheduled,
    )


async def _activity(db: asyncpg.Connection, couple_id: int, _zone):
    return await db.fetch(
        "SELECT DISTINCT pc.occurrence_date AS day, "
        "UNNEST(ARRAY[pc.a_user_id, pc.b_user_id]) AS user_id "
        "FROM prayer_confirmations pc JOIN prayer_schedules ps ON ps.id = pc.schedule_id "
        "WHERE ps.couple_id = $1 AND pc.a_done AND pc.b_done",
        couple_id,
    )


@prayer_router.get("/streak", response_model=StreakResponse)
async def prayer_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await streaks.streak(db, await _get_couple_id(db, user_id), _activity)


@prayer_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def prayer_streak_calendar(
    month: int | None = Query(None, ge=1, le=12),
    year: int | None = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await streaks.streak_calendar(
        db, await _get_couple_id(db, user_id), _activity, month, year
    )
