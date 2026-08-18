from fastapi import APIRouter, Depends, HTTPException
import asyncpg

from auth.security import hash_password, verify_password, create_access_token, create_refresh_token, decode_token
from database import get_db
from models import RegisterRequest, LoginRequest, RefreshRequest, TokenResponse, RefreshTokenResponse

auth_router = APIRouter(prefix="/auth", tags=["auth"])


@auth_router.post("/register", response_model=TokenResponse, status_code=201)
async def register(body: RegisterRequest, db: asyncpg.Connection = Depends(get_db)):
    existing = await db.fetchrow("SELECT id FROM users WHERE email = $1", body.email)
    if existing:
        raise HTTPException(status_code=409, detail="Email already registered")

    password_hash = hash_password(body.password)
    row = await db.fetchrow(
        "INSERT INTO users (email, password_hash) VALUES ($1, $2) RETURNING id",
        body.email,
        password_hash,
    )
    user_id = row["id"]
    return TokenResponse(
        user_id=user_id,
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/login", response_model=TokenResponse)
async def login(body: LoginRequest, db: asyncpg.Connection = Depends(get_db)):
    row = await db.fetchrow("SELECT id, password_hash FROM users WHERE email = $1", body.email)
    if not row or not verify_password(body.password, row["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid credentials")

    user_id = row["id"]
    return TokenResponse(
        user_id=user_id,
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/refresh", response_model=RefreshTokenResponse)
async def refresh(body: RefreshRequest, db: asyncpg.Connection = Depends(get_db)):
    try:
        payload = decode_token(body.refresh_token)
        user_id = int(payload["sub"])
    except Exception:
        raise HTTPException(status_code=401, detail="Invalid or expired refresh token")

    exists = await db.fetchrow("SELECT id FROM users WHERE id = $1", user_id)
    if not exists:
        raise HTTPException(status_code=401, detail="User not found")

    return RefreshTokenResponse(
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )
