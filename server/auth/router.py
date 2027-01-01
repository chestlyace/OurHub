from fastapi import APIRouter, Depends, HTTPException
import asyncpg
import jwt

from auth.attempts import AttemptLimiter
from auth.security import hash_password, verify_password, create_access_token, create_refresh_token, decode_token
from database import get_db
from models import RegisterRequest, LoginRequest, RefreshRequest, TokenResponse, RefreshTokenResponse

auth_router = APIRouter(prefix="/auth", tags=["auth"])

login_limiter = AttemptLimiter()


@auth_router.post("/register", response_model=TokenResponse, status_code=201)
async def register(body: RegisterRequest, db: asyncpg.Connection = Depends(get_db)):
    email = body.email.lower()
    existing = await db.fetchrow("SELECT id FROM users WHERE LOWER(email) = $1", email)
    if existing:
        raise HTTPException(status_code=409, detail="Email already registered")

    password_hash = hash_password(body.password)
    row = await db.fetchrow(
        "INSERT INTO users (email, password_hash) VALUES ($1, $2) "
        "ON CONFLICT (email) DO NOTHING RETURNING id",
        email,
        password_hash,
    )
    if not row:
        raise HTTPException(status_code=409, detail="Email already registered")
    user_id = row["id"]
    return TokenResponse(
        user_id=user_id,
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/login", response_model=TokenResponse)
async def login(body: LoginRequest, db: asyncpg.Connection = Depends(get_db)):
    email = body.email.lower()
    login_limiter.attempt(email)
    # Older accounts may differ only in case: the exact spelling wins.
    row = await db.fetchrow(
        "SELECT id, password_hash FROM users WHERE LOWER(email) = $1 "
        "ORDER BY (email = $2) DESC, id LIMIT 1",
        email,
        body.email,
    )
    if not row or not verify_password(body.password, row["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid credentials")
    login_limiter.succeeded(email)

    user_id = row["id"]
    return TokenResponse(
        user_id=user_id,
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/refresh", response_model=RefreshTokenResponse)
async def refresh(body: RefreshRequest, db: asyncpg.Connection = Depends(get_db)):
    try:
        user_id = decode_token(body.refresh_token, "refresh")
    except (jwt.InvalidTokenError, ValueError):
        raise HTTPException(status_code=401, detail="Invalid or expired refresh token")

    exists = await db.fetchrow("SELECT id FROM users WHERE id = $1", user_id)
    if not exists:
        raise HTTPException(status_code=401, detail="User not found")

    return RefreshTokenResponse(
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )
