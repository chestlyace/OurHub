import json
from uuid import UUID

import asyncpg
from fastapi import HTTPException

from journal import media
from models import NoteChange, NoteChangeRequest, NoteComment, NotePage, NoteProps
from notes import delta
from notes.delta import InvalidDelta

MAX_CONTENT = 1_000_000
# At most this many changes are replayed to show an earlier version of a page.
SNAPSHOT_EVERY = 100

_COLUMNS = tuple(name for name in NoteProps.model_fields if name != "deleted")
_REQUIRED = ("title", "kind", "is_template", "deleted")


def to_page(row: asyncpg.Record) -> NotePage:
    return NotePage(
        **{k: row[k] for k in NotePage.model_fields if k != "props"},
        props=NoteProps(**{k: row[k] for k in _COLUMNS}, deleted=row["deleted_at"] is not None),
    )


def to_change(row: asyncpg.Record) -> NoteChange:
    return NoteChange(**{**row, "props": json.loads(row["props"])})


def to_comment(row: asyncpg.Record) -> NoteComment:
    return NoteComment(
        **row, resolved=row["resolved_at"] is not None, deleted=row["deleted_at"] is not None
    )


async def next_rev(db: asyncpg.Connection, couple_id: int) -> int:
    return await db.fetchval(
        "UPDATE couples SET notes_rev = notes_rev + 1 WHERE id = $1 RETURNING notes_rev", couple_id
    )


async def find_page(db: asyncpg.Connection, couple_id: int, page_id: UUID) -> asyncpg.Record | None:
    """The page's row, or None if there is no such page yet."""
    row = await db.fetchrow("SELECT * FROM note_pages WHERE id = $1", page_id)
    if row and (row["couple_id"] != couple_id or row["purged_at"]):
        raise HTTPException(status_code=404, detail="Page not found")
    return row


async def _check(
    db: asyncpg.Connection, couple_id: int, ops: list[dict], props: NoteProps, fields: dict
) -> None:
    if any(fields.get(name, "") is None for name in _REQUIRED):
        raise HTTPException(status_code=422, detail="This cannot be empty")
    if props.owner_id is not None and not await db.fetchval(
        "SELECT 1 FROM couple_members WHERE couple_id = $1 AND user_id = $2",
        couple_id,
        props.owner_id,
    ):
        raise HTTPException(status_code=422, detail="Unknown owner")
    if not all(media.belongs_to(ref, couple_id) for ref in delta.embeds(ops, "image")):
        raise HTTPException(status_code=422, detail="Unknown photo")


def _task_given(ops: list[dict], partner_id: int | None, before: list, after: list) -> str | None:
    """The first task that [ops] gave to the partner."""
    if str(partner_id) not in delta.embeds(ops, "person"):
        return None
    had = {task.text for task in before if task.person == partner_id}
    return next(
        (t.text for t in after if t.person == partner_id and not t.done and t.text not in had), None
    )


async def add_change(
    db: asyncpg.Connection, couple_id: int, user_id: int, page_id: UUID, body: NoteChangeRequest
) -> tuple[asyncpg.Record, bool] | None:
    """Adds a change under the couple's lock, and returns it and whether it is new.

    None if the device first has to fit it around changes it doesn't have yet.
    """
    known = await db.fetchrow(
        "SELECT * FROM note_changes WHERE page_id = $1 AND client_id = $2 AND couple_id = $3",
        page_id,
        body.client_id,
        couple_id,
    )
    if known:
        return known, False
    page = await find_page(db, couple_id, page_id)
    if body.base < (page["rev"] if page else 0):
        return None
    if body.base and not page:
        raise HTTPException(status_code=404, detail="Page not found")
    if body.base > (page["rev"] if page else 0):
        raise HTTPException(status_code=422, detail="Unknown version")

    before = delta.parse(page["content"]) if page else []
    try:
        ops = delta.parse(body.delta)
        content = delta.apply(before, ops)
    except InvalidDelta as e:
        raise HTTPException(status_code=422, detail=f"The change could not be applied: {e}")
    fields = body.props.model_dump(exclude_unset=True)
    await _check(db, couple_id, ops, body.props, fields)
    text = delta.dumps(content)
    if len(text) > MAX_CONTENT:
        raise HTTPException(status_code=422, detail="This page is too long")

    rev = await next_rev(db, couple_id)
    if not page:
        await db.execute(
            "INSERT INTO note_pages (id, couple_id, rev, content, created_by) "
            "VALUES ($1, $2, 0, '', $3)",
            page_id,
            couple_id,
            user_id,
        )
    values = {k: v for k, v in fields.items() if k != "deleted"}
    assignments = "".join(f", {name} = ${i}" for i, name in enumerate(values, 5))
    if "deleted" in fields:
        assignments += f", deleted_at = {'NOW()' if fields['deleted'] else 'NULL'}"
    await db.execute(
        "UPDATE note_pages SET rev = $2, content = $3, updated_by = $4, updated_at = NOW()"
        f"{assignments} WHERE id = $1",
        page_id,
        rev,
        text,
        user_id,
        *values.values(),
    )

    given = None
    old_tasks, new_tasks = delta.tasks(before), delta.tasks(content)
    if new_tasks != old_tasks:
        await _store_tasks(db, page_id, new_tasks)
        partner_id = await db.fetchval(
            "SELECT user_id FROM couple_members WHERE couple_id = $1 AND user_id <> $2",
            couple_id,
            user_id,
        )
        is_template = fields.get("is_template", bool(page and page["is_template"]))
        if not is_template:
            given = _task_given(ops, partner_id, old_tasks, new_tasks)
    keep_copy = await db.fetchval(
        "SELECT COUNT(*) = $2 AND NOT COALESCE(BOOL_OR(has_copy), FALSE) FROM ("
        "SELECT content IS NOT NULL AS has_copy FROM note_changes WHERE page_id = $1 "
        "ORDER BY rev DESC LIMIT $2) latest",
        page_id,
        SNAPSHOT_EVERY - 1,
    )
    change = await db.fetchrow(
        "INSERT INTO note_changes "
        "(couple_id, rev, page_id, author_id, client_id, delta, props, given, content) "
        "VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING *",
        couple_id,
        rev,
        page_id,
        user_id,
        body.client_id,
        delta.dumps(ops),
        body.props.model_dump_json(exclude_unset=True),
        given,
        text if keep_copy else None,
    )
    return change, True


async def _store_tasks(db: asyncpg.Connection, page_id: UUID, tasks: list[delta.Task]) -> None:
    await db.execute("DELETE FROM note_tasks WHERE page_id = $1", page_id)
    await db.executemany(
        "INSERT INTO note_tasks (page_id, position, text, done, person_id, due_on, remind_at) "
        "VALUES ($1, $2, $3, $4, $5, $6, $7)",
        [
            (page_id, i, t.text, t.done, t.person, t.due, t.remind_at)
            for i, t in enumerate(tasks)
            if t.remind_at
        ],
    )


async def content_at(db: asyncpg.Connection, page_id: UUID, rev: int) -> list[dict]:
    """The page's text as it was after change [rev]."""
    snapshot = await db.fetchrow(
        "SELECT rev, content FROM note_changes WHERE page_id = $1 AND rev <= $2 "
        "AND content IS NOT NULL ORDER BY rev DESC LIMIT 1",
        page_id,
        rev,
    )
    content = delta.parse(snapshot["content"]) if snapshot else []
    for row in await db.fetch(
        "SELECT delta FROM note_changes WHERE page_id = $1 AND rev > $2 AND rev <= $3 ORDER BY rev",
        page_id,
        snapshot["rev"] if snapshot else 0,
        rev,
    ):
        content = delta.apply(content, delta.parse(row["delta"]))
    return content
