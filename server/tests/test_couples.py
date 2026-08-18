import pytest


async def _register_and_get_token(client, email="test@c.com"):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
    return resp.json()["access_token"]


async def test_create_couple(client):
    token = await _register_and_get_token(client)
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["accent_color"] == "#adc6ff"
    assert len(data["invite_code"]) == 6


async def test_join_couple(client):
    token1 = await _register_and_get_token(client, "owner@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "partner@c.com")
    resp = await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp.status_code == 200


async def test_join_bad_invite_code(client):
    token = await _register_and_get_token(client)
    resp = await client.post(
        "/couples/join",
        json={"invite_code": "ZZZZZZ", "name": "Bob"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


async def test_join_already_in_couple(client):
    token1 = await _register_and_get_token(client, "o1@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "p1@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    token3 = await _register_and_get_token(client, "o2@c.com")
    resp2 = await client.post(
        "/couples",
        json={"name": "Carol", "accent_color": "#ff8a80", "pin_hash": "def"},
        headers={"Authorization": f"Bearer {token3}"},
    )
    invite_code2 = resp2.json()["invite_code"]

    resp3 = await client.post(
        "/couples/join",
        json={"invite_code": invite_code2, "name": "Bob Again"},
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp3.status_code == 409


async def test_get_mine(client):
    token = await _register_and_get_token(client, "mine@c.com")
    await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc"},
        headers={"Authorization": f"Bearer {token}"},
    )
    resp = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["couple"]["accent_color"] == "#adc6ff"
    assert data["user"]["name"] == "Alice"
    assert data["user"]["role"] == "owner"


async def test_get_mine_not_in_couple(client):
    token = await _register_and_get_token(client, "lonely@c.com")
    resp = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


async def test_couples_require_auth(client):
    resp = await client.post(
        "/couples",
        json={"name": "NoAuth", "accent_color": "#adc6ff", "pin_hash": "abc"},
    )
    assert resp.status_code == 401
