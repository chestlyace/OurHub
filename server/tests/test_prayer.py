import asyncio
import datetime as _dt
from zoneinfo import ZoneInfo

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
    assert patched.json()["a_done"] is True
    assert patched.json()["done"] is False  # b_done still unset
    assert patched.json()["days_prayed"] == 1
    assert patched.json()["answered_at"] is None


async def test_delete_prayer_point(client):
    token = await _register_and_get_token(client, "p3@c.com")
    await _create_couple(client, token)
    created = (
        await client.post("/prayer/points", json={"title": "Finances"}, headers=_auth(token))
    ).json()
    resp = await client.delete(f"/prayer/points/{created['id']}", headers=_auth(token))
    assert resp.status_code == 204
    assert (await client.get("/prayer/points", headers=_auth(token))).json()["points"] == []


async def test_create_prayer_point_has_partner_ids(client):
    token = await _register_and_get_token(client, "pp1@c.com")
    await _create_couple(client, token)
    resp = await client.post(
        "/prayer/points",
        json={"title": "Test prayer"},
        headers=_auth(token),
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["a_done"] is False
    assert data["b_done"] is False
    assert data["done"] is False


async def test_prayer_point_per_partner_toggle(client):
    alice = await _register_and_get_token(client, "pp2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "pp2b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )

    # Create point
    resp = await client.post(
        "/prayer/points",
        json={"title": "Toggle test"},
        headers=_auth(alice),
    )
    point_id = resp.json()["id"]

    # User A marks done
    resp = await client.patch(
        f"/prayer/points/{point_id}",
        json={"done": True},
        headers=_auth(alice),
    )
    assert resp.json()["a_done"] is True
    assert resp.json()["b_done"] is False
    assert resp.json()["done"] is False  # not done until both confirm

    # User B marks done
    resp = await client.patch(
        f"/prayer/points/{point_id}",
        json={"done": True},
        headers=_auth(bob),
    )
    assert resp.json()["a_done"] is True
    assert resp.json()["b_done"] is True
    assert resp.json()["done"] is True  # now both done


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


import datetime as dt


async def test_create_schedule_and_generate_occurrences(client):
    token = await _register_and_get_token(client, "s1@c.com")
    await _create_couple(client, token)
    sched = (
        await client.post(
            "/prayer/schedules",
            json={"title": "Morning", "weekdays": [0, 2, 4], "time": "08:00", "grace_minutes": 60},
            headers=_auth(token),
        )
    ).json()
    assert sched["weekdays"] == [0, 2, 4]
    assert sched["time"] == "08:00"
    today = dt.date.today()
    monday = today + dt.timedelta(days=7 - today.weekday())
    occ = (
        await client.get(
            f"/prayer/schedules/{sched['id']}/occurrences",
            params={"from": monday.isoformat(), "to": (monday + dt.timedelta(days=6)).isoformat()},
            headers=_auth(token),
        )
    ).json()
    dates = {o["occurrence_date"] for o in occ["occurrences"]}
    assert dates == {(monday + dt.timedelta(days=n)).isoformat() for n in (0, 2, 4)}
    assert all(o["status"] == "pending" for o in occ["occurrences"])


async def test_toggle_reminder(client):
    token = await _register_and_get_token(client, "s2r@c.com")
    await _create_couple(client, token)
    sched = (
        await client.post(
            "/prayer/schedules",
            json={"title": "Remind", "weekdays": [0], "time": "08:00"},
            headers=_auth(token),
        )
    ).json()
    assert sched["reminder_enabled"] is False
    on = await client.post(
        f"/prayer/schedules/{sched['id']}/reminder",
        json={"enabled": True},
        headers=_auth(token),
    )
    assert on.status_code == 200
    assert on.json()["reminder_enabled"] is True
    # an invalid /prayer/schedules time string must be rejected, not 500
    bad = await client.post(
        "/prayer/schedules",
        json={"title": "Bad", "weekdays": [0], "time": "25:99"},
        headers=_auth(token),
    )
    assert bad.status_code == 422


async def test_dual_confirm_required_and_missed(client):
    alice = await _register_and_get_token(client, "s2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "s2b@c.com")
    await client.post(
        "/couples/join", json={"invite_code": couple["invite_code"], "name": "Bob"}, headers=_auth(bob)
    )
    sched = (
        await client.post(
            "/prayer/schedules", json={"title": "Evening", "weekdays": [0], "time": "20:00"},
            headers=_auth(alice),
        )
    ).json()
    # occurrence for a past Monday well beyond grace
    past = "2020-01-06"  # Monday
    only_alice = await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{past}/confirm", headers=_auth(alice)
    )
    assert only_alice.json()["status"] != "done"
    assert only_alice.json()["a_done"] is True
    bob_conf = await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{past}/confirm", headers=_auth(bob)
    )
    assert bob_conf.json()["status"] == "done"
    # a third occurrence in the past with only one confirm => missed
    past2 = "2020-01-13"
    await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{past2}/confirm", headers=_auth(alice)
    )
    occ = (
        await client.get(
            f"/prayer/schedules/{sched['id']}/occurrences",
            params={"from": "2020-01-13", "to": "2020-01-13"}, headers=_auth(alice),
        )
    ).json()
    assert occ["occurrences"][0]["status"] == "missed"


async def test_reschedule_moves_effective_due(client):
    token = await _register_and_get_token(client, "s3@c.com")
    await _create_couple(client, token)
    sched = (
        await client.post(
            "/prayer/schedules", json={"title": "Noon", "weekdays": [1], "time": "12:00"},
            headers=_auth(token),
        )
    ).json()
    resp = await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/2026-09-08/reschedule",
        json={"to": "2026-09-09T12:00:00+00:00"},
        headers=_auth(token),
    )
    assert resp.status_code == 200
    assert resp.json()["rescheduled"] is True
    assert resp.json()["status"] == "rescheduled"
    occ = (
        await client.get(
            f"/prayer/schedules/{sched['id']}/occurrences",
            params={"from": "2026-09-08", "to": "2026-09-09"}, headers=_auth(token),
        )
    ).json()
    by_date = {o["occurrence_date"]: o for o in occ["occurrences"]}
    assert by_date["2026-09-08"]["effective_due_at"] == "2026-09-09T12:00:00+00:00"


async def test_streak_empty(client):
    token = await _register_and_get_token(client, "ps0a@c.com")
    await _create_couple(client, token)
    resp = await client.get("/prayer/streak", headers=_auth(token))
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


async def test_streak_after_both_confirm(client):
    alice = await _register_and_get_token(client, "ps1a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "ps1b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    sched = (
        await client.post(
            "/prayer/schedules",
            json={"title": "Morning", "weekdays": [0, 1, 2, 3, 4], "time": "07:00"},
            headers=_auth(alice),
        )
    ).json()
    today = _dt.datetime.now(ZoneInfo("Africa/Lagos")).date().isoformat()
    await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{today}/confirm",
        headers=_auth(alice),
    )
    await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{today}/confirm",
        headers=_auth(bob),
    )
    resp = await client.get("/prayer/streak", headers=_auth(alice))
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] >= 1
    assert data["longest_streak"] >= 1


async def test_streak_only_one_partner_confirms(client):
    alice = await _register_and_get_token(client, "ps2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "ps2b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    sched = (
        await client.post(
            "/prayer/schedules",
            json={"title": "Evening", "weekdays": [0], "time": "20:00"},
            headers=_auth(alice),
        )
    ).json()
    past_date = "2020-01-06"
    await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{past_date}/confirm",
        headers=_auth(alice),
    )
    resp = await client.get("/prayer/streak", headers=_auth(alice))
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


async def test_streak_calendar_structure(client):
    alice = await _register_and_get_token(client, "ps3a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "ps3b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    resp = await client.get(
        "/prayer/streak/calendar",
        params={"month": 9, "year": 2026},
        headers=_auth(alice),
    )
    assert resp.status_code == 200
    data = resp.json()
    assert "days" in data
    assert "current_streak" in data
    assert "longest_streak" in data
    assert "total_complete_days" in data
    assert "partners" in data
    assert len(data["days"]) == 30
    assert data["days"][0]["date"] == "2026-09-01"
    assert data["days"][-1]["date"] == "2026-09-30"
    assert len(data["partners"]) == 2


async def test_streak_calendar_with_confirms(client):
    alice = await _register_and_get_token(client, "ps4a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "ps4b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    sched = (
        await client.post(
            "/prayer/schedules",
            json={"title": "Prayer", "weekdays": [2], "time": "09:00"},
            headers=_auth(alice),
        )
    ).json()
    past_date = "2020-01-08"
    await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{past_date}/confirm",
        headers=_auth(alice),
    )
    await client.post(
        f"/prayer/schedules/{sched['id']}/occurrences/{past_date}/confirm",
        headers=_auth(bob),
    )
    resp = await client.get(
        "/prayer/streak/calendar",
        params={"month": 1, "year": 2020},
        headers=_auth(alice),
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["total_complete_days"] >= 1
    day_8 = [d for d in data["days"] if d["date"] == "2020-01-08"][0]
    assert day_8["is_complete"] is True


async def _schedule(client, email, timezone="Africa/Lagos", **fields):
    token = await _register_and_get_token(client, email)
    await client.post(
        "/couples",
        json={"name": "A", "accent_color": "#adc6ff", "pin_hash": "x", "timezone": timezone},
        headers=_auth(token),
    )
    body = {"title": "Pray", "weekdays": [0, 1, 2, 3, 4, 5, 6], "time": "08:00", **fields}
    resp = await client.post("/prayer/schedules", json=body, headers=_auth(token))
    return token, resp


async def test_prayer_is_due_in_the_couples_time_zone(client):
    token, sched = await _schedule(client, "zone@c.com", timezone="America/New_York")
    base = f"/prayer/schedules/{sched.json()['id']}/occurrences"
    # New York is UTC-5 in January and UTC-4 in July; the default grace is one hour.
    for day, due in (
        ("2026-01-05", "2026-01-05T14:00:00+00:00"),
        ("2026-07-06", "2026-07-06T13:00:00+00:00"),
    ):
        confirmed = (await client.post(f"{base}/{day}/confirm", headers=_auth(token))).json()
        listed = (
            await client.get(base, params={"from": day, "to": day}, headers=_auth(token))
        ).json()["occurrences"][0]
        assert listed["due_at"] == confirmed["due_at"] == due


async def test_prayer_tick_can_be_undone(client):
    token, sched = await _schedule(client, "untick@c.com")
    url = f"/prayer/schedules/{sched.json()['id']}/occurrences/2026-01-05/confirm"
    done = (await client.post(url, headers=_auth(token))).json()
    assert done[f"{done['my_slot']}_done"] is True
    undone = await client.delete(url, headers=_auth(token))
    assert undone.status_code == 200
    assert undone.json()["a_done"] is False


async def test_delete_schedule(client):
    token, sched = await _schedule(client, "delsched@c.com")
    url = f"/prayer/schedules/{sched.json()['id']}"
    other, _ = await _schedule(client, "delsched-other@c.com")
    assert (await client.delete(url, headers=_auth(other))).status_code == 404
    assert (await client.delete(url, headers=_auth(token))).status_code == 204
    listed = (await client.get("/prayer/schedules", headers=_auth(token))).json()["schedules"]
    assert listed == []


@pytest.mark.parametrize("weekdays", [[7], [-1], []])
async def test_impossible_weekdays_are_rejected(client, weekdays):
    _, resp = await _schedule(client, f"wd{len(weekdays)}{sum(weekdays)}@c.com", weekdays=weekdays)
    assert resp.status_code == 422


async def test_bad_occurrence_dates_are_rejected(client):
    token, sched = await _schedule(client, "baddate@c.com")
    base = f"/prayer/schedules/{sched.json()['id']}/occurrences"
    for params in (
        {"from": "not-a-date"},
        {"from": "2026-01-01", "to": "2626-01-01"},
        {"from": "2026-01-01", "to": "2028-01-01"},
        {"from": "9999-12-31"},
    ):
        resp = await client.get(base, params=params, headers=_auth(token))
        assert resp.status_code == 422, params
    resp = await client.post(f"{base}/2026-02-30/confirm", headers=_auth(token))
    assert resp.status_code == 422


async def test_both_partners_can_tick_at_the_same_moment(client):
    alice, sched = await _schedule(client, "same-a@c.com")
    code = (await client.get("/couples/me", headers=_auth(alice))).json()["couple"]["invite_code"]
    bob = await _register_and_get_token(client, "same-b@c.com")
    await client.post("/couples/join", json={"invite_code": code, "name": "B"}, headers=_auth(bob))
    url = f"/prayer/schedules/{sched.json()['id']}/occurrences/2026-01-05/confirm"
    results = await asyncio.gather(*(client.post(url, headers=_auth(t)) for t in (alice, bob)))
    assert [r.status_code for r in results] == [200, 200]
    assert "done" in [r.json()["status"] for r in results]
