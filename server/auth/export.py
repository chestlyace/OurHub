from datetime import date, datetime, timezone

import asyncpg
from fastapi.encoders import jsonable_encoder

from journal.entries import ENTRY_SELECT, to_response
from models import CalendarEventResponse
from notes import delta
from prayer.router import fetch_points
from questions.router import fetch_answered
from reading.router import fetch_chapters, fetch_plans
from wallpapers.store import fetch_wallpapers

_BOXES = {"checked": "[x] ", "unchecked": "[ ] ", "bullet": "- ", "ordered": "- "}


def _readable(content: str, names: dict[str, str]) -> str:
    """A page as plain text, with photos and people in words."""
    lines, line = [], ""
    for op in delta.parse(content):
        value = op["insert"]
        if isinstance(value, dict):
            kind, data = next(iter(value.items()))
            line += f"@{names.get(data, 'someone')}" if kind == "person" else f"[{kind}: {data}]"
            continue
        *ended, rest = value.split("\n")
        box = _BOXES.get(op.get("attributes", {}).get("list"), "")
        for part in ended:
            lines.append(box + line + part)
            line = ""
        line += rest
    return delta.clean_text("\n".join(lines)).strip()


async def _notes(db: asyncpg.Connection, couple_id: int, names: dict[str, str]) -> list[dict]:
    comments = await db.fetch(
        "SELECT page_id, author_id, text, quote, created_at FROM note_comments "
        "WHERE couple_id = $1 AND deleted_at IS NULL ORDER BY created_at",
        couple_id,
    )
    return [
        {
            "title": page["title"],
            "text": _readable(page["content"], names),
            "created_by": page["created_by"],
            "created_at": page["created_at"],
            "updated_at": page["updated_at"],
            "deadline": page["deadline"],
            "comments": [
                {k: v for k, v in c.items() if k != "page_id"}
                for c in comments
                if c["page_id"] == page["id"]
            ],
        }
        for page in await db.fetch(
            "SELECT * FROM note_pages WHERE couple_id = $1 AND deleted_at IS NULL "
            "ORDER BY created_at",
            couple_id,
        )
    ]


async def _schedules(db: asyncpg.Connection, couple_id: int) -> list[dict]:
    prayed = await db.fetch(
        "SELECT c.schedule_id, c.occurrence_date AS day, array_remove(ARRAY["
        "CASE WHEN c.a_done THEN c.a_user_id END, CASE WHEN c.b_done THEN c.b_user_id END], NULL) "
        "AS user_ids FROM prayer_confirmations c JOIN prayer_schedules s ON s.id = c.schedule_id "
        "WHERE s.couple_id = $1 AND (c.a_done OR c.b_done) ORDER BY c.occurrence_date",
        couple_id,
    )
    return [
        {
            "title": s["title"],
            "weekdays": s["weekdays"],
            "time": s["time"].strftime("%H:%M"),
            "created_at": s["created_at"],
            "prayed": [
                {"day": p["day"], "user_ids": p["user_ids"]}
                for p in prayed
                if p["schedule_id"] == s["id"]
            ],
        }
        for s in await db.fetch(
            "SELECT * FROM prayer_schedules WHERE couple_id = $1 ORDER BY created_at", couple_id
        )
    ]


async def _couple(db: asyncpg.Connection, couple_id: int, user_id: int) -> dict:
    """What both partners can see in the app. Their sign-in, PIN and invite code are not in it."""
    members = await db.fetch(
        "SELECT user_id AS id, name, role, favorite_color, photo_ref, about "
        "FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    couple = await db.fetchrow("SELECT created_at, timezone FROM couples WHERE id = $1", couple_id)
    return {
        "couple": {**couple, "members": [dict(m) for m in members]},
        "messages": [
            to_response(row)
            for row in await db.fetch(
                f"{ENTRY_SELECT} WHERE je.couple_id = $1 AND je.deleted_at IS NULL ORDER BY je.id",
                couple_id,
            )
        ],
        "notes": await _notes(db, couple_id, {str(m["id"]): m["name"] for m in members}),
        "events": [
            CalendarEventResponse(**row)
            for row in await db.fetch(
                "SELECT * FROM calendar_events WHERE couple_id = $1 ORDER BY start_at", couple_id
            )
        ],
        "prayer_points": await fetch_points(db, couple_id, user_id),
        "prayer_schedules": await _schedules(db, couple_id),
        "reading_plans": [
            {
                **plan.model_dump(exclude={"today", "behind"}),
                "chapters": await fetch_chapters(db, couple_id, user_id, plan.id),
            }
            for plan in await fetch_plans(db, couple_id, user_id)
        ],
        "wallpapers": [p.ref for p in (await fetch_wallpapers(db, couple_id)).pictures],
        # Like in the app, without what the partner wrote on days this person didn't answer.
        "questions": await fetch_answered(db, couple_id, user_id, date.max),
    }


async def export_data(db: asyncpg.Connection, user_id: int) -> dict:
    async with db.transaction(isolation="repeatable_read", readonly=True):
        user = await db.fetchrow("SELECT id, email, created_at FROM users WHERE id = $1", user_id)
        couple_id = await db.fetchval(
            "SELECT couple_id FROM couple_members WHERE user_id = $1", user_id
        )
        return jsonable_encoder({
            "exported_at": datetime.now(timezone.utc),
            "user": dict(user),
            **(await _couple(db, couple_id, user_id) if couple_id else {"couple": None}),
        })
