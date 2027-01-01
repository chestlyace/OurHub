async def _register_and_get_token(client, email):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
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


def _event_payload(**overrides):
    payload = {
        "title": "Anniversary Dinner",
        "start_at": "2026-10-12T20:00:00Z",
        "end_at": "2026-10-12T22:00:00Z",
        "all_day": False,
        "location": "Osteria Mozza",
        "is_major": True,
        "reminder_lead_minutes": 60,
    }
    payload.update(overrides)
    return {k: v for k, v in payload.items() if v is not None or k not in ("end_at",)}


async def test_create_event(client):
    token = await _register_and_get_token(client, "alice@c.com")
    await _create_couple(client, token)

    resp = await client.post("/calendar", json=_event_payload(), headers=_auth(token))
    assert resp.status_code == 201
    data = resp.json()
    assert data["title"] == "Anniversary Dinner"
    assert data["start_at"] == "2026-10-12T20:00:00Z"
    assert data["location"] == "Osteria Mozza"
    assert data["is_major"] is True
    assert data["reminder_lead_minutes"] == 60
    assert data["google_event_id"] is None


async def test_create_all_day_minimal_event(client):
    token = await _register_and_get_token(client, "min@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/calendar",
        json={"title": "Weekend Getaway", "start_at": "2026-10-17T00:00:00Z", "all_day": True},
        headers=_auth(token),
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["all_day"] is True
    assert data["end_at"] is None
    assert data["location"] is None
    assert data["is_major"] is False
    assert data["reminder_lead_minutes"] is None


async def test_create_event_requires_couple(client):
    token = await _register_and_get_token(client, "lonely@c.com")
    resp = await client.post("/calendar", json=_event_payload(), headers=_auth(token))
    assert resp.status_code == 404


async def test_list_events_ordered_by_start(client):
    token = await _register_and_get_token(client, "ordered@c.com")
    await _create_couple(client, token)

    await client.post(
        "/calendar",
        json={"title": "Later", "start_at": "2026-10-20T10:00:00Z"},
        headers=_auth(token),
    )
    await client.post(
        "/calendar",
        json={"title": "Earlier", "start_at": "2026-10-05T09:00:00Z"},
        headers=_auth(token),
    )

    resp = await client.get("/calendar", headers=_auth(token))
    assert resp.status_code == 200
    events = resp.json()["events"]
    assert [e["title"] for e in events] == ["Earlier", "Later"]
    assert resp.json()["total"] == 2


async def test_list_events_scoped_to_couple(client):
    alice_token = await _register_and_get_token(client, "alice2@c.com")
    bob_token = await _register_and_get_token(client, "bob@c.com")
    alice_couple = await _create_couple(client, alice_token)

    await client.post(
        "/couples/join",
        json={"invite_code": alice_couple["invite_code"], "name": "Bob"},
        headers=_auth(bob_token),
    )
    other_token = await _register_and_get_token(client, "other@c.com")
    await _create_couple(client, other_token, name="Other")

    await client.post(
        "/calendar",
        json={"title": "Alice event", "start_at": "2026-10-12T20:00:00Z"},
        headers=_auth(alice_token),
    )

    resp = await client.get("/calendar", headers=_auth(other_token))
    assert resp.status_code == 200
    assert all(e["title"] != "Alice event" for e in resp.json()["events"])

    shared_resp = await client.get("/calendar", headers=_auth(bob_token))
    titles = [e["title"] for e in shared_resp.json()["events"]]
    assert "Alice event" in titles


async def test_update_event_fields(client):
    token = await _register_and_get_token(client, "upd@c.com")
    await _create_couple(client, token)
    event_id = (await client.post("/calendar", json=_event_payload(), headers=_auth(token))).json()["id"]

    resp = await client.patch(
        f"/calendar/{event_id}",
        json={"title": "Renamed", "is_major": False},
        headers=_auth(token),
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["title"] == "Renamed"
    assert data["is_major"] is False
    assert data["location"] == "Osteria Mozza"

    clear_resp = await client.patch(
        f"/calendar/{event_id}",
        json={"location": None, "reminder_lead_minutes": None},
        headers=_auth(token),
    )
    assert clear_resp.status_code == 200
    assert clear_resp.json()["location"] is None
    assert clear_resp.json()["reminder_lead_minutes"] is None


async def test_update_nonexistent_event(client):
    token = await _register_and_get_token(client, "missing@c.com")
    await _create_couple(client, token)
    resp = await client.patch("/calendar/999", json={"title": "X"}, headers=_auth(token))
    assert resp.status_code == 404


async def test_delete_event(client):
    token = await _register_and_get_token(client, "del@c.com")
    await _create_couple(client, token)
    event_id = (await client.post("/calendar", json=_event_payload(), headers=_auth(token))).json()["id"]

    resp = await client.delete(f"/calendar/{event_id}", headers=_auth(token))
    assert resp.status_code == 204

    list_resp = await client.get("/calendar", headers=_auth(token))
    assert list_resp.json()["total"] == 0

    again = await client.delete(f"/calendar/{event_id}", headers=_auth(token))
    assert again.status_code == 404


async def test_mark_google_exported(client):
    token = await _register_and_get_token(client, "gcal@c.com")
    await _create_couple(client, token)
    event_id = (await client.post("/calendar", json=_event_payload(), headers=_auth(token))).json()["id"]

    resp = await client.post(
        f"/calendar/{event_id}/google-exported",
        json={"google_event_id": "abc123google"},
        headers=_auth(token),
    )
    assert resp.status_code == 200
    assert resp.json()["google_event_id"] == "abc123google"

    list_resp = await client.get("/calendar", headers=_auth(token))
    assert list_resp.json()["events"][0]["google_event_id"] == "abc123google"


async def test_google_export_unknown_event(client):
    token = await _register_and_get_token(client, "gcmiss@c.com")
    await _create_couple(client, token)
    resp = await client.post(
        "/calendar/999/google-exported",
        json={"google_event_id": "xyz"},
        headers=_auth(token),
    )
    assert resp.status_code == 404


async def test_event_must_not_end_before_it_starts(client):
    token = await _register_and_get_token(client, "endfirst@c.com")
    await _create_couple(client, token)
    body = {
        "title": "Dinner",
        "start_at": "2026-06-01T18:00:00Z",
        "end_at": "2026-06-01T17:00:00Z",
    }
    assert (await client.post("/calendar", json=body, headers=_auth(token))).status_code == 422

    body["end_at"] = "2026-06-01T19:00:00Z"
    event = (await client.post("/calendar", json=body, headers=_auth(token))).json()
    url = f"/calendar/{event['id']}"
    for change in ({"end_at": "2026-06-01T17:00:00Z"}, {"start_at": "2026-06-01T20:00:00Z"}):
        assert (await client.patch(url, json=change, headers=_auth(token))).status_code == 422
    moved = {"start_at": "2026-06-02T18:00:00Z", "end_at": "2026-06-02T19:00:00Z"}
    assert (await client.patch(url, json=moved, headers=_auth(token))).status_code == 200
