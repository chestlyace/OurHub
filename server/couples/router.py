import secrets

from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import get_current_user
from database import get_db
from models import (
    CreateCoupleRequest,
    JoinCoupleRequest,
    CoupleResponse,
    CoupleWithUserResponse,
    UpdateCoupleRequest,
    UpdateProfileRequest,
    UserResponse,
)

couples_router = APIRouter(prefix="/couples", tags=["couples"])

INVITE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def _generate_invite_code() -> str:
    return "".join(secrets.choice(INVITE_CHARS) for _ in range(6))


def _row_to_couple_response(row) -> CoupleResponse:
    return CoupleResponse(
        id=row["id"],
        invite_code=row["invite_code"],
        accent_color=row["accent_color"],
        pin_hash=row["pin_hash"],
        created_at=row["created_at"],
    )


def _row_to_couple_with_user_response(couple_row, member_row) -> CoupleWithUserResponse:
    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=UserResponse(
            id=member_row["id"],
            name=member_row["name"],
            role=member_row["role"],
            favorite_color=member_row["favorite_color"],
        ),
        partner=None,
    )


async def _fetch_partner_row(db: asyncpg.Connection, couple_id: int, user_id: int):
    return await db.fetchrow(
        "SELECT id, name, role, favorite_color FROM couple_members WHERE couple_id = $1 AND user_id <> $2 ORDER BY id ASC LIMIT 1",
        couple_id,
        user_id,
    )


def _row_to_user_response(row) -> UserResponse:
    return UserResponse(
        id=row["id"],
        name=row["name"],
        role=row["role"],
        favorite_color=row["favorite_color"],
    )


@couples_router.post("", response_model=CoupleResponse, status_code=201)
async def create_couple(
    body: CreateCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    invite_code = _generate_invite_code()

    couple_row = await db.fetchrow(
        "INSERT INTO couples (invite_code, accent_color, pin_hash) VALUES ($1, $2, $3) RETURNING id, invite_code, accent_color, pin_hash, created_at",
        invite_code,
        body.accent_color,
        body.pin_hash,
    )

    await db.execute(
        "INSERT INTO couple_members (couple_id, user_id, name, role) VALUES ($1, $2, $3, $4)",
        couple_row["id"],
        user_id,
        body.name,
        "owner",
    )

    return _row_to_couple_response(couple_row)


@couples_router.post("/join", response_model=CoupleResponse)
async def join_couple(
    body: JoinCoupleRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_row = await db.fetchrow(
        "SELECT id, invite_code, accent_color, pin_hash, created_at FROM couples WHERE invite_code = $1",
        body.invite_code.upper(),
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Invalid invite code")

    existing = await db.fetchrow(
        "SELECT id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if existing:
        raise HTTPException(status_code=409, detail="Already joined a couple")

    await db.execute(
        "INSERT INTO couple_members (couple_id, user_id, name, role) VALUES ($1, $2, $3, $4)",
        couple_row["id"],
        user_id,
        body.name,
        "partner",
    )

    return _row_to_couple_response(couple_row)


@couples_router.get("/me", response_model=CoupleWithUserResponse)
async def get_my_couple(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    member_row = await db.fetchrow(
        "SELECT id, couple_id, name, role, favorite_color FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not member_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")

    couple_row = await db.fetchrow(
        "SELECT id, invite_code, accent_color, pin_hash, created_at FROM couples WHERE id = $1",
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
        "SELECT id, couple_id, name, role, favorite_color FROM couple_members WHERE user_id = $1",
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
        "SELECT id, invite_code, accent_color, pin_hash, created_at FROM couples WHERE id = $1",
        member_row["couple_id"],
    )
    if not couple_row:
        raise HTTPException(status_code=404, detail="Couple not found")

    member_row = await db.fetchrow(
        "SELECT id, couple_id, name, role, favorite_color FROM couple_members WHERE user_id = $1",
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
        "SELECT id, couple_id, name, role, favorite_color FROM couple_members WHERE user_id = $1",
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
        "SELECT id, invite_code, accent_color, pin_hash, created_at FROM couples WHERE id = $1",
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


@couples_router.delete("/me", status_code=204)
async def leave_couple(
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    member_row = await db.fetchrow(
        "SELECT id, couple_id FROM couple_members WHERE user_id = $1",
        user_id,
    )
    if not member_row:
        raise HTTPException(status_code=404, detail="Not part of a couple")

    couple_id = member_row["couple_id"]

    await db.execute(
        "DELETE FROM couple_members WHERE user_id = $1",
        user_id,
    )

    remaining = await db.fetchval(
        "SELECT COUNT(*) FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    if remaining == 0:
        await db.execute("DELETE FROM couples WHERE id = $1", couple_id)
