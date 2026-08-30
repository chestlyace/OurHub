import pytest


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


async def _join_couple(client, token, invite_code, name="Bob"):
    await client.post(
        "/couples/join",
        json={"invite_code": invite_code, "name": name},
        headers={"Authorization": f"Bearer {token}"},
    )


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def test_create_goal_mine(client):
    token = await _register_and_get_token(client, "alice@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/goals",
        json={"title": "Read 12 books", "owner_type": "mine", "period": "yearly"},
        headers=_auth(token),
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["title"] == "Read 12 books"
    assert data["owner_type"] == "mine"
    assert data["period"] == "yearly"
    assert data["deadline"] is None
    assert data["progress_pct"] == 0
    assert data["done_count"] == 0
    assert data["total_count"] == 0


async def test_create_goal_joint_with_deadline(client):
    token = await _register_and_get_token(client, "joint@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/goals",
        json={
            "title": "Save for Paris",
            "owner_type": "joint",
            "period": "monthly",
            "deadline": "2026-10-15",
        },
        headers=_auth(token),
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["owner_type"] == "joint"
    assert data["deadline"] == "2026-10-15"


async def test_create_goal_requires_couple(client):
    token = await _register_and_get_token(client, "lonely@c.com")
    resp = await client.post(
        "/goals",
        json={"title": "No couple", "owner_type": "mine"},
        headers=_auth(token),
    )
    assert resp.status_code == 404


async def test_create_goal_rejects_owner_type_his(client):
    token = await _register_and_get_token(client, "his@c.com")
    await _create_couple(client, token)

    resp = await client.post(
        "/goals",
        json={"title": "Cannot assign to partner", "owner_type": "his"},
        headers=_auth(token),
    )
    assert resp.status_code == 422


async def test_list_goals_shows_mine_his_joint(client):
    alice = await _register_and_get_token(client, "alice2@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "bob2@c.com")
    await _join_couple(client, bob, couple["invite_code"])

    await client.post(
        "/goals",
        json={"title": "Alicia goal", "owner_type": "mine", "period": "weekly"},
        headers=_auth(alice),
    )
    await client.post(
        "/goals",
        json={"title": "Bob goal", "owner_type": "mine", "period": "weekly"},
        headers=_auth(bob),
    )
    await client.post(
        "/goals",
        json={"title": "Our goal", "owner_type": "joint", "period": "monthly"},
        headers=_auth(alice),
    )

    resp = await client.get("/goals", headers=_auth(alice))
    assert resp.status_code == 200
    data = resp.json()
    assert data["total"] == 3
    by_title = {g["title"]: g for g in data["goals"]}
    assert by_title["Alicia goal"]["owner_type"] == "mine"
    assert by_title["Bob goal"]["owner_type"] == "his"
    assert by_title["Our goal"]["owner_type"] == "joint"

    resp_bob = await client.get("/goals", headers=_auth(bob))
    by_title_bob = {g["title"]: g for g in resp_bob.json()["goals"]}
    assert by_title_bob["Alicia goal"]["owner_type"] == "his"
    assert by_title_bob["Bob goal"]["owner_type"] == "mine"


async def test_get_goal_detail_with_tasks_and_progress(client):
    token = await _register_and_get_token(client, "detail@c.com")
    await _create_couple(client, token)

    goal = (
        await client.post(
            "/goals",
            json={"title": "Trip prep", "owner_type": "joint", "period": "monthly"},
            headers=_auth(token),
        )
    ).json()

    for title in ["Book flights", "Reserve hotel"]:
        await client.post(
            f"/goals/{goal['id']}/tasks",
            json={"title": title},
            headers=_auth(token),
        )

    task_id = (
        await client.get(f"/goals/{goal['id']}", headers=_auth(token))
    ).json()["tasks"][0]["id"]
    await client.patch(
        f"/goals/{goal['id']}/tasks/{task_id}",
        json={"done": True},
        headers=_auth(token),
    )

    resp = await client.get(f"/goals/{goal['id']}", headers=_auth(token))
    assert resp.status_code == 200
    data = resp.json()
    assert len(data["tasks"]) == 2
    assert data["total_count"] == 2
    assert data["done_count"] == 1
    assert data["progress_pct"] == 50
    done_flags = {t["title"]: t["done"] for t in data["tasks"]}
    assert done_flags == {"Book flights": True, "Reserve hotel": False}


async def test_progress_is_zero_without_tasks(client):
    token = await _register_and_get_token(client, "notasks@c.com")
    await _create_couple(client, token)

    goal = (
        await client.post(
            "/goals",
            json={"title": "Empty goal", "owner_type": "mine", "period": "weekly"},
            headers=_auth(token),
        )
    ).json()

    resp = await client.get("/goals", headers=_auth(token))
    goal_row = [g for g in resp.json()["goals"] if g["id"] == goal["id"]][0]
    assert goal_row["progress_pct"] == 0
    assert goal_row["done_count"] == 0
    assert goal_row["total_count"] == 0


async def test_update_goal_fields_and_reminder(client):
    token = await _register_and_get_token(client, "update@c.com")
    await _create_couple(client, token)

    goal = (
        await client.post(
            "/goals",
            json={"title": "Old title", "owner_type": "mine", "period": "monthly"},
            headers=_auth(token),
        )
    ).json()

    resp = await client.patch(
        f"/goals/{goal['id']}",
        json={
            "title": "New title",
            "deadline": "2026-12-01",
            "reminder_cadence": "weekly",
            "reminder_hour": 9,
            "reminder_minute": 30,
        },
        headers=_auth(token),
    )
    assert resp.status_code == 200
    data = resp.json()
    assert data["title"] == "New title"
    assert data["deadline"] == "2026-12-01"
    assert data["reminder_cadence"] == "weekly"
    assert data["reminder_hour"] == 9
    assert data["reminder_minute"] == 30

    clear_resp = await client.patch(
        f"/goals/{goal['id']}",
        json={"reminder_cadence": None},
        headers=_auth(token),
    )
    assert clear_resp.status_code == 200
    assert clear_resp.json()["reminder_cadence"] is None


async def test_delete_goal(client):
    token = await _register_and_get_token(client, "delete@c.com")
    await _create_couple(client, token)

    goal = (
        await client.post(
            "/goals",
            json={"title": "Doomed", "owner_type": "mine", "period": "weekly"},
            headers=_auth(token),
        )
    ).json()

    resp = await client.delete(f"/goals/{goal['id']}", headers=_auth(token))
    assert resp.status_code == 204

    resp = await client.get(f"/goals/{goal['id']}", headers=_auth(token))
    assert resp.status_code == 404


async def test_add_update_delete_task(client):
    token = await _register_and_get_token(client, "tasky@c.com")
    await _create_couple(client, token)

    goal = (
        await client.post(
            "/goals",
            json={"title": "Tasked", "owner_type": "mine", "period": "weekly"},
            headers=_auth(token),
        )
    ).json()

    created = await client.post(
        f"/goals/{goal['id']}/tasks",
        json={"title": "Step one"},
        headers=_auth(token),
    )
    assert created.status_code == 201
    task = created.json()
    assert task["title"] == "Step one"
    assert task["done"] is False

    renamed = await client.patch(
        f"/goals/{goal['id']}/tasks/{task['id']}",
        json={"title": "Step one renamed", "done": True},
        headers=_auth(token),
    )
    assert renamed.status_code == 200
    assert renamed.json()["done"] is True

    deleted = await client.delete(
        f"/goals/{goal['id']}/tasks/{task['id']}",
        headers=_auth(token),
    )
    assert deleted.status_code == 204

    detail = (await client.get(f"/goals/{goal['id']}", headers=_auth(token))).json()
    assert detail["tasks"] == []


async def test_partner_can_toggle_shared_goal_task(client):
    alice = await _register_and_get_token(client, "share1@c.com")
    couple = await _create_couple(client, alice)
    bob = await _register_and_get_token(client, "share2@c.com")
    await _join_couple(client, bob, couple["invite_code"])

    goal = (
        await client.post(
            "/goals",
            json={"title": "Shared", "owner_type": "joint", "period": "monthly"},
            headers=_auth(alice),
        )
    ).json()
    task = (
        await client.post(
            f"/goals/{goal['id']}/tasks",
            json={"title": "Joint step"},
            headers=_auth(alice),
        )
    ).json()

    toggled = await client.patch(
        f"/goals/{goal['id']}/tasks/{task['id']}",
        json={"done": True},
        headers=_auth(bob),
    )
    assert toggled.status_code == 200
    assert toggled.json()["done"] is True


async def test_other_couple_cannot_access_goal(client):
    token_a = await _register_and_get_token(client, "ownera@c.com")
    await _create_couple(client, token_a)
    goal = (
        await client.post(
            "/goals",
            json={"title": "Private", "owner_type": "mine", "period": "weekly"},
            headers=_auth(token_a),
        )
    ).json()

    token_b = await _register_and_get_token(client, "otherb@c.com")
    await _create_couple(client, token_b, name="Carol")

    resp = await client.get(f"/goals/{goal['id']}", headers=_auth(token_b))
    assert resp.status_code == 404

    patch = await client.patch(
        f"/goals/{goal['id']}",
        json={"title": "Hacked"},
        headers=_auth(token_b),
    )
    assert patch.status_code == 404
