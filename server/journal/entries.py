import json

import asyncpg

from models import JournalEntryResponse, JournalReceipt

# A member's current name and color, or those they had when they left the couple.
ENTRY_SELECT = (
    "SELECT je.*, COALESCE(cm.name, je.author_name) AS shown_name, "
    "CASE WHEN cm.id IS NULL THEN je.author_favorite_color ELSE cm.favorite_color END "
    "AS shown_color, "
    "(SELECT json_agg(json_build_object('user_id', r.user_id, 'emoji', r.emoji) ORDER BY r.user_id) "
    "FROM journal_reactions r WHERE r.entry_id = je.id) AS reactions "
    "FROM journal_entries je LEFT JOIN couple_members cm "
    "ON cm.user_id = je.author_id AND cm.couple_id = je.couple_id "
)


def to_response(row) -> JournalEntryResponse:
    deleted = row["deleted_at"] is not None
    return JournalEntryResponse(
        id=row["id"],
        client_id=row["client_id"],
        rev=row["rev"],
        couple_id=row["couple_id"],
        author_id=row["author_id"],
        author_name=row["shown_name"],
        author_favorite_color=row["shown_color"],
        text=row["text"],
        mood=row["mood"],
        # Kept on a deleted entry only until its files are removed.
        voice_url=None if deleted else row["voice_url"],
        image_urls=[] if deleted else row["image_urls"] or [],
        media=json.loads(row["media"]) if row["media"] else None,
        reply_to_id=row["reply_to_id"],
        reactions=json.loads(row["reactions"]) if row["reactions"] else [],
        created_at=row["created_at"],
        edited_at=row["edited_at"],
        deleted=deleted,
    )


async def fetch_entry(
    db: asyncpg.Connection | asyncpg.Pool, couple_id: int, entry_id: int
) -> JournalEntryResponse | None:
    row = await db.fetchrow(
        f"{ENTRY_SELECT} WHERE je.id = $1 AND je.couple_id = $2", entry_id, couple_id
    )
    return to_response(row) if row else None


async def fetch_receipts(db: asyncpg.Connection, couple_id: int) -> list[JournalReceipt]:
    rows = await db.fetch(
        "SELECT user_id, delivered_id, read_id FROM journal_reads WHERE couple_id = $1", couple_id
    )
    return [JournalReceipt(**row) for row in rows]
