import asyncio

import pytest

from auth.attempts import AttemptLimiter
from couples import router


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


async def test_invite_codes_cannot_be_guessed_without_end(client, monkeypatch):
    monkeypatch.setattr(router, "join_address_limiter", AttemptLimiter(limit=8))

    async def join(token, code="ZZZZZZ"):
        resp = await client.post(
            "/couples/join",
            json={"invite_code": code, "name": "Bob"},
            headers={"Authorization": f"Bearer {token}"},
        )
        return resp.status_code

    owner = await _register_and_get_token(client, "owner@c.com")
    code = (await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {owner}"},
    )).json()["invite_code"]
    guesser = await _register_and_get_token(client, "guesser@c.com")
    assert [await join(guesser) for _ in range(6)] == [404] * 5 + [429]
    # With another account the address still counts, and a right code is no reset.
    again = await _register_and_get_token(client, "again@c.com")
    assert [await join(again), await join(again, code)] == [404, 200]
    third = await _register_and_get_token(client, "third@c.com")
    assert [await join(third) for _ in range(3)] == [404, 404, 429]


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


PIN = "a" * 64
OTHER_PIN = "b" * 64


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def _create(client, token, name="Alice", **extra):
    return await client.post(
        "/couples",
        json={"name": name, "accent_color": "#adc6ff", "pin_hash": PIN, **extra},
        headers=_auth(token),
    )


async def _join(client, token, code, name="Bob"):
    return await client.post(
        "/couples/join", json={"invite_code": code, "name": name}, headers=_auth(token)
    )


async def test_third_person_cannot_join(client):
    alice, bob, carol = [
        await _register_and_get_token(client, f"third-{n}@c.com") for n in "abc"
    ]
    code = (await _create(client, alice)).json()["invite_code"]
    assert (await _join(client, bob, code)).status_code == 200
    assert (await _join(client, carol, code, "Carol")).status_code == 409


async def test_two_people_joining_at_once_leaves_two_members(client, db):
    tokens = [await _register_and_get_token(client, f"race-{n}@c.com") for n in "abcd"]
    couple = (await _create(client, tokens[0])).json()
    results = await asyncio.gather(*(_join(client, t, couple["invite_code"]) for t in tokens[1:]))
    assert sorted(r.status_code for r in results) == [200, 409, 409]
    members = await db.fetchval(
        "SELECT COUNT(*) FROM couple_members WHERE couple_id = $1", couple["id"]
    )
    assert members == 2


async def test_invite_code_changes_when_a_member_leaves(client):
    alice = await _register_and_get_token(client, "code-a@c.com")
    bob = await _register_and_get_token(client, "code-b@c.com")
    old_code = (await _create(client, alice)).json()["invite_code"]
    await _join(client, bob, old_code)
    await client.delete("/couples/me", headers=_auth(bob))

    assert (await _join(client, bob, old_code)).status_code == 404
    new_code = (await client.get("/couples/me", headers=_auth(alice))).json()["couple"]["invite_code"]
    assert (await _join(client, bob, new_code)).status_code == 200


async def test_cannot_create_a_second_couple(client):
    token = await _register_and_get_token(client, "second@c.com")
    results = await asyncio.gather(_create(client, token), _create(client, token))
    assert sorted(r.status_code for r in results) == [201, 409]


async def test_me_returns_account_ids(client):
    tokens = [
        (await client.post("/auth/register", json={"email": e, "password": "password123"})).json()
        for e in ("ids-a@c.com", "ids-b@c.com")
    ]
    alice, bob = tokens
    code = (await _create(client, alice["access_token"])).json()["invite_code"]
    await _join(client, bob["access_token"], code)
    me = (await client.get("/couples/me", headers=_auth(bob["access_token"]))).json()
    assert me["user"]["id"] == bob["user_id"]
    assert me["partner"]["id"] == alice["user_id"]


async def test_pin_hash_is_never_sent(client):
    alice = await _register_and_get_token(client, "hash-a@c.com")
    bob = await _register_and_get_token(client, "hash-b@c.com")
    created = await _create(client, alice)
    joined = await _join(client, bob, created.json()["invite_code"])
    me = await client.get("/couples/me", headers=_auth(alice))
    for resp in (created, joined, me):
        assert "pin_hash" not in resp.text


async def _verify(client, token, pin_hash):
    return await client.post(
        "/couples/me/pin/verify", json={"pin_hash": pin_hash}, headers=_auth(token)
    )


async def _change_pin(client, token, current, new):
    return await client.put(
        "/couples/me/pin",
        json={"current_pin_hash": current, "new_pin_hash": new},
        headers=_auth(token),
    )


async def test_verify_pin(client):
    token = await _register_and_get_token(client, "pin@c.com")
    await _create(client, token)
    assert (await _verify(client, token, OTHER_PIN)).status_code == 403
    assert (await _verify(client, token, PIN)).status_code == 204


async def test_pin_guesses_are_limited(client):
    token = await _register_and_get_token(client, "pinguess@c.com")
    await _create(client, token)
    for _ in range(5):
        assert (await _verify(client, token, OTHER_PIN)).status_code == 403
    assert (await _verify(client, token, PIN)).status_code == 429
    assert (await _change_pin(client, token, PIN, OTHER_PIN)).status_code == 429


async def test_change_pin(client):
    token = await _register_and_get_token(client, "pinchange@c.com")
    await _create(client, token)
    assert (await _change_pin(client, token, OTHER_PIN, OTHER_PIN)).status_code == 403
    assert (await _change_pin(client, token, PIN, "1234")).status_code == 422
    assert (await _change_pin(client, token, PIN, OTHER_PIN)).status_code == 204
    assert (await _verify(client, token, PIN)).status_code == 403
    assert (await _verify(client, token, OTHER_PIN)).status_code == 204


async def test_couple_keeps_the_time_zone_it_was_created_in(client, db):
    token = await _register_and_get_token(client, "tz@c.com")
    assert (await _create(client, token, timezone="Mars/Base")).status_code == 422
    couple = (await _create(client, token, timezone="America/New_York")).json()
    stored = await db.fetchval("SELECT timezone FROM couples WHERE id = $1", couple["id"])
    assert stored == "America/New_York"
