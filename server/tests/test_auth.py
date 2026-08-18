from httpx import AsyncClient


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
