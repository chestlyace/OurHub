import datetime as dt
from collections import defaultdict

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
import asyncpg

import database
import streaks
from auth.security import get_current_user
from couples.members import couple_today, partner_ids, slot_of
from database import get_db
from models import (
    BIBLE_CHAPTERS,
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
from news.tell import tell_partner
from reading.bible import reference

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
    "start_date, end_date, first_chapter"
)


def _first_chapter(plan) -> int | None:
    """Where the plan starts in the whole Bible, if that is known."""
    if plan["source_type"] != "bible":
        return None
    return 1 if plan["total_chapters"] == BIBLE_CHAPTERS else plan["first_chapter"]


def _check_first_chapter(first: int | None, total: int) -> None:
    if first and first + total - 1 > BIBLE_CHAPTERS:
        raise HTTPException(status_code=422, detail="That goes past the end of the Bible.")


async def fetch_plans(
    db: asyncpg.Connection, couple_id: int, user_id: int, plan_id: int | None = None
) -> list[ReadingPlanResponse]:
    today = await couple_today(db, couple_id)
    a_id, _ = await partner_ids(db, couple_id)
    chosen = "p.couple_id = $1 AND ($2::bigint IS NULL OR p.id = $2)"
    plans = await db.fetch(
        "SELECT p.*, COUNT(rc.id) FILTER (WHERE rc.a_done AND rc.b_done) AS done_chapters, "
        "COUNT(rc.id) FILTER (WHERE COALESCE(rc.rescheduled_due_date, rc.due_date) < $3 "
        # Without a slot, they were finished with an earlier partner.
        "AND NOT CASE $4::bigint WHEN rc.a_user_id THEN rc.a_done WHEN rc.b_user_id THEN rc.b_done "
        "ELSE rc.a_done AND rc.b_done END) AS behind "
        "FROM reading_plans p LEFT JOIN reading_chapters rc ON rc.plan_id = p.id "
        f"WHERE {chosen} GROUP BY p.id ORDER BY p.created_at DESC",
        couple_id, plan_id, today, user_id,
    )
    due_today = defaultdict(list)
    for chapter in await db.fetch(
        "SELECT rc.* FROM reading_chapters rc JOIN reading_plans p ON p.id = rc.plan_id "
        f"WHERE {chosen} AND COALESCE(rc.rescheduled_due_date, rc.due_date) = $3 "
        "ORDER BY rc.chapter_number",
        couple_id, plan_id, today,
    ):
        due_today[chapter["plan_id"]].append(_row_to_chapter(chapter, today, user_id, a_id))
    return [
        ReadingPlanResponse(**{
            **plan,
            "progress_pct": round(100 * plan["done_chapters"] / plan["total_chapters"]),
            "first_chapter": _first_chapter(plan),
            "today": due_today[plan["id"]],
        })
        for plan in plans
    ]


async def _fetch_plan(
    db: asyncpg.Connection, couple_id: int, user_id: int, plan_id: int
) -> ReadingPlanResponse:
    found = await fetch_plans(db, couple_id, user_id, plan_id)
    if not found:
        raise HTTPException(status_code=404, detail="Plan not found")
    return found[0]


async def _save_chapters(db: asyncpg.Connection, plan_id: int, due_dates, a_id: int, b_id: int):
    """Adds missing chapters; existing ones only get their new due date."""
    await db.executemany(
        "INSERT INTO reading_chapters (plan_id, chapter_number, due_date, a_user_id, b_user_id) "
        "VALUES ($1, $2, $3, $4, $5) "
        "ON CONFLICT (plan_id, chapter_number) DO UPDATE SET due_date = EXCLUDED.due_date",
        [(plan_id, i, d, a_id, b_id) for i, d in enumerate(due_dates, start=1)],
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


@reading_router.post("/plans", response_model=ReadingPlanResponse, status_code=201)
async def create_plan(
    body: ReadingPlanCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    first_chapter = body.first_chapter if body.source_type == "bible" else None
    _check_first_chapter(first_chapter, body.total_chapters)
    async with db.transaction():
        plan_id = await db.fetchval(
            "INSERT INTO reading_plans (couple_id, created_by, title, source_type, "
            "total_chapters, start_date, end_date, first_chapter) "
            "VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id",
            couple_id,
            user_id,
            body.title,
            body.source_type,
            body.total_chapters,
            body.start_date,
            body.end_date,
            first_chapter,
        )
        a_id, b_id = await partner_ids(db, couple_id)
        due_dates = _spread_due(body.start_date, body.end_date, body.total_chapters)
        await _save_chapters(db, plan_id, due_dates, a_id, b_id)
    return await _fetch_plan(db, couple_id, user_id, plan_id)


@reading_router.get("/plans", response_model=dict)
async def list_plans(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return {"plans": await fetch_plans(db, await _get_couple_id(db, user_id), user_id)}


async def fetch_chapters(
    db: asyncpg.Connection, couple_id: int, user_id: int, plan_id: int
) -> list[ReadingChapterResponse]:
    today = await couple_today(db, couple_id)
    a_id, _ = await partner_ids(db, couple_id)
    rows = await db.fetch(
        "SELECT rc.* FROM reading_chapters rc JOIN reading_plans p ON p.id = rc.plan_id "
        "WHERE rc.plan_id = $1 AND p.couple_id = $2 ORDER BY rc.chapter_number",
        plan_id,
        couple_id,
    )
    return [_row_to_chapter(c, today, user_id, a_id) for c in rows]


@reading_router.get("/plans/{plan_id}", response_model=dict)
async def get_plan(
    plan_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    plan = await _fetch_plan(db, couple_id, user_id, plan_id)
    return {
        **plan.model_dump(),
        "chapters": await fetch_chapters(db, couple_id, user_id, plan_id),
    }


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
    new_first = (
        body.first_chapter if "first_chapter" in body.model_fields_set else plan["first_chapter"]
    )
    if new_source != "bible":
        new_first = None
    _check_first_chapter(new_first, new_total)

    a_id, b_id = await partner_ids(db, couple_id)
    async with db.transaction():
        await db.execute(
            "UPDATE reading_plans SET title=$1, source_type=$2, total_chapters=$3, "
            "start_date=$4, end_date=$5, first_chapter=$6 WHERE id=$7 AND couple_id=$8",
            new_title,
            new_source,
            new_total,
            new_start,
            new_end,
            new_first,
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
    return await _fetch_plan(db, couple_id, user_id, plan_id)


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
    return _row_to_chapter(ch, await couple_today(db, couple_id), user_id, a_id)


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
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    chapter = await _update_chapter(db, plan_id, chapter_number, user_id, _tick)
    plan = await db.fetchrow("SELECT * FROM reading_plans WHERE id = $1", plan_id)
    if plan:
        first = _first_chapter(plan)
        what = (
            f"read: {reference(first + chapter_number - 1)}"
            if first
            else f"read a chapter of {plan['title']}"
        )
        tag = f"reading-{plan_id}"
        background.add_task(
            tell_partner, database.pool, plan["couple_id"], user_id, "reading", what, tag, once=tag
        )
    return chapter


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
    await db.execute(
        "UPDATE reading_plans SET reminder_enabled = $1 WHERE id = $2 AND couple_id = $3",
        body.enabled,
        plan_id,
        couple_id,
    )
    return await _fetch_plan(db, couple_id, user_id, plan_id)
