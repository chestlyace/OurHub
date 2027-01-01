from datetime import datetime, timezone
import secrets

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Response
from fastapi.responses import JSONResponse
import asyncpg
import jwt

from auth.attempts import AttemptLimiter
from auth.export import export_data
from auth.security import (
    check_password,
    create_access_token,
    create_refresh_token,
    decode_claims,
    end_sessions,
    get_current_user,
    hash_password,
    new_recovery_code,
    verify_password,
    verify_recovery_code,
)
from couples.leaving import leave
from database import get_db
from journal import live
from models import (
    ChangePasswordRequest,
    LoginRequest,
    PasswordRequest,
    RecoverableTokenResponse,
    RecoveryCodeResponse,
    RefreshRequest,
    RefreshTokenResponse,
    RegisterRequest,
    ResetPasswordRequest,
    TokenResponse,
)

auth_router = APIRouter(prefix="/auth", tags=["auth"])

login_limiter = AttemptLimiter()
reset_limiter = AttemptLimiter()


def _session(user_id: int) -> dict:
    return {
        "user_id": user_id,
        "access_token": create_access_token(user_id),
        "refresh_token": create_refresh_token(user_id),
    }


async def _end_others(db: asyncpg.Connection, user_id: int, at: datetime) -> None:
    """Signs out every device, apart from the one that now gets a new session."""
    end_sessions(user_id, at)
    live.disconnect_user(user_id, live.TOKEN_REFUSED)
    # A browser that is signed out must not get notifications. This one subscribes again.
    await db.execute("DELETE FROM push_subscriptions WHERE user_id = $1", user_id)


async def _find_user(db: asyncpg.Connection, email: str) -> asyncpg.Record | None:
    # Older accounts may differ only in case: the exact spelling wins.
    return await db.fetchrow(
        "SELECT id, password_hash, recovery_hash FROM users WHERE LOWER(email) = $1 "
        "ORDER BY (email = $2) DESC, id LIMIT 1",
        email.lower(),
        email,
    )


@auth_router.post("/register", response_model=RecoverableTokenResponse, status_code=201)
async def register(body: RegisterRequest, db: asyncpg.Connection = Depends(get_db)):
    email = body.email.lower()
    existing = await db.fetchrow("SELECT id FROM users WHERE LOWER(email) = $1", email)
    if existing:
        raise HTTPException(status_code=409, detail="Email already registered")

    recovery_code, recovery_hash = new_recovery_code()
    user_id = await db.fetchval(
        "INSERT INTO users (email, password_hash, recovery_hash) VALUES ($1, $2, $3) "
        "ON CONFLICT (email) DO NOTHING RETURNING id",
        email,
        hash_password(body.password),
        recovery_hash,
    )
    if not user_id:
        raise HTTPException(status_code=409, detail="Email already registered")
    return RecoverableTokenResponse(**_session(user_id), recovery_code=recovery_code)


@auth_router.post("/login", response_model=TokenResponse)
async def login(body: LoginRequest, db: asyncpg.Connection = Depends(get_db)):
    email = body.email.lower()
    login_limiter.attempt(email)
    row = await _find_user(db, body.email)
    if not row or not verify_password(body.password, row["password_hash"]):
        raise HTTPException(status_code=401, detail="Invalid credentials")
    login_limiter.succeeded(email)
    return TokenResponse(**_session(row["id"]))


@auth_router.post("/refresh", response_model=RefreshTokenResponse)
async def refresh(body: RefreshRequest, db: asyncpg.Connection = Depends(get_db)):
    try:
        claims = decode_claims(body.refresh_token, "refresh")
        user_id = int(claims["sub"])
    except (jwt.InvalidTokenError, ValueError):
        raise HTTPException(status_code=401, detail="Invalid or expired refresh token")

    user = await db.fetchrow("SELECT sessions_from FROM users WHERE id = $1", user_id)
    if not user:
        raise HTTPException(status_code=401, detail="User not found")
    valid_from = user["sessions_from"]
    if valid_from and claims.get("iat", 0) < valid_from.timestamp():
        raise HTTPException(status_code=401, detail="Invalid or expired refresh token")

    return RefreshTokenResponse(
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


@auth_router.post("/reset", response_model=RecoverableTokenResponse)
async def reset_password(body: ResetPasswordRequest, db: asyncpg.Connection = Depends(get_db)):
    email = body.email.lower()
    reset_limiter.attempt(email)
    user = await _find_user(db, body.email)
    matches = verify_recovery_code(body.recovery_code, user and user["recovery_hash"])
    if matches:
        recovery_code, recovery_hash = new_recovery_code()
        now = datetime.now(timezone.utc)
        # Only if it is still the code: one sent twice at the same moment works once.
        matches = await db.fetchval(
            "UPDATE users SET password_hash = $2, recovery_hash = $3, sessions_from = $4 "
            "WHERE id = $1 AND recovery_hash = $5 RETURNING TRUE",
            user["id"],
            hash_password(body.new_password),
            recovery_hash,
            now,
            user["recovery_hash"],
        )
    if not matches:
        raise HTTPException(status_code=400, detail="That email and recovery code don't match.")
    await _end_others(db, user["id"], now)
    reset_limiter.succeeded(email)
    login_limiter.succeeded(email)
    return RecoverableTokenResponse(**_session(user["id"]), recovery_code=recovery_code)


@auth_router.post("/recovery-code", response_model=RecoveryCodeResponse)
async def replace_recovery_code(
    body: PasswordRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await check_password(db, user_id, body.password)
    recovery_code, recovery_hash = new_recovery_code()
    await db.execute("UPDATE users SET recovery_hash = $2 WHERE id = $1", user_id, recovery_hash)
    return RecoveryCodeResponse(recovery_code=recovery_code)


@auth_router.put("/password", response_model=RecoverableTokenResponse)
async def change_password(
    body: ChangePasswordRequest,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    """The recovery code changes too: whoever knew the password may have made themselves one."""
    await check_password(db, user_id, body.current_password)
    recovery_code, recovery_hash = new_recovery_code()
    now = datetime.now(timezone.utc)
    await db.execute(
        "UPDATE users SET password_hash = $2, recovery_hash = $3, sessions_from = $4 "
        "WHERE id = $1",
        user_id,
        hash_password(body.new_password),
        recovery_hash,
        now,
    )
    await _end_others(db, user_id, now)
    return RecoverableTokenResponse(**_session(user_id), recovery_code=recovery_code)


@auth_router.get("/export")
async def export(
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)
):
    return JSONResponse(
        await export_data(db, user_id),
        headers={"Content-Disposition": 'attachment; filename="twofold-data.json"'},
    )


@auth_router.post("/delete", status_code=204, response_class=Response)
async def delete_account(
    body: PasswordRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    """Keeps an empty account: what this person wrote with their partner hangs on it."""
    await check_password(db, user_id, body.password)
    now = datetime.now(timezone.utc)
    async with db.transaction():
        # Locked first, as when joining a couple.
        await db.execute("SELECT 1 FROM users WHERE id = $1 FOR UPDATE", user_id)
        await leave(db, background, user_id)
        await db.execute(
            "UPDATE journal_entries SET author_name = 'Deleted user', "
            "author_favorite_color = NULL WHERE author_id = $1",
            user_id,
        )
        # Nobody can see these any more.
        for table, owner in (
            ("push_subscriptions", "user_id"),
            ("daily_answers", "user_id"),
            ("news", "author_id"),
        ):
            await db.execute(f"DELETE FROM {table} WHERE {owner} = $1", user_id)
        await db.execute(
            "UPDATE users SET email = 'deleted-' || id || '@deleted.invalid', "
            "password_hash = $2, recovery_hash = NULL, sessions_from = $3, last_seen_at = NULL "
            "WHERE id = $1",
            user_id,
            hash_password(secrets.token_hex(32)),
            now,
        )
    end_sessions(user_id, now)
    live.disconnect_user(user_id)
