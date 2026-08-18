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

    return CoupleWithUserResponse(
        couple=_row_to_couple_response(couple_row),
        user=UserResponse(
            id=member_row["id"],
            name=member_row["name"],
            role=member_row["role"],
            favorite_color=member_row["favorite_color"],
        ),
    )
