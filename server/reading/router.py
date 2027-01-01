import datetime as dt

from fastapi import APIRouter, Depends, HTTPException, Query
import asyncpg

import streaks
from auth.security import get_current_user
from couples.members import couple_zone, partner_ids, slot_of
from database import get_db
from models import (
    ReadingPlanCreate,
    ReadingPlanUpdate,
    ReadingPlanResponse,
    ReadingChapterResponse,
    ReadingRescheduleRequest,
    ReadingNoteUpdate,
    ReminderToggleRequest,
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


def _chapter_status(effective_due, a_done, b_done, rescheduled, today):
    if a_done and b_done:
        return "done"
    if rescheduled:
        return "rescheduled"
    if effective_due < today:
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


async def _save_chapters(db: asyncpg.Connection, plan_id: int, due_dates, a_id: int, b_id: int):
    """Adds missing chapters; existing ones only get their new due date."""
    await db.executemany(
        "INSERT INTO reading_chapters (plan_id, chapter_number, due_date, a_user_id, b_user_id) "
        "VALUES ($1, $2, $3, $4, $5) "
        "ON CONFLICT (plan_id, chapter_number) DO UPDATE SET due_date = EXCLUDED.due_date",
        [(plan_id, i, d, a_id, b_id) for i, d in enumerate(due_dates, start=1)],
    )


async def _count_done(db: asyncpg.Connection, plan_id: int) -> int:
    return await db.fetchval(
        "SELECT COUNT(*) FROM reading_chapters WHERE plan_id = $1 AND a_done AND b_done", plan_id
    )


def _row_to_chapter(ch, today: dt.date, user_id: int, a_id: int) -> ReadingChapterResponse:
    rescheduled = ch["rescheduled_due_date"] is not None
    effective = ch["rescheduled_due_date"] or ch["due_date"]
    return ReadingChapterResponse(
        chapter_number=ch["chapter_number"],
        due_date=ch["due_date"],
        effective_due_date=effective,
        status=_chapter_status(effective, ch["a_done"], ch["b_done"], rescheduled, today),
        a_done=ch["a_done"],
        b_done=ch["b_done"],
        my_slot=slot_of(ch, user_id, a_id),
        rescheduled=rescheduled,
        notes=ch["notes"] or None,
    )


async def _today(db: asyncpg.Connection, couple_id: int) -> dt.date:
    return dt.datetime.now(await couple_zone(db, couple_id)).date()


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
        a_id, b_id = await partner_ids(db, couple_id)
        due_dates = _spread_due(body.start_date, body.end_date, body.total_chapters)
        await _save_chapters(db, plan["id"], due_dates, a_id, b_id)
    return _row_to_plan(plan)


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
    return {"plans": [_row_to_plan(r, r["done_chapters"]) for r in rows]}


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
    ch_rows = await db.fetch(
        "SELECT * FROM reading_chapters WHERE plan_id = $1 ORDER BY chapter_number",
        plan_id,
    )
    today = await _today(db, couple_id)
    a_id, _ = await partner_ids(db, couple_id)
    chapters = [_row_to_chapter(c, today, user_id, a_id) for c in ch_rows]
    done = sum(c.status == "done" for c in chapters)
    return {**_row_to_plan(plan, done_chapters=done).model_dump(), "chapters": chapters}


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

    a_id, b_id = await partner_ids(db, couple_id)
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
        if (new_total, new_start, new_end) != (
            plan["total_chapters"], plan["start_date"], plan["end_date"]
        ):
            await db.execute(
                "DELETE FROM reading_chapters WHERE plan_id = $1 AND chapter_number > $2",
                plan_id,
                new_total,
            )
            await _save_chapters(
                db, plan_id, _spread_due(new_start, new_end, new_total), a_id, b_id
            )
    return _row_to_plan(updated, done_chapters=await _count_done(db, plan_id))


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


async def _update_chapter(db, plan_id, chapter_number, user_id, change) -> ReadingChapterResponse:
    """Applies change(slot) -> (SQL assignments, values) to a chapter of the user's couple."""
    couple_id = await _get_couple_id(db, user_id)
    a_id, _ = await partner_ids(db, couple_id)
    ch = await db.fetchrow(
        "SELECT rc.id, rc.a_user_id, rc.b_user_id FROM reading_chapters rc "
        "JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE rc.plan_id = $1 AND rc.chapter_number = $2 AND p.couple_id = $3",
        plan_id,
        chapter_number,
        couple_id,
    )
    if not ch:
        raise HTTPException(status_code=404, detail="Chapter not found")
    assignments, values = change(slot_of(ch, user_id, a_id))
    ch = await db.fetchrow(
        f"UPDATE reading_chapters SET {assignments} WHERE id = $1 RETURNING *", ch["id"], *values
    )
    return _row_to_chapter(ch, await _today(db, couple_id), user_id, a_id)


def _tick(slot: str):
    # confirmed_at is when the second partner finished. The right-hand sides see the old values.
    other = "b" if slot == "a" else "a"
    return (
        f"{slot}_done = TRUE, confirmed_at = CASE WHEN NOT {other}_done THEN NULL "
        f"WHEN {slot}_done THEN confirmed_at ELSE NOW() END",
        (),
    )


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
    return await _update_chapter(db, plan_id, chapter_number, user_id, _tick)


@reading_router.delete(
    "/plans/{plan_id}/chapters/{chapter_number}/confirm",
    response_model=ReadingChapterResponse,
)
async def unconfirm_chapter(
    plan_id: int,
    chapter_number: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _update_chapter(
        db,
        plan_id,
        chapter_number,
        user_id,
        lambda slot: (f"{slot}_done = FALSE, confirmed_at = NULL", ()),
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
    return await _update_chapter(
        db, plan_id, chapter_number, user_id, lambda _: ("rescheduled_due_date = $2", (body.to,))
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
    notes = body.notes.strip() or None if body.notes else None
    return await _update_chapter(
        db, plan_id, chapter_number, user_id, lambda _: ("notes = $2", (notes,))
    )


async def _activity(db: asyncpg.Connection, couple_id: int, zone):
    return await db.fetch(
        "SELECT DISTINCT (rc.confirmed_at AT TIME ZONE $2)::date AS day, "
        "UNNEST(ARRAY[rc.a_user_id, rc.b_user_id]) AS user_id "
        "FROM reading_chapters rc JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE p.couple_id = $1 AND rc.a_done AND rc.b_done AND rc.confirmed_at IS NOT NULL",
        couple_id,
        str(zone),
    )


@reading_router.get("/streak", response_model=StreakResponse)
async def reading_streak(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await streaks.streak(db, await _get_couple_id(db, user_id), _activity)


@reading_router.get("/streak/calendar", response_model=StreakCalendarResponse)
async def reading_streak_calendar(
    month: int | None = Query(None, ge=1, le=12),
    year: int | None = Query(None, ge=2020, le=2100),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await streaks.streak_calendar(
        db, await _get_couple_id(db, user_id), _activity, month, year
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
    return _row_to_plan(plan, done_chapters=await _count_done(db, plan_id))
