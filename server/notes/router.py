from uuid import UUID

import asyncpg
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Path, Query
from fastapi.responses import JSONResponse

import database
from auth.security import get_current_user
from database import get_db
from journal import live
from models import (
    MAX_BIGINT,
    CreateNoteCommentRequest,
    NoteAlertsResponse,
    NoteChange,
    NoteChangeRequest,
    NoteComment,
    NoteHistoryResponse,
    NotePagesResponse,
    NoteSyncResponse,
    NoteVersion,
    NoteVersionResponse,
    UpdateNoteCommentRequest,
)
from notes import delta
from notes.alerts import MAX_ALERTS, alerts_after, announce
from notes.pages import (
    add_change,
    content_at,
    find_page,
    next_rev,
    to_change,
    to_comment,
    to_page,
)

notes_router = APIRouter(prefix="/notes", tags=["notes"])

MAX_MISSING = 500


async def _get_couple_id(db: asyncpg.Connection, user_id: int) -> int:
    couple_id = await db.fetchval(
        "SELECT couple_id FROM couple_members WHERE user_id = $1", user_id
    )
    if couple_id is None:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return couple_id


async def _lock_couple(db: asyncpg.Connection, user_id: int) -> int:
    """Allows one change at a time, so numbers and commits share one order."""
    couple_id = await _get_couple_id(db, user_id)
    await db.execute("SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", couple_id)
    # They may have left while waiting.
    if await _get_couple_id(db, user_id) != couple_id:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return couple_id


async def _page(db: asyncpg.Connection, couple_id: int, page_id: UUID) -> asyncpg.Record:
    page = await find_page(db, couple_id, page_id)
    if not page:
        raise HTTPException(status_code=404, detail="Page not found")
    return page


async def _rev(db: asyncpg.Connection, couple_id: int) -> int:
    return await db.fetchval("SELECT notes_rev FROM couples WHERE id = $1", couple_id)


@notes_router.get("/pages", response_model=NotePagesResponse)
async def list_pages(
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)
):
    """Everything, for a device that has nothing yet. Later changes follow from /sync."""
    async with db.transaction(isolation="repeatable_read", readonly=True):
        couple_id = await _get_couple_id(db, user_id)
        pages = await db.fetch(
            "SELECT * FROM note_pages WHERE couple_id = $1 AND purged_at IS NULL", couple_id
        )
        comments = await db.fetch(
            "SELECT * FROM note_comments WHERE couple_id = $1 AND deleted_at IS NULL", couple_id
        )
        return NotePagesResponse(
            pages=[to_page(row) for row in pages],
            comments=[to_comment(row) for row in comments],
            rev=await _rev(db, couple_id),
        )


@notes_router.get("/sync", response_model=NoteSyncResponse)
async def sync_notes(
    after: int = Query(ge=0, le=MAX_BIGINT),
    limit: int = Query(200, ge=1, le=500),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction(isolation="repeatable_read", readonly=True):
        couple_id = await _get_couple_id(db, user_id)
        newest = await _rev(db, couple_id)
        changes, comments = [
            await db.fetch(
                f"SELECT * FROM {table} WHERE couple_id = $1 AND rev > $2 ORDER BY rev LIMIT $3",
                couple_id,
                after,
                limit,
            )
            for table in ("note_changes", "note_comments")
        ]
    revs = sorted(row["rev"] for row in (*changes, *comments))
    # A comment changed since has a later number, so some numbers have nothing to send.
    rev = revs[limit - 1] if len(revs) >= limit else newest
    return NoteSyncResponse(
        changes=[to_change(row) for row in changes if row["rev"] <= rev],
        comments=[to_comment(row) for row in comments if row["rev"] <= rev],
        rev=rev,
        has_more=rev < newest,
    )


@notes_router.post(
    "/pages/{page_id}/changes",
    response_model=NoteChange,
    responses={409: {"description": "The changes this device doesn't have yet"}},
)
async def change_page(
    page_id: UUID,
    body: NoteChangeRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    async with db.transaction():
        couple_id = await _lock_couple(db, user_id)
        added = await add_change(db, couple_id, user_id, page_id, body)
        if added is None:
            missing = await db.fetch(
                "SELECT * FROM note_changes WHERE page_id = $1 AND rev > $2 ORDER BY rev LIMIT $3",
                page_id,
                body.base,
                MAX_MISSING,
            )
            return JSONResponse(
                {"changes": [to_change(row).model_dump(mode="json") for row in missing]},
                status_code=409,
            )
    row, is_new = added
    change = to_change(row)
    if is_new:
        live.broadcast(
            couple_id, {"type": "note_change", "change": change.model_dump(mode="json")}
        )
        if row["given"] is not None:
            background.add_task(announce, database.pool, couple_id, user_id, change.rev)
    return change


@notes_router.get("/pages/{page_id}/history", response_model=NoteHistoryResponse)
async def get_history(
    page_id: UUID,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await _page(db, await _get_couple_id(db, user_id), page_id)
    rows = await db.fetch(
        """
        SELECT MAX(rev) AS rev, MIN(author_id) AS author_id,
               MIN(created_at) AS started_at, MAX(created_at) AS ended_at
        FROM (
            SELECT *, COUNT(*) FILTER (WHERE starts) OVER (ORDER BY rev) AS version
            FROM (
                SELECT rev, author_id, created_at,
                       LAG(rev) OVER w IS NULL
                       OR author_id IS DISTINCT FROM LAG(author_id) OVER w
                       OR created_at - LAG(created_at) OVER w > INTERVAL '10 minutes' AS starts
                FROM note_changes WHERE page_id = $1 AND delta <> '[]'
                WINDOW w AS (ORDER BY rev)
            ) changes
        ) numbered
        GROUP BY version ORDER BY rev DESC LIMIT 200
        """,
        page_id,
    )
    return NoteHistoryResponse(versions=[NoteVersion(**row) for row in rows])


@notes_router.get("/pages/{page_id}/versions/{rev}", response_model=NoteVersionResponse)
async def get_version(
    page_id: UUID,
    rev: int = Path(ge=0, le=MAX_BIGINT),
    before: int | None = Query(None, ge=0, le=MAX_BIGINT),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """The page after change [rev], and after the earlier change [before] to compare it with."""
    await _page(db, await _get_couple_id(db, user_id), page_id)
    return NoteVersionResponse(
        content=delta.dumps(await content_at(db, page_id, rev)),
        previous=delta.dumps(await content_at(db, page_id, before or 0)),
    )


@notes_router.get("/alerts", response_model=NoteAlertsResponse)
async def get_alerts(
    after: int | None = Query(None, ge=0, le=MAX_BIGINT),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """What concerns this person since number [after]. Without it, only the newest number."""
    couple_id = await _get_couple_id(db, user_id)
    rev = await _rev(db, couple_id)
    found = [] if after is None else await alerts_after(db, couple_id, user_id, after)
    # With more waiting, the next request has to start where this one ends.
    if len(found) == MAX_ALERTS:
        return NoteAlertsResponse(alerts=found, rev=found[-1].rev)
    return NoteAlertsResponse(alerts=found, rev=max([rev, *(a.rev for a in found)]))


def _announce_comment(couple_id: int, comment: NoteComment) -> None:
    live.broadcast(couple_id, {"type": "note_comment", "comment": comment.model_dump(mode="json")})


@notes_router.post("/comments", response_model=NoteComment)
async def create_comment(
    body: CreateNoteCommentRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    async with db.transaction():
        couple_id = await _lock_couple(db, user_id)
        known = await db.fetchrow("SELECT * FROM note_comments WHERE id = $1", body.id)
        if known:
            if known["couple_id"] != couple_id:
                raise HTTPException(status_code=409, detail="This comment exists already")
            return to_comment(known)
        await _page(db, couple_id, body.page_id)
        if body.parent_id and not await db.fetchval(
            "SELECT 1 FROM note_comments WHERE id = $1 AND page_id = $2 AND parent_id IS NULL",
            body.parent_id,
            body.page_id,
        ):
            raise HTTPException(status_code=422, detail="The comment replied to was not found")
        row = await db.fetchrow(
            "INSERT INTO note_comments (id, couple_id, page_id, parent_id, rev, created_rev, "
            "author_id, text, quote) VALUES ($1, $2, $3, $4, $5, $5, $6, $7, $8) RETURNING *",
            body.id,
            couple_id,
            body.page_id,
            body.parent_id,
            await next_rev(db, couple_id),
            user_id,
            body.text,
            body.quote,
        )
    comment = to_comment(row)
    _announce_comment(couple_id, comment)
    if comment.parent_id:
        background.add_task(announce, database.pool, couple_id, user_id, comment.rev)
    return comment


@notes_router.patch("/comments/{comment_id}", response_model=NoteComment)
async def update_comment(
    comment_id: UUID,
    body: UpdateNoteCommentRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        couple_id = await _lock_couple(db, user_id)
        author = await db.fetchrow(
            "SELECT author_id FROM note_comments WHERE id = $1 AND couple_id = $2",
            comment_id,
            couple_id,
        )
        if not author:
            raise HTTPException(status_code=404, detail="Comment not found")
        if author["author_id"] != user_id and (body.text is not None or body.deleted):
            raise HTTPException(status_code=403, detail="Only the author can change this")
        row = await db.fetchrow(
            "UPDATE note_comments SET rev = $2, text = COALESCE($3, text), "
            "edited_at = CASE WHEN $3::text IS NULL THEN edited_at ELSE NOW() END, "
            "resolved_at = CASE WHEN $4::bool IS NULL THEN resolved_at WHEN $4 THEN NOW() END, "
            "deleted_at = CASE WHEN $5 THEN NOW() ELSE deleted_at END WHERE id = $1 RETURNING *",
            comment_id,
            await next_rev(db, couple_id),
            body.text,
            body.resolved,
            bool(body.deleted),
        )
    comment = to_comment(row)
    _announce_comment(couple_id, comment)
    return comment
