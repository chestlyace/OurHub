import asyncpg
from fastapi import BackgroundTasks

from auth.security import random_code
from journal import media
from notes.cleanup import photos_of_couple
from wallpapers import store as wallpapers

INVITE_CODE_LENGTH = 6


async def leave(db: asyncpg.Connection, background: BackgroundTasks, user_id: int) -> bool:
    """Takes the user out of their couple, inside the caller's transaction.

    The last one to leave takes the couple and everything in it along. False if
    they were not part of one.
    """
    couple_id = await db.fetchval(
        "SELECT c.id FROM couples c JOIN couple_members cm ON cm.couple_id = c.id "
        "WHERE cm.user_id = $1 FOR UPDATE OF c",
        user_id,
    )
    if couple_id is None:
        return False

    photo = await db.fetchval("SELECT photo_ref FROM couple_members WHERE user_id = $1", user_id)
    if photo:
        background.add_task(media.delete_photos, [photo])
    await db.execute(
        "UPDATE journal_entries je SET author_name = cm.name, "
        "author_favorite_color = cm.favorite_color FROM couple_members cm "
        "WHERE cm.user_id = $1 AND je.author_id = $1 AND je.couple_id = $2",
        user_id,
        couple_id,
    )
    await db.execute("DELETE FROM couple_members WHERE user_id = $1", user_id)
    remaining = await db.fetchval(
        "SELECT COUNT(*) FROM couple_members WHERE couple_id = $1", couple_id
    )
    if remaining == 0:
        entries = await db.fetch(
            "SELECT id, image_urls, voice_url FROM journal_entries WHERE couple_id = $1 "
            "AND (voice_url IS NOT NULL OR image_urls IS NOT NULL)",
            couple_id,
        )
        background.add_task(media.delete_files_of, entries)
        photos = await photos_of_couple(db, couple_id)
        photos += await wallpapers.photos_of_couple(db, couple_id)
        background.add_task(media.delete_photos, photos)
        await db.execute("DELETE FROM couples WHERE id = $1", couple_id)
    else:
        # The person who left has seen the old code.
        await db.execute(
            "UPDATE couples SET invite_code = $1 WHERE id = $2",
            random_code(INVITE_CODE_LENGTH),
            couple_id,
        )
    return True
