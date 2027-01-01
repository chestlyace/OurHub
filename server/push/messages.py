import asyncio

import asyncpg

from config import settings
from journal import live
from models import JournalEntryResponse
from push.send import send_push

# A day: a message is still news when the phone comes back on.
_TTL = 86_400
_MAX_TEXT = 200
# By then a connection that was cut off without notice is known to be.
_RECHECK_AFTER = live.PING_INTERVAL + live.PONG_TIMEOUT + 5

_waiting: set[asyncio.Task] = set()


def _summary(entry: JournalEntryResponse) -> str:
    if entry.text:
        return entry.text[:_MAX_TEXT]
    if entry.voice_url:
        return "🎤 Voice note"
    if entry.image_urls:
        return "📷 Photo"
    return f"Feeling {entry.mood}"


async def push_message(pool: asyncpg.Pool, entry: JournalEntryResponse) -> None:
    """Notifies the partner's browsers, unless they have the app open in front of them."""
    if settings.push_enabled and not await _push(pool, entry):
        task = asyncio.create_task(_push_later(pool, entry))
        _waiting.add(task)
        task.add_done_callback(_waiting.discard)


async def _push_later(pool: asyncpg.Pool, entry: JournalEntryResponse) -> None:
    await asyncio.sleep(_RECHECK_AFTER)
    await _push(pool, entry, later=True)


async def _push(pool: asyncpg.Pool, entry: JournalEntryResponse, later: bool = False) -> bool:
    """Whether the partner no longer needs to be told."""
    subscriptions = await pool.fetch(
        "SELECT s.id, s.user_id, s.endpoint, s.p256dh, s.auth, s.show_text "
        "FROM push_subscriptions s JOIN couple_members m ON m.user_id = s.user_id "
        "WHERE m.couple_id = $1 AND s.user_id <> $2",
        entry.couple_id,
        entry.author_id,
    )
    if not subscriptions:
        return True
    if live.is_active(entry.couple_id, subscriptions[0]["user_id"]):
        return False
    unread = await pool.fetch(
        "SELECT id FROM journal_entries WHERE couple_id = $1 AND author_id = $2 "
        "AND deleted_at IS NULL AND id > COALESCE("
        "(SELECT read_id FROM journal_reads WHERE couple_id = $1 AND user_id = $3), 0)",
        entry.couple_id,
        entry.author_id,
        subscriptions[0]["user_id"],
    )
    ids = {row["id"] for row in unread}
    if entry.id not in ids or (later and entry.id != max(ids)):
        return True  # Read or deleted meanwhile, or counted by a newer one's notification.
    private = {
        "title": "Twofold",
        "body": "New message" if len(unread) == 1 else f"{len(unread)} new messages",
    }
    open_text = {"title": entry.author_name, "body": _summary(entry)}
    await asyncio.gather(*(
        send_push(pool, s, {**(open_text if s["show_text"] else private), "tag": "chat"}, _TTL)
        for s in subscriptions
    ))
    return True
