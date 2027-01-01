import datetime as dt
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
    return (
        await client.post(
            "/couples",
            json={"name": name, "accent_color": "#adc6ff", "pin_hash": "abc123"},
            headers={"Authorization": f"Bearer {token}"},
        )
    ).json()


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def test_create_plan_materializes_chapters(client):
    token = await _register_and_get_token(client, "r1@c.com")
    await _create_couple(client, token)
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Psalms",
                "source_type": "bible",
                "total_chapters": 5,
                "start_date": "2026-09-01",
                "end_date": "2026-09-05",
            },
            headers=_auth(token),
        )
    ).json()
    assert plan["total_chapters"] == 5
    assert plan["done_chapters"] == 0
    detail = (
        await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token))
    ).json()
    assert len(detail["chapters"]) == 5
    due_dates = [c["due_date"] for c in detail["chapters"]]
    assert due_dates == ["2026-09-01", "2026-09-02", "2026-09-03", "2026-09-04", "2026-09-05"]


async def test_dual_confirm_chapter_and_progress(client):
    alice = await _register_and_get_token(client, "r2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "r2b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "John",
                "source_type": "bible",
                "total_chapters": 2,
                "start_date": "2026-10-01",
                "end_date": "2026-10-02",
            },
            headers=_auth(alice),
        )
    ).json()
    only_a = await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(alice)
    )
    assert only_a.json()["status"] != "done"
    both = await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(bob)
    )
    assert both.json()["status"] == "done"
    detail = (
        await client.get(f"/reading/plans/{plan['id']}", headers=_auth(alice))
    ).json()
    assert detail["done_chapters"] == 1
    assert detail["progress_pct"] == 50


async def test_reschedule_chapter(client):
    token = await _register_and_get_token(client, "r3@c.com")
    await _create_couple(client, token)
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Romans",
                "source_type": "bible",
                "total_chapters": 3,
                "start_date": "2026-11-01",
                "end_date": "2026-11-03",
            },
            headers=_auth(token),
        )
    ).json()
    resp = await client.post(
        f"/reading/plans/{plan['id']}/chapters/2/reschedule",
        json={"to": "2026-11-10"},
        headers=_auth(token),
    )
    assert resp.status_code == 200
    assert resp.json()["rescheduled"] is True
    detail = (
        await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token))
    ).json()
    ch2 = [c for c in detail["chapters"] if c["chapter_number"] == 2][0]
    assert ch2["effective_due_date"] == "2026-11-10"
    assert ch2["status"] == "rescheduled"


async def test_other_couple_cannot_access_plan(client):
    token_a = await _register_and_get_token(client, "ra@c.com")
    await _create_couple(client, token_a)
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Private",
                "source_type": "book",
                "total_chapters": 1,
                "start_date": "2026-12-01",
                "end_date": "2026-12-01",
            },
            headers=_auth(token_a),
        )
    ).json()
    token_b = await _register_and_get_token(client, "rb@c.com")
    await _create_couple(client, token_b, name="Carol")
    resp = await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token_b))
    assert resp.status_code == 404


async def test_streak_empty(client):
    token = await _register_and_get_token(client, "rs0a@c.com")
    await _create_couple(client, token)
    resp = await client.get("/reading/streak", headers=_auth(token))
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


async def test_streak_after_both_confirm(client):
    alice = await _register_and_get_token(client, "rs1a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "rs1b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Philippians",
                "source_type": "bible",
                "total_chapters": 2,
                "start_date": "2026-09-01",
                "end_date": "2026-09-02",
            },
            headers=_auth(alice),
        )
    ).json()
    await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(alice)
    )
    await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(bob)
    )
    resp = await client.get("/reading/streak", headers=_auth(alice))
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] >= 1
    assert data["longest_streak"] >= 1


async def test_streak_only_one_partner_confirms(client):
    alice = await _register_and_get_token(client, "rs2a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "rs2b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Ephesians",
                "source_type": "bible",
                "total_chapters": 1,
                "start_date": "2026-09-01",
                "end_date": "2026-09-01",
            },
            headers=_auth(alice),
        )
    ).json()
    await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(alice)
    )
    resp = await client.get("/reading/streak", headers=_auth(alice))
    assert resp.status_code == 200
    data = resp.json()
    assert data["current_streak"] == 0
    assert data["longest_streak"] == 0


async def test_streak_calendar_structure(client):
    alice = await _register_and_get_token(client, "rs3a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "rs3b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    resp = await client.get(
        "/reading/streak/calendar",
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
    alice = await _register_and_get_token(client, "rs4a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "rs4b@c.com")
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob),
    )
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Colossians",
                "source_type": "bible",
                "total_chapters": 1,
                "start_date": dt.datetime.now(ZoneInfo("Africa/Lagos")).date().isoformat(),
                "end_date": dt.datetime.now(ZoneInfo("Africa/Lagos")).date().isoformat(),
            },
            headers=_auth(alice),
        )
    ).json()
    await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(alice)
    )
    await client.post(
        f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(bob)
    )
    today = dt.datetime.now(ZoneInfo("Africa/Lagos")).date()
    resp = await client.get(
        "/reading/streak/calendar",
        params={"month": today.month, "year": today.year},
        headers=_auth(alice),
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["total_complete_days"] >= 1
    today_str = today.isoformat()
    day_today = [d for d in data["days"] if d["date"] == today_str][0]
    assert day_today["is_complete"] is True


async def test_set_and_clear_chapter_notes(client):
    token = await _register_and_get_token(client, "rn1@c.com")
    await _create_couple(client, token)
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Genesis",
                "source_type": "bible",
                "total_chapters": 2,
                "start_date": "2026-09-01",
                "end_date": "2026-09-02",
            },
            headers=_auth(token),
        )
    ).json()

    set_resp = await client.put(
        f"/reading/plans/{plan['id']}/chapters/1/notes",
        json={"notes": "We read Gen 1 at sunrise."},
        headers=_auth(token),
    )
    assert set_resp.status_code == 200
    assert set_resp.json()["notes"] == "We read Gen 1 at sunrise."

    detail = (
        await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token))
    ).json()
    ch1 = next(c for c in detail["chapters"] if c["chapter_number"] == 1)
    assert ch1["notes"] == "We read Gen 1 at sunrise."

    cleared = await client.put(
        f"/reading/plans/{plan['id']}/chapters/1/notes",
        json={"notes": None},
        headers=_auth(token),
    )
    assert cleared.status_code == 200
    assert cleared.json()["notes"] is None
    # an empty string clears too
    re_set = await client.put(
        f"/reading/plans/{plan['id']}/chapters/1/notes",
        json={"notes": "  "},
        headers=_auth(token),
    )
    assert re_set.status_code == 200
    assert re_set.json()["notes"] is None
    detail2 = (
        await client.get(f"/reading/plans/{plan['id']}", headers=_auth(token))
    ).json()
    ch1b = next(c for c in detail2["chapters"] if c["chapter_number"] == 1)
    assert ch1b["notes"] is None


async def test_other_couple_cannot_set_chapter_notes(client):
    alice = await _register_and_get_token(client, "rn2a@c.com")
    await _create_couple(client, alice)
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Exodus",
                "source_type": "bible",
                "total_chapters": 1,
                "start_date": "2026-09-01",
                "end_date": "2026-09-01",
            },
            headers=_auth(alice),
        )
    ).json()

    eve = await _register_and_get_token(client, "rn2e@c.com")
    await _create_couple(client, eve, name="Eve")
    resp = await client.put(
        f"/reading/plans/{plan['id']}/chapters/1/notes",
        json={"notes": "intrusion"},
        headers=_auth(eve),
    )
    assert resp.status_code == 404


async def _plan_with_notes(client, email):
    token = await _register_and_get_token(client, email)
    await _create_couple(client, token)
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Mark", "source_type": "bible", "total_chapters": 4,
                "start_date": "2026-06-01", "end_date": "2026-06-04",
            },
            headers=_auth(token),
        )
    ).json()
    await client.put(
        f"/reading/plans/{plan['id']}/chapters/2/notes",
        json={"notes": "Keep me"}, headers=_auth(token),
    )
    return token, plan["id"]


@pytest.mark.parametrize(
    "change", [{"title": "Mark again"}, {"end_date": "2026-06-10"}, {"total_chapters": 6}]
)
async def test_editing_a_plan_keeps_notes(client, change):
    token, plan_id = await _plan_with_notes(client, f"notes-{list(change)[0]}@c.com")
    resp = await client.patch(f"/reading/plans/{plan_id}", json=change, headers=_auth(token))
    assert resp.status_code == 200
    plan = (await client.get(f"/reading/plans/{plan_id}", headers=_auth(token))).json()
    assert plan["chapters"][1]["notes"] == "Keep me"
    assert len(plan["chapters"]) == change.get("total_chapters", 4)
    assert plan["chapters"][-1]["due_date"] == change.get("end_date", "2026-06-04")


async def test_shortening_a_plan_removes_only_the_extra_chapters(client):
    token, plan_id = await _plan_with_notes(client, "shorter@c.com")
    await client.patch(f"/reading/plans/{plan_id}", json={"total_chapters": 2}, headers=_auth(token))
    plan = (await client.get(f"/reading/plans/{plan_id}", headers=_auth(token))).json()
    assert [c["chapter_number"] for c in plan["chapters"]] == [1, 2]
    assert plan["chapters"][1]["notes"] == "Keep me"


async def test_plan_list_and_reminder_show_progress(client):
    alice = await _register_and_get_token(client, "progress-a@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "progress-b@c.com")
    await client.post(
        "/couples/join", json={"invite_code": couple["invite_code"], "name": "Bob"}, headers=_auth(bob)
    )
    plan = (
        await client.post(
            "/reading/plans",
            json={
                "title": "Mark", "source_type": "bible", "total_chapters": 4,
                "start_date": "2026-06-01", "end_date": "2026-06-04",
            },
            headers=_auth(alice),
        )
    ).json()
    for token in (alice, bob):
        await client.post(f"/reading/plans/{plan['id']}/chapters/1/confirm", headers=_auth(token))
    listed = (await client.get("/reading/plans", headers=_auth(alice))).json()["plans"][0]
    toggled = (
        await client.post(
            f"/reading/plans/{plan['id']}/reminder", json={"enabled": True}, headers=_auth(alice)
        )
    ).json()
    for shown in (listed, toggled):
        assert (shown["done_chapters"], shown["progress_pct"]) == (1, 25)


async def test_confirming_keeps_the_note_in_the_response_and_can_be_undone(client):
    token, plan_id = await _plan_with_notes(client, "undo@c.com")
    url = f"/reading/plans/{plan_id}/chapters/2/confirm"
    done = (await client.post(url, headers=_auth(token))).json()
    assert done[f"{done['my_slot']}_done"] is True
    assert done["notes"] == "Keep me"
    undone = await client.delete(url, headers=_auth(token))
    assert undone.status_code == 200
    assert undone.json()["a_done"] is False


async def test_plan_must_not_end_before_it_starts(client):
    token = await _register_and_get_token(client, "backwards@c.com")
    await _create_couple(client, token)
    resp = await client.post(
        "/reading/plans",
        json={
            "title": "Mark", "source_type": "bible", "total_chapters": 4,
            "start_date": "2026-06-04", "end_date": "2026-06-01",
        },
        headers=_auth(token),
    )
    assert resp.status_code == 422
