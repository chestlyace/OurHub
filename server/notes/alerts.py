"""Tells someone about a task given to them, or a reply to their comment."""

import asyncio

import asyncpg

from config import settings
from journal import live
from models import NoteAlert
from push.send import send_push

_TTL = 86_400
_MAX_TEXT = 200
MAX_ALERTS = 50
# By then a connection that was cut off without notice is known to be.
_RECHECK_AFTER = live.PING_INTERVAL + live.PONG_TIMEOUT + 5

_waiting: set[asyncio.Task] = set()

# $1 the couple, $2 the person to tell, $3 the last number they know of.
_ALERTS = """
SELECT a.rev, a.page_id, a.kind, a.text, p.title AS page_title, m.name AS author_name
FROM (
    SELECT rev, page_id, author_id, 'task' AS kind, given AS text FROM note_changes
    WHERE couple_id = $1 AND author_id <> $2 AND rev > $3 AND given IS NOT NULL
    UNION ALL
    SELECT c.created_rev, c.page_id, c.author_id, 'reply', c.text FROM note_comments c
    WHERE c.couple_id = $1 AND c.author_id <> $2 AND c.created_rev > $3
    AND c.deleted_at IS NULL AND EXISTS (
        SELECT 1 FROM note_comments mine
        WHERE mine.author_id = $2 AND (mine.id = c.parent_id OR mine.parent_id = c.parent_id)
    )
) a
JOIN note_pages p ON p.id = a.page_id AND p.deleted_at IS NULL
LEFT JOIN couple_members m ON m.couple_id = $1 AND m.user_id = a.author_id
ORDER BY a.rev LIMIT $4
"""


async def alerts_after(
    db: asyncpg.Connection | asyncpg.Pool, couple_id: int, user_id: int, rev: int
) -> list[NoteAlert]:
    rows = await db.fetch(_ALERTS, couple_id, user_id, rev, MAX_ALERTS)
    return [NoteAlert(**row) for row in rows]


async def announce(pool: asyncpg.Pool, couple_id: int, author_id: int, rev: int) -> None:
    """Tells the partner about change [rev], if it concerns them."""
    partner_id = await pool.fetchval(
        "SELECT user_id FROM couple_members WHERE couple_id = $1 AND user_id <> $2",
        couple_id,
        author_id,
    )
    if partner_id is None:
        return
    found = await alerts_after(pool, couple_id, partner_id, rev - 1)
    if not found or found[0].rev != rev:
        return
    alert = found[0]
    quiet = live.is_active(couple_id, partner_id)
    live.broadcast(
        couple_id,
        {"type": "note_alert", "alert": alert.model_dump(mode="json"), "quiet": quiet},
        except_user=author_id,
    )
    if not settings.push_enabled:
        return
    if quiet:
        task = asyncio.create_task(_push_later(pool, couple_id, partner_id, alert))
        _waiting.add(task)
        task.add_done_callback(_waiting.discard)
    else:
        await _push(pool, couple_id, partner_id, alert)


async def _push_later(
    pool: asyncpg.Pool, couple_id: int, partner_id: int, alert: NoteAlert
) -> None:
    await asyncio.sleep(_RECHECK_AFTER)
    if live.is_active(couple_id, partner_id):
        return
    # It may have been deleted since.
    found = await alerts_after(pool, couple_id, partner_id, alert.rev - 1)
    if found and found[0].rev == alert.rev:
        await _push(pool, couple_id, partner_id, found[0])


def _wording(alert: NoteAlert, show_text: bool) -> dict:
    is_task = alert.kind == "task"
    if not show_text:
        body = "You were given a task" if is_task else "New reply to your comment"
        return {"title": "Twofold", "body": body}
    name = alert.author_name or "Your partner"
    return {
        "title": f"{name} gave you a task" if is_task else f"{name} replied",
        "body": " · ".join(t for t in (alert.text[:_MAX_TEXT], alert.page_title) if t),
    }


async def _push(pool: asyncpg.Pool, couple_id: int, user_id: int, alert: NoteAlert) -> None:
    subscriptions = await pool.fetch(
        "SELECT s.id, s.endpoint, s.p256dh, s.auth, s.show_text FROM push_subscriptions s "
        "JOIN couple_members m ON m.user_id = s.user_id "
        "WHERE m.couple_id = $1 AND s.user_id = $2 AND s.notes",
        couple_id,
        user_id,
    )
    await asyncio.gather(*(
        send_push(pool, s, {**_wording(alert, s["show_text"]), "tag": f"note-{alert.page_id}"}, _TTL)
        for s in subscriptions
    ))
