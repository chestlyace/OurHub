from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query
import asyncpg
import datetime as dt

from auth.security import get_current_user
from database import get_db
from models import (
    ReadingPlanCreate,
    ReadingPlanUpdate,
    ReadingPlanResponse,
    ReadingChapterResponse,
    ReadingRescheduleRequest,
    ReadingNoteUpdate,
    ReminderToggleRequest,
    StreakCalendarDay,
    StreakCalendarPartner,
    StreakCalendarResponse,
    StreakResponse,
)

reading_router = APIRouter(prefix="/reading", tags=["reading"])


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


def _spread_due(start_date, end_date, total):
    days = (end_date - start_date).days
    step = days / max(1, total - 1) if total > 1 else 0
    out = []
    for i in range(total):
        d = start_date + dt.timedelta(days=round(step * i))
        if d > end_date:  # clamp to end on shorter months
            d = end_date
        out.append(d)
    return out


def _chapter_status(effective_due, a_done, b_done, rescheduled, now):
    if a_done and b_done:
        return "done"
    if rescheduled:
        return "rescheduled"
    if effective_due < now.date():
        return "missed"
    return "pending"


PLAN_COLUMNS = (
    "id, couple_id, created_by, title, source_type, total_chapters, "
    "start_date, end_date, reminder_enabled"
)


def _row_to_plan(row, done_chapters: int = 0) -> ReadingPlanResponse:
    total = row["total_chapters"]
    return ReadingPlanResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        created_by=row["created_by"],
        title=row["title"],
        source_type=row["source_type"],
        total_chapters=total,
        start_date=row["start_date"],
        end_date=row["end_date"],
        reminder_enabled=row["reminder_enabled"],
        done_chapters=done_chapters,
        progress_pct=round(100 * done_chapters / total) if total else 0,
    )


@reading_router.post("/plans", response_model=ReadingPlanResponse, status_code=201)
async def create_plan(
    body: ReadingPlanCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    async with db.transaction():
        plan = await db.fetchrow(
            f"INSERT INTO reading_plans (couple_id, created_by, title, source_type, total_chapters, start_date, end_date) "
            f"VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING {PLAN_COLUMNS}",
            couple_id,
            user_id,
            body.title,
            body.source_type,
            body.total_chapters,
            body.start_date,
            body.end_date,
        )
        a_id, b_id = await _partner_ids(db, couple_id)
        due_dates = _spread_due(body.start_date, body.end_date, body.total_chapters)
        for i, d in enumerate(due_dates, start=1):
            await db.execute(
                "INSERT INTO reading_chapters (plan_id, chapter_number, due_date, a_user_id, b_user_id) "
                "VALUES ($1,$2,$3,$4,$5)",
                plan["id"],
                i,
                d,
                a_id,
                b_id,
            )
    return _row_to_plan(plan, done_chapters=0)


@reading_router.get("/plans", response_model=dict)
async def list_plans(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    rows = await db.fetch(
        "SELECT p.id, p.couple_id, p.created_by, p.title, p.source_type, p.total_chapters, "
        "p.start_date, p.end_date, p.reminder_enabled, "
        "COUNT(rc.id) FILTER (WHERE rc.a_done AND rc.b_done) AS done_chapters "
        "FROM reading_plans p LEFT JOIN reading_chapters rc ON rc.plan_id = p.id "
        "WHERE p.couple_id = $1 GROUP BY p.id ORDER BY p.created_at DESC",
        couple_id,
    )
    return {"plans": [_row_to_plan(r) for r in rows]}


@reading_router.get("/plans/{plan_id}", response_model=dict)
async def get_plan(
    plan_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        f"SELECT {PLAN_COLUMNS} FROM reading_plans WHERE id = $1 AND couple_id = $2",
        plan_id,
        couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    now = dt.datetime.now(dt.timezone.utc)
    ch_rows = await db.fetch(
        "SELECT * FROM reading_chapters WHERE plan_id = $1 ORDER BY chapter_number",
        plan_id,
    )
    chapters = []
    done = 0
    for c in ch_rows:
        eff = c["rescheduled_due_date"] or c["due_date"]
        st = _chapter_status(eff, c["a_done"], c["b_done"], bool(c["rescheduled_due_date"]), now)
        if st == "done":
            done += 1
        chapters.append(
            ReadingChapterResponse(
                chapter_number=c["chapter_number"],
                due_date=c["due_date"],
                effective_due_date=eff,
                status=st,
                a_done=bool(c["a_done"]),
                b_done=bool(c["b_done"]),
                rescheduled=bool(c["rescheduled_due_date"]),
                notes=c["notes"] if c["notes"] else None,
            ).model_dump()
        )
    resp = _row_to_plan(plan, done_chapters=done)
    return {**resp.model_dump(), "chapters": chapters}


@reading_router.patch("/plans/{plan_id}", response_model=ReadingPlanResponse)
async def update_plan(
    plan_id: int,
    body: ReadingPlanUpdate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        f"SELECT {PLAN_COLUMNS} FROM reading_plans WHERE id = $1 AND couple_id = $2",
        plan_id,
        couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")

    new_title = body.title if body.title is not None else plan["title"]
    new_source = body.source_type if body.source_type is not None else plan["source_type"]
    new_total = body.total_chapters if body.total_chapters is not None else plan["total_chapters"]
    new_start = body.start_date if body.start_date is not None else plan["start_date"]
    new_end = body.end_date if body.end_date is not None else plan["end_date"]
    if new_end < new_start:
        raise HTTPException(status_code=400, detail="end_date must be on or after start_date")

    a_id, b_id = await _partner_ids(db, couple_id)
    async with db.transaction():
        updated = await db.fetchrow(
            f"UPDATE reading_plans SET title=$1, source_type=$2, total_chapters=$3, "
            f"start_date=$4, end_date=$5 WHERE id=$6 AND couple_id=$7 RETURNING {PLAN_COLUMNS}",
            new_title,
            new_source,
            new_total,
            new_start,
            new_end,
            plan_id,
            couple_id,
        )
        old_chapters = {
            c["chapter_number"]: c
            for c in await db.fetch(
                "SELECT chapter_number, a_done, b_done, confirmed_at, rescheduled_due_date "
                "FROM reading_chapters WHERE plan_id = $1",
                plan_id,
            )
        }
        await db.execute("DELETE FROM reading_chapters WHERE plan_id = $1", plan_id)
        for i, d in enumerate(_spread_due(new_start, new_end, new_total), start=1):
            prev = old_chapters.get(i)
            await db.execute(
                "INSERT INTO reading_chapters (plan_id, chapter_number, due_date, a_user_id, b_user_id, "
                "a_done, b_done, confirmed_at, rescheduled_due_date) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)",
                plan_id,
                i,
                d,
                a_id,
                b_id,
                bool(prev["a_done"]) if prev else False,
                bool(prev["b_done"]) if prev else False,
                prev["confirmed_at"] if prev else None,
                prev["rescheduled_due_date"] if prev else None,
            )
    done = await db.fetchval(
        "SELECT COUNT(*) FROM reading_chapters WHERE plan_id = $1 AND a_done AND b_done",
        plan_id,
    )
    return _row_to_plan(updated, done_chapters=done)


@reading_router.delete("/plans/{plan_id}", status_code=204)
async def delete_plan(
    plan_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    result = await db.execute(
        "DELETE FROM reading_plans WHERE id = $1 AND couple_id = $2",
        plan_id,
        couple_id,
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Plan not found")


async def _chapter_op(db, plan_id, chapter_number, user_id, done_flag=None, reschedule_to=None):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        "SELECT id FROM reading_plans WHERE id = $1 AND couple_id = $2",
        plan_id,
        couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    ch = await db.fetchrow(
        "SELECT rc.* FROM reading_chapters rc JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE rc.plan_id = $1 AND rc.chapter_number = $2",
        plan_id,
        chapter_number,
    )
    if not ch:
        raise HTTPException(status_code=404, detail="Chapter not found")
    a_id, b_id = await _partner_ids(db, couple_id)
    if done_flag is not None:
        col = "a_done" if user_id == a_id else "b_done"
        if done_flag:
            ch = await db.fetchrow(
                f"UPDATE reading_chapters SET {col} = $1, confirmed_at = COALESCE(confirmed_at, NOW()) WHERE id = $2 RETURNING *",
                done_flag,
                ch["id"],
            )
        else:
            ch = await db.fetchrow(
                f"UPDATE reading_chapters SET {col} = $1 WHERE id = $2 RETURNING *",
                done_flag,
                ch["id"],
            )
    if reschedule_to is not None:
        ch = await db.fetchrow(
            "UPDATE reading_chapters SET rescheduled_due_date = $1 WHERE id = $2 RETURNING *",
            reschedule_to,
            ch["id"],
        )
    return ch


@reading_router.post(
    "/plans/{plan_id}/chapters/{chapter_number}/confirm",
    response_model=ReadingChapterResponse,
)
async def confirm_chapter(
    plan_id: int,
    chapter_number: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    ch = await _chapter_op(db, plan_id, chapter_number, user_id, done_flag=True)
    now = dt.datetime.now(dt.timezone.utc)
    eff = ch["rescheduled_due_date"] or ch["due_date"]
    st = _chapter_status(eff, ch["a_done"], ch["b_done"], bool(ch["rescheduled_due_date"]), now)
    return ReadingChapterResponse(
        chapter_number=ch["chapter_number"],
        due_date=ch["due_date"],
        effective_due_date=eff,
        status=st,
        a_done=bool(ch["a_done"]),
        b_done=bool(ch["b_done"]),
        rescheduled=bool(ch["rescheduled_due_date"]),
    )


@reading_router.post(
    "/plans/{plan_id}/chapters/{chapter_number}/reschedule",
    response_model=ReadingChapterResponse,
)
async def reschedule_chapter(
    plan_id: int,
    chapter_number: int,
    body: ReadingRescheduleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    ch = await _chapter_op(db, plan_id, chapter_number, user_id, reschedule_to=body.to)
    now = dt.datetime.now(dt.timezone.utc)
    eff = ch["rescheduled_due_date"] or ch["due_date"]
    st = _chapter_status(eff, ch["a_done"], ch["b_done"], True, now)
    return ReadingChapterResponse(
        chapter_number=ch["chapter_number"],
        due_date=ch["due_date"],
        effective_due_date=eff,
        status=st,
        a_done=bool(ch["a_done"]),
        b_done=bool(ch["b_done"]),
        rescheduled=bool(ch["rescheduled_due_date"]),
    )


@reading_router.put(
    "/plans/{plan_id}/chapters/{chapter_number}/notes",
    response_model=ReadingChapterResponse,
)
async def update_chapter_notes(
    plan_id: int,
    chapter_number: int,
    body: ReadingNoteUpdate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        "SELECT id FROM reading_plans WHERE id = $1 AND couple_id = $2",
        plan_id,
        couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    ch = await db.fetchrow(
        "SELECT rc.* FROM reading_chapters rc JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE rc.plan_id = $1 AND rc.chapter_number = $2",
        plan_id,
        chapter_number,
    )
    if not ch:
        raise HTTPException(status_code=404, detail="Chapter not found")
    notes = body.notes.strip() or None if body.notes else None
    ch = await db.fetchrow(
        "UPDATE reading_chapters SET notes = $1 WHERE id = $2 RETURNING *",
        notes,
        ch["id"],
    )
    now = dt.datetime.now(dt.timezone.utc)
    eff = ch["rescheduled_due_date"] or ch["due_date"]
    st = _chapter_status(eff, ch["a_done"], ch["b_done"], bool(ch["rescheduled_due_date"]), now)
    return ReadingChapterResponse(
        chapter_number=ch["chapter_number"],
        due_date=ch["due_date"],
        effective_due_date=eff,
        status=st,
        a_done=bool(ch["a_done"]),
        b_done=bool(ch["b_done"]),
        rescheduled=bool(ch["rescheduled_due_date"]),
        notes=ch["notes"] if ch["notes"] else None,
    )


@reading_router.get("/streak", response_model=StreakResponse)
async def reading_streak(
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
        "SELECT DATE(rc.confirmed_at) as day, rc.a_user_id, rc.b_user_id "
        "FROM reading_chapters rc "
        "JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE p.couple_id = $1 AND rc.a_done AND rc.b_done AND rc.confirmed_at IS NOT NULL "
        "GROUP BY DATE(rc.confirmed_at), rc.a_user_id, rc.b_user_id",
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


@reading_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def reading_streak_calendar(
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

    # Fetch all confirmed chapters for this month
    rows = await db.fetch(
        "SELECT DATE(rc.confirmed_at) as day, rc.a_user_id, rc.b_user_id "
        "FROM reading_chapters rc "
        "JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE p.couple_id = $1 AND rc.a_done AND rc.b_done AND rc.confirmed_at IS NOT NULL "
        "AND DATE(rc.confirmed_at) >= $2 AND DATE(rc.confirmed_at) <= $3",
        couple_id, first_day, last_day,
    )

    # Build day→authors map for this month
    month_authors: dict[date, set[int]] = {}
    for row in rows:
        d = row["day"]
        if d not in month_authors:
            month_authors[d] = set()
        month_authors[d].add(row["a_user_id"])
        month_authors[d].add(row["b_user_id"])

    # Also need full history for streak computation
    all_rows = await db.fetch(
        "SELECT DATE(rc.confirmed_at) as day, rc.a_user_id, rc.b_user_id "
        "FROM reading_chapters rc "
        "JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE p.couple_id = $1 AND rc.a_done AND rc.b_done AND rc.confirmed_at IS NOT NULL "
        "GROUP BY DATE(rc.confirmed_at), rc.a_user_id, rc.b_user_id",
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

    # Compute streaks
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

    # Build days array for the month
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
            favorite_color=m["favorite_color"],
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


@reading_router.post("/plans/{plan_id}/reminder", response_model=ReadingPlanResponse)
async def toggle_reminder(
    plan_id: int,
    body: ReminderToggleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    plan = await db.fetchrow(
        f"UPDATE reading_plans SET reminder_enabled = $1 WHERE id = $2 AND couple_id = $3 "
        f"RETURNING {PLAN_COLUMNS}",
        body.enabled,
        plan_id,
        couple_id,
    )
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    return _row_to_plan(plan, done_chapters=0)
