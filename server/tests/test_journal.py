import pytest


async def _register_and_get_token(client, email="test@c.com"):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
    return resp.json()["access_token"]


async def _create_couple(client, token):
    resp = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers={"Authorization": f"Bearer {token}"},
    )
    return resp.json()


async def _join_couple(client, token, invite_code):
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": "Bob"},
        headers={"Authorization": f"Bearer {token}"},
    )


async def test_create_entry(client):
    token = await _register_and_get_token(client, "author@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/journal/entries",
        json={"text": "Hello journal", "mood": "happy"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["text"] == "Hello journal"
    assert data["mood"] == "happy"
    assert data["author_name"] == "Alice"
    assert data["author_id"] is not None


async def test_create_entry_requires_couple(client):
    token = await _register_and_get_token(client, "lonely@c.com")
    resp = await client.post(
        "/journal/entries",
        json={"text": "No couple"},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


async def test_list_entries(client):
    token = await _register_and_get_token(client, "list@c.com")
    await _create_couple(client, token)

    await client.post(
        "/journal/entries",
        json={"text": "Entry 1"},
        headers={"Authorization": f"Bearer {token}"},
    )
    await client.post(
        "/journal/entries",
        json={"text": "Entry 2"},
        headers={"Authorization": f"Bearer {token}"},
    )

    resp = await client.get(
        "/journal/entries",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["total"] == 2
    assert len(data["entries"]) == 2
    assert data["page"] == 1
    assert data["has_more"] is False
    assert data["entries"][0]["text"] == "Entry 2"


async def test_list_entries_pagination(client):
    token = await _register_and_get_token(client, "page@c.com")
    await _create_couple(client, token)

    for i in range(5):
        await client.post(
            "/journal/entries",
            json={"text": f"Entry {i}"},
            headers={"Authorization": f"Bearer {token}"},
        )

    resp = await client.get(
        "/journal/entries?per_page=2&page=1",
        headers={"Authorization": f"Bearer {token}"},
    )
    data = resp.json()
    assert len(data["entries"]) == 2
    assert data["total"] == 5
    assert data["has_more"] is True


async def test_list_entries_date_filters(client):
    token = await _register_and_get_token(client, "dates@c.com")
    await _create_couple(client, token)

    await client.post(
        "/journal/entries",
        json={"text": "Old entry"},
        headers={"Authorization": f"Bearer {token}"},
    )

    resp = await client.get(
        "/journal/entries?from=2099-01-01T00:00:00Z",
        headers={"Authorization": f"Bearer {token}"},
    )
    data = resp.json()
    assert data["total"] == 0


async def test_get_entry(client):
    token = await _register_and_get_token(client, "get@c.com")
    await _create_couple(client, token)

    create_resp = await client.post(
        "/journal/entries",
        json={"text": "Get me"},
        headers={"Authorization": f"Bearer {token}"},
    )
    entry_id = create_resp.json()["id"]

    resp = await client.get(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    assert resp.json()["text"] == "Get me"


async def test_get_entry_not_found(client):
    token = await _register_and_get_token(client, "notfound@c.com")
    await _create_couple(client, token)

    resp = await client.get(
        "/journal/entries/99999",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


async def test_get_entry_wrong_couple(client):
    token1 = await _register_and_get_token(client, "couple1@c.com")
    couple1 = await _create_couple(client, token1)

    create_resp = await client.post(
        "/journal/entries",
        json={"text": "Private entry"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    entry_id = create_resp.json()["id"]

    token2 = await _register_and_get_token(client, "couple2@c.com")
    await _create_couple(client, token2)

    resp = await client.get(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp.status_code == 404


async def test_delete_own_entry(client):
    token = await _register_and_get_token(client, "deleter@c.com")
    await _create_couple(client, token)

    create_resp = await client.post(
        "/journal/entries",
        json={"text": "Delete me"},
        headers={"Authorization": f"Bearer {token}"},
    )
    entry_id = create_resp.json()["id"]

    resp = await client.delete(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 204

    get_resp = await client.get(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert get_resp.status_code == 404


async def test_delete_other_users_entry_forbidden(client):
    token1 = await _register_and_get_token(client, "owner@c.com")
    couple = await _create_couple(client, token1)

    create_resp = await client.post(
        "/journal/entries",
        json={"text": "My entry"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    entry_id = create_resp.json()["id"]

    token2 = await _register_and_get_token(client, "partner@c.com")
    await _join_couple(client, token2, couple["invite_code"])

    resp = await client.delete(
        f"/journal/entries/{entry_id}",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp.status_code == 403


async def test_journal_requires_auth(client):
    resp = await client.get("/journal/entries")
    assert resp.status_code == 401


async def test_create_entry_with_media(client):
    token = await _register_and_get_token(client, "media@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/journal/entries",
        json={
            "text": "Photo entry",
            "mood": "excited",
            "voice_url": "https://example.com/voice.mp3",
            "image_urls": ["https://example.com/img1.jpg", "https://example.com/img2.jpg"],
        },
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["voice_url"] == "https://example.com/voice.mp3"
    assert len(data["image_urls"]) == 2


async def test_partner_can_read_entries(client):
    token1 = await _register_and_get_token(client, "writer@c.com")
    couple = await _create_couple(client, token1)

    await client.post(
        "/journal/entries",
        json={"text": "Shared journal"},
        headers={"Authorization": f"Bearer {token1}"},
    )

    token2 = await _register_and_get_token(client, "reader@c.com")
    await _join_couple(client, token2, couple["invite_code"])

    resp = await client.get(
        "/journal/entries",
        headers={"Authorization": f"Bearer {token2}"},
    )
    assert resp.status_code == 200
    assert resp.json()["total"] == 1
    assert resp.json()["entries"][0]["text"] == "Shared journal"


async def test_streak_no_entries(client):
    token1 = await _register_and_get_token(client, "streak0a@c.com")
    couple = await _create_couple(client, token1)
    token2 = await _register_and_get_token(client, "streak0b@c.com")
    await _join_couple(client, token2, couple["invite_code"])

    resp = await client.get(
        "/journal/streak",
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


async def test_streak_both_partners_post_today(client):
    token1 = await _register_and_get_token(client, "streak1a@c.com")
    couple = await _create_couple(client, token1)
    token2 = await _register_and_get_token(client, "streak1b@c.com")
    await _join_couple(client, token2, couple["invite_code"])

    # Both post today
    await client.post(
        "/journal/entries",
        json={"text": "Alice today"},
        headers={"Authorization": f"Bearer {token1}"},
    )
    await client.post(
        "/journal/entries",
        json={"text": "Bob today"},
        headers={"Authorization": f"Bearer {token2}"},
    )

    resp = await client.get(
        "/journal/streak",
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] >= 1
    assert data["longest_streak"] >= 1


async def test_media_sign(client):
    token = await _register_and_get_token(client, "media_sign@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/journal/media/sign",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert "cloud_name" in data
    assert "upload_preset" in data
    assert isinstance(data["cloud_name"], str)
    assert isinstance(data["upload_preset"], str)


async def test_media_sign_requires_couple(client):
    token = await _register_and_get_token(client, "signlonely@c.com")
    resp = await client.post(
        "/journal/media/sign",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert resp.status_code == 404


async def test_media_sign_requires_auth(client):
    resp = await client.post("/journal/media/sign")
    assert resp.status_code == 401


async def test_streak_only_one_partner(client):
    token1 = await _register_and_get_token(client, "streak2a@c.com")
    couple = await _create_couple(client, token1)
    token2 = await _register_and_get_token(client, "streak2b@c.com")
    await _join_couple(client, token2, couple["invite_code"])

    # Only one partner posts
    await client.post(
        "/journal/entries",
        json={"text": "Only Alice"},
        headers={"Authorization": f"Bearer {token1}"},
    )

    resp = await client.get(
        "/journal/streak",
        headers={"Authorization": f"Bearer {token1}"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def test_entries_of_a_partner_who_left_keep_their_name(client):
    alice = await _register_and_get_token(client, "left-a@c.com")
    code = (await _create_couple(client, alice))["invite_code"]
    bob = await _register_and_get_token(client, "left-b@c.com")
    await client.post(
        "/couples/join", json={"invite_code": code, "name": "Bob"}, headers=_auth(bob)
    )
    await client.patch(
        "/couples/me/profile", json={"name": "Bobby", "favorite_color": "#112233"}, headers=_auth(bob)
    )
    entry = (await client.post("/journal/entries", json={"text": "Hi"}, headers=_auth(bob))).json()
    await client.delete("/couples/me", headers=_auth(bob))
    # In a new couple under another name, the old entry is unaffected.
    await client.post(
        "/couples",
        json={"name": "Robert", "accent_color": "#adc6ff", "pin_hash": "x"}, headers=_auth(bob),
    )

    listed = (await client.get("/journal/entries", headers=_auth(alice))).json()
    single = (await client.get(f"/journal/entries/{entry['id']}", headers=_auth(alice))).json()
    assert listed["total"] == len(listed["entries"]) == 1
    for shown in (listed["entries"][0], single):
        assert shown["author_name"] == "Bobby"
        assert shown["author_favorite_color"] == "#112233"


async def test_bad_date_filter_is_rejected(client):
    token = await _register_and_get_token(client, "badfilter@c.com")
    await _create_couple(client, token)
    resp = await client.get("/journal/entries", params={"from": "nope"}, headers=_auth(token))
    assert resp.status_code == 422
