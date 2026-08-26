import pytest
from httpx import ASGITransport, AsyncClient

from main import app


async def _register_and_get_token(client, email):
    resp = await client.post(
        "/auth/register", json={"email": email, "password": "password123"}
    )
    return resp.json()["access_token"]


async def _create_couple(client, token, name="Alice"):
    resp = await client.post(
        "/couples",
        json={"name": name, "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    return resp.json()


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def test_create_prayer_point(client):
    token = await _register_and_get_token(client, "p1@c.com")
    await _create_couple(client, token)
    resp = await client.post(
        "/prayer/points",
        json={"title": "Clarity for move", "note": "Trust the timing"},
        headers=_auth(token),
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["title"] == "Clarity for move"
    assert data["note"] == "Trust the timing"
    assert data["done"] is False
    assert data["author_id"] is not None


async def test_list_and_toggle_prayer_point(client):
    token = await _register_and_get_token(client, "p2@c.com")
    await _create_couple(client, token)
    created = (
        await client.post("/prayer/points", json={"title": "Patience"}, headers=_auth(token))
    ).json()
    resp = await client.get("/prayer/points", headers=_auth(token))
    assert resp.status_code == 200
    assert any(p["id"] == created["id"] for p in resp.json()["points"])

    patched = await client.patch(
        f"/prayer/points/{created['id']}", json={"done": True}, headers=_auth(token)
    )
    assert patched.status_code == 200
    assert patched.json()["done"] is True
    assert patched.json()["done_at"] is not None


async def test_delete_prayer_point(client):
    token = await _register_and_get_token(client, "p3@c.com")
    await _create_couple(client, token)
    created = (
        await client.post("/prayer/points", json={"title": "Finances"}, headers=_auth(token))
    ).json()
    resp = await client.delete(f"/prayer/points/{created['id']}", headers=_auth(token))
    assert resp.status_code == 204
    assert (await client.get("/prayer/points", headers=_auth(token))).json()["points"] == []


async def test_other_couple_cannot_see_prayer_points(client):
    token_a = await _register_and_get_token(client, "pa@c.com")
    await _create_couple(client, token_a)
    created = (
        await client.post("/prayer/points", json={"title": "Private"}, headers=_auth(token_a))
    ).json()
    token_b = await _register_and_get_token(client, "pb@c.com")
    await _create_couple(client, token_b, name="Carol")
    resp = await client.get("/prayer/points", headers=_auth(token_b))
    assert resp.status_code == 200
    assert all(p["id"] != created["id"] for p in resp.json()["points"])
