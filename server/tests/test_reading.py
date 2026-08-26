import datetime as dt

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
