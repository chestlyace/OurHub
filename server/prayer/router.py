from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query
import asyncpg
import datetime as dt

from auth.security import get_current_user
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
    StreakCalendarDay,
    StreakCalendarPartner,
    StreakCalendarResponse,
    StreakResponse,
)

prayer_router = APIRouter(prefix="/prayer", tags=["prayer"])

# SELECT list needs the `pp.` prefix (LEFT JOIN users); RETURNING lists must not.
PP_SELECT = (
    "pp.id, pp.couple_id, pp.author_id, pp.title, pp.note, "
    "pp.a_done, pp.b_done, pp.done_at, pp.created_at"
)
PP_RETURN = "id, couple_id, author_id, title, note, a_done, b_done, done_at, created_at"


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
    a_id, b_id = await _partner_ids(db, couple_id)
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
    return _row_to_point(row)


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

    a_id, b_id = await _partner_ids(db, couple_id)
    sets, params, idx = [], [], 1
    for col, val in (("title", body.title), ("note", body.note)):
        if val is not None:
            sets.append(f"{col} = ${idx}")
            params.append(val)
            idx += 1
    if body.done is not None:
        col = "a_done" if user_id == a_id else "b_done"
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
            other = "b_done" if user_id == a_id else "a_done"
            await db.execute(
                f"UPDATE prayer_points SET done_at = CASE WHEN {col} AND {other} THEN NOW() ELSE NULL END WHERE id = $1",
                point_id,
            )
            row = await db.fetchrow(
                f"SELECT {PP_SELECT}, cm.name AS author_name FROM prayer_points pp "
                f"LEFT JOIN couple_members cm ON cm.user_id = pp.author_id AND cm.couple_id = pp.couple_id "
                f"WHERE pp.id = $1",
                point_id,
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


@prayer_router.get("/schedules/{schedule_id}/occurrences", response_model=dict)
async def list_occurrences(
    schedule_id: int,
    from_: str | None = Query(None, alias="from"),
    to: str | None = Query(None, alias="to"),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    sched = await db.fetchrow(
        f"SELECT {SCHED_COLUMNS} FROM prayer_schedules s WHERE s.id = $1 AND s.couple_id = $2",
        schedule_id,
        couple_id,
    )
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    from_d = dt.date.fromisoformat(from_) if from_ else dt.date.today()
    to_d = dt.date.fromisoformat(to) if to else from_d
    now = dt.datetime.now(dt.timezone.utc)
    days = _gen_occurrences(sched["weekdays"], from_d, to_d)
    conf_rows = await db.fetch(
        "SELECT * FROM prayer_confirmations WHERE schedule_id = $1 "
        "AND occurrence_date >= $2 AND occurrence_date <= $3",
        schedule_id,
        from_d,
        to_d,
    )
    conf_by_date = {r["occurrence_date"]: r for r in conf_rows}
    a_id, b_id = await _partner_ids(db, couple_id)
    out = []
    for d in days:
        base = dt.datetime.combine(d, sched["time"], tzinfo=dt.timezone.utc)
        due = base + dt.timedelta(minutes=sched["grace_minutes"])
        conf = conf_by_date.get(d)
        a_done = bool(conf["a_done"]) if conf else False
        b_done = bool(conf["b_done"]) if conf else False
        rescheduled = bool(conf["rescheduled"]) if conf else False
        eff_due = conf["rescheduled_due_at"] if (conf and conf["rescheduled_due_at"]) else due
        status = _status(eff_due, a_done, b_done, rescheduled, now)
        out.append(
            PrayerOccurrenceResponse(
                occurrence_date=d.isoformat(),
                due_at=due.isoformat(),
                effective_due_at=eff_due.isoformat(),
                status=status,
                a_done=a_done,
                b_done=b_done,
                rescheduled=rescheduled,
            ).model_dump()
        )
    return {"occurrences": out}


async def _ensure_conf(db, schedule_id, occurrence_date, a_id, b_id):
    existing = await db.fetchrow(
        "SELECT * FROM prayer_confirmations WHERE schedule_id = $1 AND occurrence_date = $2",
        schedule_id,
        occurrence_date,
    )
    if existing:
        return existing
    return await db.fetchrow(
        "INSERT INTO prayer_confirmations (schedule_id, occurrence_date, a_user_id, b_user_id) "
        "VALUES ($1, $2, $3, $4) RETURNING *",
        schedule_id,
        occurrence_date,
        a_id,
        b_id,
    )


@prayer_router.post(
    "/schedules/{schedule_id}/occurrences/{occurrence_date}/confirm",
    response_model=PrayerOccurrenceResponse,
)
async def confirm_occurrence(
    schedule_id: int,
    occurrence_date: str,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    sched = await db.fetchrow(
        "SELECT id, time, grace_minutes FROM prayer_schedules WHERE id = $1 AND couple_id = $2",
        schedule_id,
        couple_id,
    )
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    a_id, b_id = await _partner_ids(db, couple_id)
    if user_id not in (a_id, b_id):
        raise HTTPException(status_code=403, detail="Not a member")
    conf = await _ensure_conf(db, schedule_id, dt.date.fromisoformat(occurrence_date), a_id, b_id)
    col = "a_done" if user_id == a_id else "b_done"
    conf = await db.fetchrow(
        f"UPDATE prayer_confirmations SET {col} = TRUE WHERE id = $1 RETURNING *",
        conf["id"],
    )
    now = dt.datetime.now(dt.timezone.utc)
    return _conf_to_occurrence(conf, sched, now)


@prayer_router.post(
    "/schedules/{schedule_id}/occurrences/{occurrence_date}/reschedule",
    response_model=PrayerOccurrenceResponse,
)
async def reschedule_occurrence(
    schedule_id: int,
    occurrence_date: str,
    body: PrayerRescheduleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    sched = await db.fetchrow(
        "SELECT id, time, grace_minutes FROM prayer_schedules WHERE id = $1 AND couple_id = $2",
        schedule_id,
        couple_id,
    )
    if not sched:
        raise HTTPException(status_code=404, detail="Schedule not found")
    a_id, b_id = await _partner_ids(db, couple_id)
    conf = await _ensure_conf(db, schedule_id, dt.date.fromisoformat(occurrence_date), a_id, b_id)
    conf = await db.fetchrow(
        "UPDATE prayer_confirmations SET rescheduled = TRUE, rescheduled_due_at = $1 "
        "WHERE id = $2 RETURNING *",
        body.to,
        conf["id"],
    )
    now = dt.datetime.now(dt.timezone.utc)
    return _conf_to_occurrence(conf, sched, now)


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


def _conf_to_occurrence(conf, sched, now):
    base = dt.datetime.combine(conf["occurrence_date"], sched["time"], tzinfo=dt.timezone.utc)
    due = base + dt.timedelta(minutes=sched["grace_minutes"])
    eff = conf["rescheduled_due_at"] if conf["rescheduled_due_at"] else due
    status = _status(eff, conf["a_done"], conf["b_done"], conf["rescheduled"], now)
    return PrayerOccurrenceResponse(
        occurrence_date=conf["occurrence_date"].isoformat(),
        due_at=due.isoformat(),
        effective_due_at=eff.isoformat(),
        status=status,
        a_done=bool(conf["a_done"]),
        b_done=bool(conf["b_done"]),
        rescheduled=bool(conf["rescheduled"]),
    )


@prayer_router.get("/streak", response_model=StreakResponse)
async def prayer_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    members = await db.fetch(
        "SELECT user_id FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    if len(members) < 2:
        return StreakResponse(current_streak=0, longest_streak=0)

    partner_ids = [m["user_id"] for m in members]

    rows = await db.fetch(
        "SELECT pc.occurrence_date as day, pc.a_user_id, pc.b_user_id "
        "FROM prayer_confirmations pc "
        "JOIN prayer_schedules ps ON ps.id = pc.schedule_id "
        "WHERE ps.couple_id = $1 AND pc.a_done AND pc.b_done "
        "GROUP BY pc.occurrence_date, pc.a_user_id, pc.b_user_id",
        couple_id,
    )

    day_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in day_authors:
            day_authors[d] = set()
        day_authors[d].add(row["a_user_id"])
        day_authors[d].add(row["b_user_id"])

    complete_days = sorted(
        d for d, authors in day_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    if not complete_days:
        return StreakResponse(current_streak=0, longest_streak=0)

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

    return StreakResponse(
        current_streak=current_streak,
        longest_streak=longest_streak,
    )


@prayer_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def prayer_streak_calendar(
    month: int = Query(None, ge=1, le=12),
    year: int = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    today = date.today()
    m = month or today.month
    y = year or today.year
    first_day = date(y, m, 1)
    if m == 12:
        last_day = date(y + 1, 1, 1) - timedelta(days=1)
    else:
        last_day = date(y, m + 1, 1) - timedelta(days=1)

    members = await db.fetch(
        "SELECT user_id, name, favorite_color FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    partner_ids = [m["user_id"] for m in members]

    month_rows = await db.fetch(
        "SELECT pc.occurrence_date as day, pc.a_user_id, pc.b_user_id "
        "FROM prayer_confirmations pc "
        "JOIN prayer_schedules ps ON ps.id = pc.schedule_id "
        "WHERE ps.couple_id = $1 AND pc.a_done AND pc.b_done "
        "AND pc.occurrence_date >= $2 AND pc.occurrence_date <= $3",
        couple_id, first_day, last_day,
    )

    month_authors: dict[date, set[int]] = {}
    for row in month_rows:
        d = row["day"]
        if d not in month_authors:
            month_authors[d] = set()
        month_authors[d].add(row["a_user_id"])
        month_authors[d].add(row["b_user_id"])

    all_rows = await db.fetch(
        "SELECT pc.occurrence_date as day, pc.a_user_id, pc.b_user_id "
        "FROM prayer_confirmations pc "
        "JOIN prayer_schedules ps ON ps.id = pc.schedule_id "
        "WHERE ps.couple_id = $1 AND pc.a_done AND pc.b_done "
        "GROUP BY pc.occurrence_date, pc.a_user_id, pc.b_user_id",
        couple_id,
    )

    all_authors: dict[date, set[int]] = {}
    for row in all_rows:
        d = row["day"]
        if d not in all_authors:
            all_authors[d] = set()
        all_authors[d].add(row["a_user_id"])
        all_authors[d].add(row["b_user_id"])

    complete_days = sorted(
        d for d, authors in all_authors.items()
        if all(pid in authors for pid in partner_ids)
    )

    current_streak = 0
    if complete_days:
        check_date = today
        while check_date in all_authors and all(
            pid in all_authors[check_date] for pid in partner_ids
        ):
            current_streak += 1
            check_date -= timedelta(days=1)
        if current_streak == 0:
            yesterday = today - timedelta(days=1)
            check_date = yesterday
            while check_date in all_authors and all(
                pid in all_authors[check_date] for pid in partner_ids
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
    longest_streak = max(longest_streak, current_streak) if complete_days else 0

    days = []
    d = first_day
    while d <= last_day:
        authors = list(month_authors.get(d, set()))
        days.append(StreakCalendarDay(
            date=d.isoformat(),
            authors=authors,
            is_complete=all(pid in authors for pid in partner_ids),
        ))
        d += timedelta(days=1)

    partners = [
        StreakCalendarPartner(
            user_id=m["user_id"],
            name=m["name"],
            favorite_color=m.get("favorite_color"),
        )
        for m in members
    ]

    return StreakCalendarResponse(
        days=days,
        current_streak=current_streak,
        longest_streak=longest_streak,
        total_complete_days=len(complete_days),
        partners=partners,
    )
