from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    CreateGoalRequest,
    UpdateGoalRequest,
    GoalResponse,
    GoalDetailResponse,
    GoalListResponse,
    GoalTaskResponse,
    TaskCreateRequest,
    TaskUpdateRequest,
)

goals_router = APIRouter(prefix="/goals", tags=["goals"])

GOAL_COLUMNS = (
    "g.id, g.couple_id, g.owner_id, g.title, g.description, g.period, g.deadline, "
    "g.reminder_cadence, g.reminder_hour, g.reminder_minute, g.created_at"
)

PROGRESS_AGG = (
    "COUNT(gt.id) AS total_count, "
    "COUNT(gt.id) FILTER (WHERE gt.done) AS done_count"
)


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    row = await db.fetchrow(
        "SELECT couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return row["couple_id"]


def _owner_type(owner_id, user_id: int) -> str:
    if owner_id is None:
        return "joint"
    return "mine" if owner_id == user_id else "his"


async def _fetch_goal_row(db: asyncpg.Connection, goal_id: int, couple_id: int):
    return await db.fetchrow(
        f"SELECT {GOAL_COLUMNS}, {PROGRESS_AGG} "
        "FROM goals g LEFT JOIN goal_tasks gt ON gt.goal_id = g.id "
        "WHERE g.id = $1 AND g.couple_id = $2 "
        "GROUP BY g.id",
        goal_id,
        couple_id,
    )


def _row_to_goal(row, user_id: int) -> GoalResponse:
    total = row["total_count"]
    done = row["done_count"]
    progress = round(100 * done / total) if total else 0
    return GoalResponse(
        id=row["id"],
        couple_id=row["couple_id"],
        owner_id=row["owner_id"],
        owner_type=_owner_type(row["owner_id"], user_id),
        title=row["title"],
        description=row["description"],
        period=row["period"],
        deadline=row["deadline"],
        reminder_cadence=row["reminder_cadence"],
        reminder_hour=row["reminder_hour"],
        reminder_minute=row["reminder_minute"],
        progress_pct=progress,
        done_count=done,
        total_count=total,
        created_at=row["created_at"],
    )


@goals_router.post("", response_model=GoalResponse, status_code=201)
async def create_goal(
    body: CreateGoalRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)
    owner_id = user_id if body.owner_type == "mine" else None

    row = await db.fetchrow(
        f"INSERT INTO goals (couple_id, owner_id, title, description, period, deadline, created_by) "
        f"VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING id",
        couple_id,
        owner_id,
        body.title,
        body.description,
        body.period,
        body.deadline,
        user_id,
    )

    goal_row = await _fetch_goal_row(db, row["id"], couple_id)
    return _row_to_goal(goal_row, user_id)


@goals_router.get("", response_model=GoalListResponse)
async def list_goals(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    rows = await db.fetch(
        f"SELECT {GOAL_COLUMNS}, {PROGRESS_AGG} "
        "FROM goals g LEFT JOIN goal_tasks gt ON gt.goal_id = g.id "
        "WHERE g.couple_id = $1 "
        "GROUP BY g.id "
        "ORDER BY g.created_at DESC",
        couple_id,
    )
    goals = [_row_to_goal(r, user_id) for r in rows]
    return GoalListResponse(goals=goals, total=len(goals))


@goals_router.get("/{goal_id}", response_model=GoalDetailResponse)
async def get_goal(
    goal_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    goal_row = await _fetch_goal_row(db, goal_id, couple_id)
    if not goal_row:
        raise HTTPException(status_code=404, detail="Goal not found")

    task_rows = await db.fetch(
        "SELECT id, goal_id, title, done, sort_order "
        "FROM goal_tasks WHERE goal_id = $1 ORDER BY sort_order, id",
        goal_id,
    )

    goal = _row_to_goal(goal_row, user_id)
    tasks = [
        GoalTaskResponse(
            id=t["id"],
            goal_id=t["goal_id"],
            title=t["title"],
            done=t["done"],
            sort_order=t["sort_order"],
        )
        for t in task_rows
    ]
    detail = GoalDetailResponse(**goal.model_dump(), tasks=tasks)
    return detail


@goals_router.patch("/{goal_id}", response_model=GoalResponse)
async def update_goal(
    goal_id: int,
    body: UpdateGoalRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    existing = await db.fetchrow(
        "SELECT id FROM goals WHERE id = $1 AND couple_id = $2",
        goal_id,
        couple_id,
    )
    if not existing:
        raise HTTPException(status_code=404, detail="Goal not found")

    provided = body.model_fields_set
    nullable_columns = {"description", "deadline", "reminder_cadence", "reminder_hour", "reminder_minute"}
    sets: list[str] = []
    params: list = []
    idx = 1
    for column, value in (
        ("title", body.title),
        ("description", body.description),
        ("period", body.period),
        ("deadline", body.deadline),
        ("reminder_cadence", body.reminder_cadence),
        ("reminder_hour", body.reminder_hour),
        ("reminder_minute", body.reminder_minute),
    ):
        if column in provided and (value is not None or column in nullable_columns):
            sets.append(f"{column} = ${idx}")
            params.append(value)
            idx += 1

    if sets:
        params.append(goal_id)
        await db.execute(
            f"UPDATE goals SET {', '.join(sets)} WHERE id = ${idx}",
            *params,
        )

    goal_row = await _fetch_goal_row(db, goal_id, couple_id)
    return _row_to_goal(goal_row, user_id)


@goals_router.delete("/{goal_id}", status_code=204)
async def delete_goal(
    goal_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    result = await db.execute(
        "DELETE FROM goals WHERE id = $1 AND couple_id = $2",
        goal_id,
        couple_id,
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Goal not found")


@goals_router.post("/{goal_id}/tasks", response_model=GoalTaskResponse, status_code=201)
async def create_task(
    goal_id: int,
    body: TaskCreateRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    goal = await db.fetchrow(
        "SELECT id FROM goals WHERE id = $1 AND couple_id = $2",
        goal_id,
        couple_id,
    )
    if not goal:
        raise HTTPException(status_code=404, detail="Goal not found")

    max_order = await db.fetchval(
        "SELECT COALESCE(MAX(sort_order), -1) + 1 FROM goal_tasks WHERE goal_id = $1",
        goal_id,
    )
    row = await db.fetchrow(
        "INSERT INTO goal_tasks (goal_id, title, sort_order) VALUES ($1, $2, $3) "
        "RETURNING id, goal_id, title, done, sort_order",
        goal_id,
        body.title,
        max_order,
    )
    return GoalTaskResponse(**dict(row))


@goals_router.patch("/{goal_id}/tasks/{task_id}", response_model=GoalTaskResponse)
async def update_task(
    goal_id: int,
    task_id: int,
    body: TaskUpdateRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    task = await db.fetchrow(
        "SELECT gt.id, gt.goal_id FROM goal_tasks gt "
        "JOIN goals g ON g.id = gt.goal_id "
        "WHERE gt.id = $1 AND gt.goal_id = $2 AND g.couple_id = $3",
        task_id,
        goal_id,
        couple_id,
    )
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    sets: list[str] = []
    params: list = []
    idx = 1
    for column, value in (("title", body.title), ("done", body.done)):
        if value is not None:
            sets.append(f"{column} = ${idx}")
            params.append(value)
            idx += 1

    if not sets:
        raise HTTPException(status_code=400, detail="No fields to update")

    params.append(task_id)
    row = await db.fetchrow(
        f"UPDATE goal_tasks SET {', '.join(sets)} WHERE id = ${idx} "
        "RETURNING id, goal_id, title, done, sort_order",
        *params,
    )
    return GoalTaskResponse(**dict(row))


@goals_router.delete("/{goal_id}/tasks/{task_id}", status_code=204)
async def delete_task(
    goal_id: int,
    task_id: int,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _get_couple_id(db, user_id)

    result = await db.execute(
        "DELETE FROM goal_tasks gt USING goals g "
        "WHERE gt.goal_id = g.id AND gt.id = $1 AND g.id = $2 AND g.couple_id = $3",
        task_id,
        goal_id,
        couple_id,
    )
    if result == "DELETE 0":
        raise HTTPException(status_code=404, detail="Task not found")
