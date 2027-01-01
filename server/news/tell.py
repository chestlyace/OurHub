"""Tells someone what their partner did in the app."""

import asyncio
import time

import asyncpg

from config import settings
from journal import live
from models import NewsItem
from push.send import send_push

KEEP_DAYS = 30
SHOW_DAYS = 7
_TTL = 86_400
_MAX_TEXT = 200
# By then a connection that was cut off without notice is known to be.
_RECHECK_AFTER = live.PING_INTERVAL + live.PONG_TIMEOUT + 5

_waiting: set[asyncio.Task] = set()

# Only from someone who is still in the couple, and with the name they have now.
_NEWS = (
    "SELECT n.id, n.kind, m.name || ' ' || n.text AS text, n.tag, n.author_id, "
    "m.name AS author_name, n.created_at FROM news n "
    "JOIN couple_members m ON m.couple_id = n.couple_id AND m.user_id = n.author_id "
    "WHERE n.couple_id = $1 AND "
)


async def news_after(
    db: asyncpg.Connection, couple_id: int, user_id: int, after: int
) -> list[NewsItem]:
    rows = await db.fetch(
        f"{_NEWS} n.author_id <> $2 AND n.id > $3 "
        "AND n.created_at > NOW() - make_interval(days => $4) ORDER BY n.id",
        couple_id,
        user_id,
        after,
        SHOW_DAYS,
    )
    return [NewsItem(**row) for row in rows]


async def partner_of(
    db: asyncpg.Connection | asyncpg.Pool, couple_id: int, user_id: int
) -> int | None:
    return await db.fetchval(
        "SELECT user_id FROM couple_members WHERE couple_id = $1 AND user_id <> $2",
        couple_id,
        user_id,
    )


async def tell_partner(
    pool: asyncpg.Pool,
    couple_id: int,
    author_id: int,
    kind: str,
    text: str,
    tag: str,
    once: str | None = None,
) -> None:
    """Run in the background, after the response.

    [text] is what follows the author's name. News with the same [once] is told
    once a day.
    """
    partner_id = await partner_of(pool, couple_id, author_id)
    if partner_id is None:
        return
    async with pool.acquire() as db, db.transaction():
        # One at a time, so nobody sees a later number before an earlier one.
        await db.execute("SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", couple_id)
        news_id = await db.fetchval(
            "INSERT INTO news (couple_id, author_id, kind, text, tag, once) "
            "SELECT id, $2, $3, $4, $5, $6::text || '/' || (NOW() AT TIME ZONE timezone)::date "
            "FROM couples WHERE id = $1 ON CONFLICT DO NOTHING RETURNING id",
            couple_id,
            author_id,
            kind,
            text,
            tag,
            once,
        )
        await db.execute(
            "DELETE FROM news WHERE couple_id = $1 "
            "AND created_at < NOW() - make_interval(days => $2)",
            couple_id,
            KEEP_DAYS,
        )
    row = news_id and await pool.fetchrow(f"{_NEWS} n.id = $2", couple_id, news_id)
    if not row:
        return
    item = NewsItem(**row)
    watching = live.active_connections(couple_id, partner_id)
    told_at = time.monotonic()
    live.broadcast(
        couple_id,
        {"type": "news", "item": item.model_dump(mode="json"), "quiet": bool(watching)},
        except_user=author_id,
    )
    if not settings.push_enabled:
        return
    if watching:
        task = asyncio.create_task(
            _push_later(pool, couple_id, partner_id, item, watching, told_at)
        )
        _waiting.add(task)
        task.add_done_callback(_waiting.discard)
    else:
        await _push(pool, couple_id, partner_id, item)


async def _push_later(
    pool: asyncpg.Pool,
    couple_id: int,
    partner_id: int,
    item: NewsItem,
    watching: list[live.Connection],
    told_at: float,
) -> None:
    await asyncio.sleep(_RECHECK_AFTER)
    if all(connection.heard_at < told_at for connection in watching):
        await _push(pool, couple_id, partner_id, item)


async def _push(pool: asyncpg.Pool, couple_id: int, user_id: int, item: NewsItem) -> None:
    subscriptions = await pool.fetch(
        "SELECT s.id, s.endpoint, s.p256dh, s.auth, s.show_text FROM push_subscriptions s "
        "JOIN couple_members m ON m.user_id = s.user_id "
        "WHERE m.couple_id = $1 AND s.user_id = $2 AND s.news",
        couple_id,
        user_id,
    )

    def wording(show_text: bool) -> str:
        if show_text or item.kind == "thinking":
            return item.text[:_MAX_TEXT]
        return "Something new in Twofold"

    await asyncio.gather(*(
        send_push(
            pool,
            s,
            {"title": "Twofold", "body": wording(s["show_text"]), "tag": item.tag},
            _TTL,
        )
        for s in subscriptions
    ))
