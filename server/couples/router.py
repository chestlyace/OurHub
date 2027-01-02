import hmac

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, Response
import asyncpg

from auth.attempts import AttemptLimiter
from auth.security import check_password, get_current_user, random_code
from couples.leaving import INVITE_CODE_LENGTH, leave
from couples.members import reassign_slots
from database import get_db
from journal import live, media
from models import (
    ChangePinRequest,
    CreateCoupleRequest,
    JoinCoupleRequest,
    CoupleResponse,
    CoupleWithUserResponse,
    ResetPinRequest,
    UpdateCoupleRequest,
    UpdateProfileRequest,
    UserResponse,
    VerifyPinRequest,
)
from wallpapers.store import seed

couples_router = APIRouter(prefix="/couples", tags=["couples"])

COUPLE_COLUMNS = "id, invite_code, accent_color, created_at"
MEMBER_COLUMNS = "user_id, couple_id, name, role, favorite_color, photo_ref, about"

pin_limiter = AttemptLimiter()
join_limiter = AttemptLimiter()
# New accounts are free, so guessing is limited by where it comes from too.
join_address_limiter = AttemptLimiter(limit=30)


def _row_to_couple_response(row) -> CoupleResponse:
    return CoupleResponse(
        id=row["id"],
        invite_code=row["invite_code"],
        accent_color=row["accent_color"],
        created_at=row["created_at"],
    )


def _row_to_user_response(row) -> UserResponse:
    return UserResponse(
        id=row["user_id"],
        name=row["name"],
        role=row["role"],
        favorite_color=row["favorite_color"],
        photo_ref=row["photo_ref"],
        about=row["about"],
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
            random_code(INVITE_CODE_LENGTH),
            body.accent_color,
            body.pin_hash,
            body.timezone,
        )
        await _add_member(db, couple_row["id"], user_id, body.name, "owner")
        await seed(db, couple_row["id"])
    return _row_to_couple_response(couple_row)


@couples_router.post("/join", response_model=CoupleResponse)
async def join_couple(
    body: JoinCoupleRequest,
    request: Request,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    address = request.client and request.client.host
    join_limiter.attempt(user_id)
    join_address_limiter.attempt(address)
    async with db.transaction():
        await _ensure_unpaired(db, user_id)
        couple_row = await db.fetchrow(
            f"SELECT {COUPLE_COLUMNS} FROM couples WHERE invite_code = $1 FOR UPDATE",
            body.invite_code.upper(),
        )
        if not couple_row:
            raise HTTPException(status_code=404, detail="Invalid invite code")
        join_limiter.succeeded(user_id)
        join_address_limiter.harmless(address)
        members = await db.fetchval(
            "SELECT COUNT(*) FROM couple_members WHERE couple_id = $1", couple_row["id"]
        )
        if members >= 2:
            raise HTTPException(status_code=409, detail="This couple already has two members")
        await _add_member(db, couple_row["id"], user_id, body.name, "partner")
        await reassign_slots(db, couple_row["id"], user_id)
    return _row_to_couple_response(couple_row)


async def _my_couple(db: asyncpg.Connection, user_id: int) -> CoupleWithUserResponse:
    couple_row = await db.fetchrow(
        "SELECT c.id, c.invite_code, c.accent_color, c.created_at, "
        "u.recovery_hash IS NOT NULL AS has_recovery_code "
        "FROM couple_members m JOIN couples c ON c.id = m.couple_id JOIN users u ON u.id = m.user_id "
        "WHERE m.user_id = $1",
        user_id,
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")
    members = {
        row["user_id"] == user_id: _row_to_user_response(row)
        for row in await db.fetch(
            f"SELECT {MEMBER_COLUMNS} FROM couple_members WHERE couple_id = $1", couple_row["id"]
        )
    }
    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=members[True],
        partner=members.get(False),
        has_recovery_code=couple_row["has_recovery_code"],
    )


@couples_router.get("/me", response_model=CoupleWithUserResponse)
async def get_my_couple(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    return await _my_couple(db, user_id)


@couples_router.patch("/me/profile", response_model=CoupleWithUserResponse)
async def update_my_profile(
    body: UpdateProfileRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    async with db.transaction():
        # The couple's row first, like everything that takes one of its photos.
        couple_id = await db.fetchval(
            "SELECT c.id FROM couples c JOIN couple_members cm ON cm.couple_id = c.id "
            "WHERE cm.user_id = $1 FOR NO KEY UPDATE OF c",
            user_id,
        )
        before = await db.fetchrow(
            "SELECT photo_ref, about FROM couple_members WHERE user_id = $1", user_id
        )
        # They may have left while waiting.
        if couple_id is None or before is None:
            raise HTTPException(status_code=404, detail="Not part of a couple")
        photo, about = before
        if "about" in body.model_fields_set:
            about = (body.about or "").strip() or None
        if "photo_ref" in body.model_fields_set and body.photo_ref != photo:
            photo = body.photo_ref
            if photo and (
                not await media.can_be_taken(db, couple_id, [photo])
                or await db.fetchval(
                    "SELECT 1 FROM wallpapers WHERE couple_id = $1 AND ref = $2", couple_id, photo
                )
            ):
                raise HTTPException(status_code=422, detail="Unknown photo")
            if before["photo_ref"]:
                background.add_task(media.delete_photos, [before["photo_ref"]])
        await db.execute(
            "UPDATE couple_members SET name = $1, favorite_color = $2, photo_ref = $3, about = $4 "
            "WHERE user_id = $5",
            body.name,
            body.favorite_color,
            photo,
            about,
            user_id,
        )
    return await _my_couple(db, user_id)


@couples_router.patch("/me/couple", response_model=CoupleWithUserResponse)
async def update_my_couple(
    body: UpdateCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await db.execute(
        "UPDATE couples SET accent_color = $1 "
        "WHERE id = (SELECT couple_id FROM couple_members WHERE user_id = $2)",
        body.accent_color,
        user_id,
    )
    return await _my_couple(db, user_id)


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


@couples_router.put("/me/pin/reset", status_code=204, response_class=Response)
async def reset_pin(
    body: ResetPinRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """For a forgotten PIN: the account's password stands in for it."""
    await check_password(db, user_id, body.password)
    if not await db.fetchval(
        "UPDATE couples SET pin_hash = $1 "
        "WHERE id = (SELECT couple_id FROM couple_members WHERE user_id = $2) RETURNING id",
        body.new_pin_hash,
        user_id,
    ):
        raise HTTPException(status_code=404, detail="Not part of a couple")
    pin_limiter.succeeded(user_id)


@couples_router.delete("/me", status_code=204)
async def leave_couple(
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    async with db.transaction():
        if not await leave(db, background, user_id):
            raise HTTPException(status_code=404, detail="Not part of a couple")
    live.disconnect_user(user_id)
