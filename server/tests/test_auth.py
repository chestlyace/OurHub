import pytest
from fastapi import HTTPException
from httpx import AsyncClient

from auth.attempts import AttemptLimiter


async def test_register_success(client: AsyncClient):
    resp = await client.post(
        "/auth/register", json={"email": "a@b.com", "password": "password123"}
    )
    assert resp.status_code == 201
    data = resp.json()
    assert "access_token" in data
    assert "refresh_token" in data
    assert data["user_id"] > 0


async def test_register_duplicate_email(client: AsyncClient):
    await client.post(
        "/auth/register", json={"email": "dup@b.com", "password": "password123"}
    )
    resp = await client.post(
        "/auth/register", json={"email": "dup@b.com", "password": "password456"}
    )
    assert resp.status_code == 409


async def test_login_success(client: AsyncClient):
    await client.post(
        "/auth/register", json={"email": "login@b.com", "password": "password123"}
    )
    resp = await client.post(
        "/auth/login", json={"email": "login@b.com", "password": "password123"}
    )
    assert resp.status_code == 200
    assert "access_token" in resp.json()


async def test_login_wrong_password(client: AsyncClient):
    await client.post(
        "/auth/register", json={"email": "wrong@b.com", "password": "password123"}
    )
    resp = await client.post(
        "/auth/login", json={"email": "wrong@b.com", "password": "wrongpassword"}
    )
    assert resp.status_code == 401


async def test_login_nonexistent_user(client: AsyncClient):
    resp = await client.post(
        "/auth/login", json={"email": "nope@b.com", "password": "password123"}
    )
    assert resp.status_code == 401


async def test_refresh_token(client: AsyncClient):
    reg = await client.post(
        "/auth/register", json={"email": "ref@b.com", "password": "password123"}
    )
    refresh_token = reg.json()["refresh_token"]
    resp = await client.post("/auth/refresh", json={"refresh_token": refresh_token})
    assert resp.status_code == 200
    assert "access_token" in resp.json()


async def _register(client, email, password="password123"):
    return await client.post("/auth/register", json={"email": email, "password": password})


async def _login(client, email, password="password123"):
    return await client.post("/auth/login", json={"email": email, "password": password})


async def test_refresh_token_cannot_be_used_as_access_token(client: AsyncClient):
    tokens = (await _register(client, "type@b.com")).json()
    resp = await client.get(
        "/couples/me", headers={"Authorization": f"Bearer {tokens['refresh_token']}"}
    )
    assert resp.status_code == 401


async def test_access_token_cannot_be_used_to_refresh(client: AsyncClient):
    tokens = (await _register(client, "type2@b.com")).json()
    resp = await client.post("/auth/refresh", json={"refresh_token": tokens["access_token"]})
    assert resp.status_code == 401


async def test_email_is_not_case_sensitive(client: AsyncClient):
    user_id = (await _register(client, "Mixed.Case@b.com")).json()["user_id"]
    assert (await _register(client, "mixed.case@b.com")).status_code == 409
    resp = await _login(client, "MIXED.CASE@b.com")
    assert resp.status_code == 200
    assert resp.json()["user_id"] == user_id


async def test_old_accounts_differing_only_in_case_keep_their_own_login(client: AsyncClient, db):
    lower = (await _register(client, "twin@b.com")).json()["user_id"]
    other = (await _register(client, "other@b.com")).json()["user_id"]
    await db.execute("UPDATE users SET email = 'Twin@b.com' WHERE id = $1", other)
    assert (await _login(client, "twin@b.com")).json()["user_id"] == lower
    assert (await _login(client, "Twin@b.com")).json()["user_id"] == other


async def test_login_is_blocked_after_repeated_failures(client: AsyncClient):
    await _register(client, "guess@b.com")
    for _ in range(5):
        assert (await _login(client, "guess@b.com", "wrong-password")).status_code == 401
    blocked = await _login(client, "GUESS@b.com")
    assert blocked.status_code == 429
    assert int(blocked.headers["retry-after"]) > 0

    await _register(client, "someone-else@b.com")
    assert (await _login(client, "someone-else@b.com")).status_code == 200


async def test_successful_login_clears_earlier_failures(client: AsyncClient):
    await _register(client, "typo@b.com")
    for _ in range(2):
        for _ in range(4):
            await _login(client, "typo@b.com", "wrong-password")
        assert (await _login(client, "typo@b.com")).status_code == 200


def test_block_ends_after_the_waiting_time():
    now = 0.0
    limiter = AttemptLimiter(limit=2, window=300, clock=lambda: now)
    limiter.attempt("k")
    limiter.attempt("k")
    with pytest.raises(HTTPException):
        limiter.attempt("k")
    now = 301
    limiter.attempt("k")


def test_limiter_forgets_expired_keys():
    now = 0.0
    limiter = AttemptLimiter(limit=2, window=300, clock=lambda: now)
    for i in range(50):
        limiter.attempt(i)
    now = 301
    limiter.attempt("new")
    assert len(limiter) == 1
