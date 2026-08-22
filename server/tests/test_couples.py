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


async def test_update_profile_and_reflect_in_me(client):
    token = await _register_and_get_token(client, "profile@c.com")
    await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )

    resp = await client.patch(
        "/couples/me/profile",
        json={"name": "Alicia", "favorite_color": "#ff8a80"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200

    me = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert me.status_code == 200
    data = me.json()
    assert data["user"]["name"] == "Alicia"
    assert data["user"]["favorite_color"] == "#ff8a80"


async def test_get_mine_partner_payload(client):
    token1 = await _register_and_get_token(client, "owner2@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "partner2@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    me1 = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token1}"},
    )
    data1 = me1.json()
    assert data1["partner"] is not None
    assert data1["partner"]["name"] == "Bob"
    assert data1["partner"]["role"] == "partner"

    me2 = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token2}"},
    )
    data2 = me2.json()
    assert data2["partner"] is not None
    assert data2["partner"]["name"] == "Alice"
    assert data2["partner"]["role"] == "owner"


async def test_get_mine_no_partner(client):
    token = await _register_and_get_token(client, "lonely2@c.com")
    await client.post(
        "/couples",
        json={"name": "Solo", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    me = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    data = me.json()
    assert data["partner"] is None


async def test_update_couple_accent_color(client):
    token = await _register_and_get_token(client, "couple@c.com")
    await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )

    resp = await client.patch(
        "/couples/me/couple",
        json={"accent_color": "#b9f6ca"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200

    me = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert me.status_code == 200
    data = me.json()
    assert data["couple"]["accent_color"] == "#b9f6ca"


async def test_leave_couple(client):
    token1 = await _register_and_get_token(client, "leaver@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "partner3@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    resp = await client.delete(
        "/couples/me",
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert resp.status_code == 204

    me = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert me.status_code == 404

    me2 = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert me2.status_code == 200


async def test_leave_couple_last_member_deletes_couple(client):
    token = await _register_and_get_token(client, "solo2@c.com")
    await client.post(
        "/couples",
        json={"name": "Solo", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )

    resp = await client.delete(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 204

    me = await client.get(
        "/couples/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert me.status_code == 404


async def test_leave_couple_then_join_another(client):
    token1 = await _register_and_get_token(client, "creator@c.com")
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    invite_code1 = resp.json()["invite_code"]

    token2 = await _register_and_get_token(client, "switcher@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code1, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    await client.delete(
        "/couples/me",
        headers={"Authorization": f"Bearer {token2}"},
    )

    token3 = await _register_and_get_token(client, "creator2@c.com")
    resp2 = await client.post(
        "/couples",
        json={"name": "Carol", "accent_color": "#ff8a80", "pin_hash": "def456"},
        headers={"Authorization": f"Bearer {token3}"},
    )
    invite_code2 = resp2.json()["invite_code"]

    resp3 = await client.post(
        "/couples/join",
        json={"invite_code": invite_code2, "name": "Bob"},
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp3.status_code == 200
