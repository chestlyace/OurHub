import re
import secrets
import time
from datetime import datetime, timedelta, timezone

import asyncpg
import jwt
from fastapi import Header, HTTPException
from passlib.context import CryptContext

from auth.attempts import AttemptLimiter
from config import settings

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

ALGORITHM = "HS256"

# Without letters and digits that look alike.
CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

password_limiter = AttemptLimiter()

# When the older sessions of a user ended. Like the attempts, it assumes a single
# server process, and saves every request a look in the database.
_ended: dict[int, float] = {}


def end_sessions(user_id: int, at: datetime) -> None:
    """Refuses every token from before [at], also where it is not used to get a new one."""
    _ended[user_id] = at.timestamp()


async def load_ended_sessions(pool: asyncpg.Pool) -> None:
    """After a restart. What ended longer ago than an access token lives no longer matters."""
    rows = await pool.fetch(
        "SELECT id, sessions_from FROM users "
        "WHERE sessions_from > NOW() - make_interval(mins => $1)",
        settings.access_token_expire_minutes,
    )
    for row in rows:
        end_sessions(row["id"], row["sessions_from"])


def hash_password(password: str) -> str:
    return pwd_context.hash(password)


def verify_password(plain: str, hashed: str | None) -> bool:
    """Takes as long without a hash, so the answer doesn't tell that there is none."""
    return pwd_context.verify(plain, hashed)


async def check_password(db: asyncpg.Connection, user_id: int, password: str) -> None:
    """For what needs the account's password although the person is signed in."""
    password_limiter.attempt(user_id)
    hashed = await db.fetchval("SELECT password_hash FROM users WHERE id = $1", user_id)
    if not verify_password(password, hashed):
        # Not 401, which would mean that the session is over.
        raise HTTPException(status_code=403, detail="Wrong password")
    password_limiter.succeeded(user_id)


def random_code(length: int) -> str:
    return "".join(secrets.choice(CODE_CHARS) for _ in range(length))


def new_recovery_code() -> tuple[str, str]:
    """A code to show once, and the hash to keep."""
    code = random_code(16)
    return "-".join(re.findall("....", code)), hash_password(code)


def verify_recovery_code(typed: str, hashed: str | None) -> bool:
    return verify_password(re.sub("[^A-Z0-9]", "", typed.upper()), hashed)


def _create_token(user_id: int, token_type: str, lifetime: timedelta) -> str:
    claims = {
        "sub": str(user_id),
        "type": token_type,
        # With fractions of a second, to tell tokens from before a new password from later ones.
        "iat": time.time(),
        "exp": datetime.now(timezone.utc) + lifetime,
    }
    return jwt.encode(claims, settings.jwt_secret, algorithm=ALGORITHM)


def create_access_token(user_id: int) -> str:
    return _create_token(
        user_id, "access", timedelta(minutes=settings.access_token_expire_minutes)
    )


def create_refresh_token(user_id: int) -> str:
    return _create_token(user_id, "refresh", timedelta(days=settings.refresh_token_expire_days))


def decode_claims(token: str, expected_type: str) -> dict:
    """Raises jwt.InvalidTokenError unless the token is valid and of that type."""
    claims = jwt.decode(
        token,
        settings.jwt_secret,
        algorithms=[ALGORITHM],
        options={"require": ["exp", "sub"]},
    )
    if claims.get("type") != expected_type:
        raise jwt.InvalidTokenError("Wrong token type")
    if claims.get("iat", 0) < _ended.get(int(claims["sub"]), 0):
        raise jwt.InvalidTokenError("The session has ended")
    return claims


def decode_token(token: str, expected_type: str) -> int:
    """The user ID of a valid token."""
    return int(decode_claims(token, expected_type)["sub"])


async def get_current_user(authorization: str | None = Header(None)) -> int:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Invalid authorization header")
    token = authorization[7:]
    try:
        return decode_token(token, "access")
    except (jwt.InvalidTokenError, ValueError):
        raise HTTPException(status_code=401, detail="Invalid or expired token")
