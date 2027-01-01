import hmac
import secrets

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Response
import asyncpg

from auth.attempts import AttemptLimiter
from auth.security import get_current_user
from couples.members import reassign_slots
from database import get_db
from journal import live, media
from notes.cleanup import photos_of_couple
from models import (
    ChangePinRequest,
    CreateCoupleRequest,
    JoinCoupleRequest,
    CoupleResponse,
    CoupleWithUserResponse,
    UpdateCoupleRequest,
    UpdateProfileRequest,
    UserResponse,
    VerifyPinRequest,
)

couples_router = APIRouter(prefix="/couples", tags=["couples"])

COUPLE_COLUMNS = "id, invite_code, accent_color, created_at"
MEMBER_COLUMNS = "user_id, couple_id, name, role, favorite_color"

pin_limiter = AttemptLimiter()

INVITE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def _generate_invite_code() -> str:
    return "".join(secrets.choice(INVITE_CHARS) for _ in range(6))


def _row_to_couple_response(row) -> CoupleResponse:
    return CoupleResponse(
        id=row["id"],
        invite_code=row["invite_code"],
        accent_color=row["accent_color"],
        created_at=row["created_at"],
    )


async def _fetch_partner_row(db: asyncpg.Connection, couple_id: int, user_id: int):
    return await db.fetchrow(
        f"SELECT {MEMBER_COLUMNS} FROM couple_members WHERE couple_id = $1 AND user_id <> $2",
        couple_id,
        user_id,
    )


def _row_to_user_response(row) -> UserResponse:
    return UserResponse(
        id=row["user_id"],
        name=row["name"],
        role=row["role"],
        favorite_color=row["favorite_color"],
    )


async def _ensure_unpaired(db: asyncpg.Connection, user_id: int) -> None:
    """Locks the user's row first, so parallel requests can't both find them unpaired."""
    await db.execute("SELECT 1 FROM users WHERE id = $1 FOR UPDATE", user_id)
    if await db.fetchrow("SELECT 1 FROM couple_members WHERE user_id = $1", user_id):
        raise HTTPException(status_code=409, detail="Already joined a couple")


async def _add_member(db: asyncpg.Connection, couple_id: int, user_id: int, name: str, role: str):
    await db.execute(
        "INSERT INTO couple_members (couple_id, user_id, name, role) VALUES ($1, $2, $3, $4)",
        couple_id,
        user_id,
        name,
        role,
    )


@couples_router.post("", response_model=CoupleResponse, status_code=201)
async def create_couple(
    body: CreateCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        await _ensure_unpaired(db, user_id)
        couple_row = await db.fetchrow(
            "INSERT INTO couples (invite_code, accent_color, pin_hash, timezone) "
            f"VALUES ($1, $2, $3, $4) RETURNING {COUPLE_COLUMNS}",
            _generate_invite_code(),
            body.accent_color,
            body.pin_hash,
            body.timezone,
        )
        await _add_member(db, couple_row["id"], user_id, body.name, "owner")
    return _row_to_couple_response(couple_row)


@couples_router.post("/join", response_model=CoupleResponse)
async def join_couple(
    body: JoinCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction():
        await _ensure_unpaired(db, user_id)
        couple_row = await db.fetchrow(
            f"SELECT {COUPLE_COLUMNS} FROM couples WHERE invite_code = $1 FOR UPDATE",
            body.invite_code.upper(),
        )
        if not couple_row:
            raise HTTPException(status_code=404, detail="Invalid invite code")
        members = await db.fetchval(
            "SELECT COUNT(*) FROM couple_members WHERE couple_id = $1", couple_row["id"]
        )
        if members >= 2:
            raise HTTPException(status_code=409, detail="This couple already has two members")
        await _add_member(db, couple_row["id"], user_id, body.name, "partner")
        await reassign_slots(db, couple_row["id"], user_id)
    return _row_to_couple_response(couple_row)


@couples_router.get("/me", response_model=CoupleWithUserResponse)
async def get_my_couple(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    member_row = await db.fetchrow(
        f"SELECT {MEMBER_COLUMNS} FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not member_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")

    couple_row = await db.fetchrow(
        f"SELECT {COUPLE_COLUMNS} FROM couples WHERE id = $1",
        member_row["couple_id"],
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Couple not found")

    partner_row = await _fetch_partner_row(db, member_row["couple_id"], user_id)
    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=_row_to_user_response(member_row),
        partner=_row_to_user_response(partner_row) if partner_row else None,
    )


@couples_router.patch("/me/profile", response_model=CoupleWithUserResponse)
async def update_my_profile(
    body: UpdateProfileRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    member_row = await db.fetchrow(
        f"SELECT {MEMBER_COLUMNS} FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not member_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")

    await db.execute(
        "UPDATE couple_members SET name = $1, favorite_color = $2 WHERE user_id = $3",
        body.name,
        body.favorite_color,
        user_id,
    )

    couple_row = await db.fetchrow(
        f"SELECT {COUPLE_COLUMNS} FROM couples WHERE id = $1",
        member_row["couple_id"],
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Couple not found")

    member_row = await db.fetchrow(
        f"SELECT {MEMBER_COLUMNS} FROM couple_members WHERE user_id = $1",
        user_id,
    )
    partner_row = await _fetch_partner_row(db, member_row["couple_id"], user_id)
    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=_row_to_user_response(member_row),
        partner=_row_to_user_response(partner_row) if partner_row else None,
    )


@couples_router.patch("/me/couple", response_model=CoupleWithUserResponse)
async def update_my_couple(
    body: UpdateCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    member_row = await db.fetchrow(
        f"SELECT {MEMBER_COLUMNS} FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not member_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")

    await db.execute(
        "UPDATE couples SET accent_color = $1 WHERE id = $2",
        body.accent_color,
        member_row["couple_id"],
    )

    couple_row = await db.fetchrow(
        f"SELECT {COUPLE_COLUMNS} FROM couples WHERE id = $1",
        member_row["couple_id"],
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Couple not found")

    partner_row = await _fetch_partner_row(db, member_row["couple_id"], user_id)
    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=_row_to_user_response(member_row),
        partner=_row_to_user_response(partner_row) if partner_row else None,
    )


async def _check_pin(db: asyncpg.Connection, user_id: int, pin_hash: str) -> int:
    """The user's couple ID, if [pin_hash] matches the couple's PIN."""
    row = await db.fetchrow(
        "SELECT c.id, c.pin_hash FROM couples c "
        "JOIN couple_members cm ON cm.couple_id = c.id WHERE cm.user_id = $1",
        user_id,
    )
    if not row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    pin_limiter.attempt(user_id)
    if not hmac.compare_digest(row["pin_hash"].encode(), pin_hash.encode()):
        raise HTTPException(status_code=403, detail="Wrong PIN")
    pin_limiter.succeeded(user_id)
    return row["id"]


@couples_router.post("/me/pin/verify", status_code=204, response_class=Response)
async def verify_pin(
    body: VerifyPinRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await _check_pin(db, user_id, body.pin_hash)


@couples_router.put("/me/pin", status_code=204, response_class=Response)
async def change_pin(
    body: ChangePinRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await _check_pin(db, user_id, body.current_pin_hash)
    await db.execute(
        "UPDATE couples SET pin_hash = $1 WHERE id = $2", body.new_pin_hash, couple_id
    )


@couples_router.delete("/me", status_code=204)
async def leave_couple(
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    async with db.transaction():
        couple_id = await db.fetchval(
            "SELECT c.id FROM couples c JOIN couple_members cm ON cm.couple_id = c.id "
            "WHERE cm.user_id = $1 FOR UPDATE OF c",
            user_id,
        )
        if couple_id is None:
            raise HTTPException(status_code=404, detail="Not part of a couple")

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
            background.add_task(media.delete_photos, await photos_of_couple(db, couple_id))
            await db.execute("DELETE FROM couples WHERE id = $1", couple_id)
        else:
            # The person who left has seen the old code.
            await db.execute(
                "UPDATE couples SET invite_code = $1 WHERE id = $2",
                _generate_invite_code(),
                couple_id,
            )
    live.disconnect_user(user_id)
