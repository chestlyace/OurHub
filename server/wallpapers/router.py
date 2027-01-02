from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
import asyncpg

import database
from auth.security import get_current_user
from couples.members import get_couple_id
from database import get_db
from journal import media
from models import (
    AddWallpapersRequest,
    OrderWallpapersRequest,
    UpdateWallpaperRequest,
    UpdateWallpapersRequest,
    WallpapersResponse,
)
from wallpapers.starters import STARTERS
from wallpapers.store import fetch_wallpapers, purge_removed, settle

wallpapers_router = APIRouter(prefix="/wallpapers", tags=["wallpapers"])

MAX_PICTURES = 30


async def _lock(db: asyncpg.Connection, user_id: int) -> int:
    """The couple's ID, with one change to its gallery at a time."""
    couple_id = await get_couple_id(db, user_id)
    await db.execute("SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", couple_id)
    # The user may have left while waiting.
    if await get_couple_id(db, user_id) != couple_id:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    return couple_id


def _check_theirs(wallpaper_id: int, ids: list[int]) -> None:
    if wallpaper_id not in ids:
        raise HTTPException(status_code=404, detail="Wallpaper not found")


async def _reorder(db: asyncpg.Connection, ids: list[int]) -> None:
    await db.execute(
        "UPDATE wallpapers w SET position = s.n "
        "FROM unnest($1::bigint[]) WITH ORDINALITY AS s(id, n) WHERE w.id = s.id",
        ids,
    )


@wallpapers_router.get("", response_model=WallpapersResponse)
async def get_wallpapers(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    # All of it from one moment.
    async with db.transaction(isolation="repeatable_read", readonly=True):
        return await fetch_wallpapers(db, await get_couple_id(db, user_id))


@wallpapers_router.post("", response_model=WallpapersResponse, status_code=201)
async def add_wallpapers(
    body: AddWallpapersRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        couple_id = await _lock(db, user_id)
        refs = [picture.ref for picture in body.pictures]
        # Removing a wallpaper deletes its photo, which must not be one of a message.
        if not all(media.belongs_to(ref, couple_id) for ref in refs) or await db.fetchval(
            "SELECT 1 FROM journal_entries WHERE couple_id = $1 AND image_urls && $2::text[] "
            "LIMIT 1",
            couple_id,
            refs,
        ):
            raise HTTPException(status_code=422, detail="Unknown photo")
        _, ids = await settle(db, couple_id)
        if len(ids) + len(refs) > MAX_PICTURES:
            raise HTTPException(
                status_code=409, detail=f"The gallery is full ({MAX_PICTURES} pictures)."
            )
        await _reorder(db, ids)
        await db.executemany(
            "INSERT INTO wallpapers (couple_id, ref, added_by, position, min_dim, min_dim_light) "
            "VALUES ($1, $2, $3, $4, $5, $6) ON CONFLICT (couple_id, ref) DO NOTHING",
            [
                (couple_id, p.ref, user_id, position, p.min_dim, p.min_dim_light)
                for position, p in enumerate(body.pictures, len(ids) + 1)
            ],
        )
        return await fetch_wallpapers(db, couple_id)


@wallpapers_router.patch("", response_model=WallpapersResponse)
async def update_wallpapers(
    body: UpdateWallpapersRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        couple_id = await _lock(db, user_id)
        current, ids = await settle(db, couple_id)
        if "current_id" in body.model_fields_set:
            current = body.current_id
            if current is not None:
                _check_theirs(current, ids)
        if body.every in ("daily", "weekly") and current is None and ids:
            current = ids[0]
        await db.execute(
            "UPDATE couple_wallpaper SET current_id = $2, every = COALESCE($3, every) "
            "WHERE couple_id = $1",
            couple_id,
            current,
            body.every,
        )
        return await fetch_wallpapers(db, couple_id)


@wallpapers_router.put("/order", response_model=WallpapersResponse)
async def order_wallpapers(
    body: OrderWallpapersRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        couple_id = await _lock(db, user_id)
        _, ids = await settle(db, couple_id)
        # The other one may have added or removed some meanwhile.
        wanted = [i for i in dict.fromkeys(body.ids) if i in ids]
        await _reorder(db, wanted + [i for i in ids if i not in wanted])
        return await fetch_wallpapers(db, couple_id)


@wallpapers_router.patch("/{wallpaper_id}", response_model=WallpapersResponse)
async def update_wallpaper(
    wallpaper_id: int,
    body: UpdateWallpaperRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        couple_id = await _lock(db, user_id)
        _, ids = await settle(db, couple_id)
        _check_theirs(wallpaper_id, ids)
        await db.execute(
            "UPDATE wallpapers SET dim = COALESCE($3, dim), focus_x = COALESCE($4, focus_x), "
            "focus_y = COALESCE($5, focus_y) WHERE id = $1 AND couple_id = $2",
            wallpaper_id,
            couple_id,
            body.dim,
            body.focus_x,
            body.focus_y,
        )
        return await fetch_wallpapers(db, couple_id)


@wallpapers_router.delete("/{wallpaper_id}", response_model=WallpapersResponse)
async def remove_wallpaper(
    wallpaper_id: int,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    async with db.transaction():
        couple_id = await _lock(db, user_id)
        current, ids = await settle(db, couple_id)
        _check_theirs(wallpaper_id, ids)
        if wallpaper_id == current:
            following = ids[(ids.index(current) + 1) % len(ids)]
            await db.execute(
                "UPDATE couple_wallpaper SET current_id = $2 WHERE couple_id = $1",
                couple_id,
                following if following != current else None,
            )
        await db.execute(
            "DELETE FROM wallpapers WHERE id = $1 AND ref = ANY($2::text[])",
            wallpaper_id,
            list(STARTERS),
        )
        await db.execute("UPDATE wallpapers SET removed_at = NOW() WHERE id = $1", wallpaper_id)
        answer = await fetch_wallpapers(db, couple_id)
    background.add_task(purge_removed, database.pool)
    return answer
