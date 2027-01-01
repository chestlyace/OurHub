import asyncio
import json
import re

import jwt

import database
from auth import security
from auth.security import create_refresh_token
from config import settings
from tests.people import alone, auth, couple, my_id, register

NO_MATCH = "That email and recovery code don't match."


async def _login(client, email, password="password123"):
    return await client.post("/auth/login", json={"email": email, "password": password})


async def _refresh(client, token):
    return (await client.post("/auth/refresh", json={"refresh_token": token})).status_code


async def _reset(client, email, code, password="a-new-password"):
    return await client.post(
        "/auth/reset", json={"email": email, "recovery_code": code, "new_password": password}
    )


# ---- Recovery code ----
async def test_registering_shows_a_recovery_code_and_keeps_only_its_hash(client, db):
    code = (await register(client, "a@x.com"))["recovery_code"]
    assert re.fullmatch(r"([A-HJ-NP-Z2-9]{4}-){3}[A-HJ-NP-Z2-9]{4}", code)
    stored = await db.fetchval("SELECT recovery_hash FROM users")
    assert stored.startswith("$2") and code.replace("-", "") not in stored


async def test_reset_works_once_however_the_code_is_typed(client):
    person = await register(client, "a@x.com")
    code = person["recovery_code"]
    resp = await _reset(client, "A@x.com", f"  {code.lower().replace('-', ' ')} ")
    assert resp.status_code == 200
    reset = resp.json()
    assert reset["user_id"] == person["user_id"] and reset["recovery_code"] != code
    assert (await _login(client, "a@x.com")).status_code == 401
    assert (await _login(client, "a@x.com", "a-new-password")).status_code == 200
    assert (await _reset(client, "a@x.com", code)).status_code == 400
    assert (await _reset(client, "a@x.com", reset["recovery_code"])).status_code == 200


async def test_reset_signs_other_devices_out_but_not_this_one(client, db):
    person = await register(client, "a@x.com")
    await db.execute(
        "INSERT INTO push_subscriptions (user_id, endpoint, p256dh, auth, timezone) "
        "VALUES ($1, 'e', 'p', 'a', 'UTC')",
        person["user_id"],
    )
    reset = (await _reset(client, "a@x.com", person["recovery_code"])).json()
    assert await _refresh(client, person["refresh_token"]) == 401
    assert await _refresh(client, reset["refresh_token"]) == 200
    assert await db.fetchval("SELECT COUNT(*) FROM push_subscriptions") == 0


async def test_unknown_email_and_wrong_code_get_the_same_answer(client, db):
    await register(client, "a@x.com")
    await register(client, "old@x.com")
    await db.execute("UPDATE users SET recovery_hash = NULL WHERE email = 'old@x.com'")
    answers = [
        await _reset(client, email, "AAAA-AAAA-AAAA-AAAA")
        for email in ("a@x.com", "old@x.com", "nobody@x.com")
    ]
    assert {(r.status_code, r.json()["detail"]) for r in answers} == {(400, NO_MATCH)}


async def test_reset_is_limited_and_lets_a_locked_out_person_in(client):
    person = await register(client, "limited@x.com")
    for _ in range(5):
        await _login(client, "limited@x.com", "wrong")
    assert (await _login(client, "limited@x.com")).status_code == 429
    assert (await _reset(client, "limited@x.com", person["recovery_code"])).status_code == 200
    assert (await _login(client, "limited@x.com", "a-new-password")).status_code == 200
    for _ in range(5):
        assert (await _reset(client, "limited@x.com", "wrong")).status_code == 400
    assert (await _reset(client, "limited@x.com", "wrong")).status_code == 429


async def test_a_code_sent_twice_at_once_works_once(client):
    person = await register(client, "a@x.com")
    answers = await asyncio.gather(
        *(_reset(client, "a@x.com", person["recovery_code"]) for _ in range(3))
    )
    assert sorted(a.status_code for a in answers) == [200, 400, 400]


async def test_short_new_passwords_are_refused(client):
    person = await register(client, "a@x.com")
    assert (await _reset(client, "a@x.com", person["recovery_code"], "short")).status_code == 422
    resp = await client.put(
        "/auth/password",
        json={"current_password": "password123", "new_password": "short"},
        headers=auth(person["access_token"]),
    )
    assert resp.status_code == 422


async def test_new_recovery_code_needs_the_password(client, db):
    alice = await alone(client)
    me = (await client.get("/couples/me", headers=alice)).json()
    assert me["has_recovery_code"] is True
    await db.execute("UPDATE users SET recovery_hash = NULL")
    me = (await client.get("/couples/me", headers=alice)).json()
    assert me["has_recovery_code"] is False

    url = "/auth/recovery-code"
    assert (await client.post(url, json={"password": "wrong"}, headers=alice)).status_code == 403
    assert (await client.post(url, json={"password": "password123"})).status_code == 401
    resp = await client.post(url, json={"password": "password123"}, headers=alice)
    assert resp.status_code == 200 and set(resp.json()) == {"recovery_code"}
    assert (await client.get("/couples/me", headers=alice)).json()["has_recovery_code"] is True
    assert (await _reset(client, "alice@x.com", resp.json()["recovery_code"])).status_code == 200


# ---- Password ----
async def _change(client, headers, current, new="a-new-password"):
    return await client.put(
        "/auth/password", json={"current_password": current, "new_password": new}, headers=headers
    )


async def test_changing_the_password_signs_other_devices_out(client, db):
    person = await register(client, "a@x.com")
    await db.execute(
        "INSERT INTO push_subscriptions (user_id, endpoint, p256dh, auth, timezone) "
        "VALUES ($1, 'e', 'p', 'a', 'UTC')",
        person["user_id"],
    )
    laptop = (await _login(client, "a@x.com")).json()
    headers = auth(person["access_token"])
    assert (await _change(client, headers, "wrong")).status_code == 403
    resp = await _change(client, headers, "password123")
    assert resp.status_code == 200
    assert await db.fetchval("SELECT COUNT(*) FROM push_subscriptions") == 0
    assert await _refresh(client, laptop["refresh_token"]) == 401
    assert await _refresh(client, resp.json()["refresh_token"]) == 200
    later = (await _login(client, "a@x.com", "a-new-password")).json()
    assert await _refresh(client, later["refresh_token"]) == 200


async def test_ended_sessions_are_refused_at_once(client, monkeypatch):
    person = await register(client, "a@x.com")
    await alone(client, "Someone")
    thief = auth((await _login(client, "a@x.com")).json()["access_token"])
    assert (await client.get("/auth/export", headers=thief)).status_code == 200
    changed = (await _change(client, auth(person["access_token"]), "password123")).json()
    here = auth(changed["access_token"])
    for ended, later in ((thief, here), (here, None)):
        for _ in range(2):
            assert (await client.get("/auth/export", headers=ended)).status_code == 401
            if later:
                assert (await client.get("/auth/export", headers=later)).status_code == 200
            # As after a restart.
            monkeypatch.setattr(security, "_ended", {})
            await security.load_ended_sessions(database.pool)
        if later:
            await _reset(client, "a@x.com", changed["recovery_code"])


async def test_a_new_password_replaces_the_recovery_code(client):
    person = await register(client, "a@x.com")
    changed = (await _change(client, auth(person["access_token"]), "password123")).json()
    assert (await _reset(client, "a@x.com", person["recovery_code"])).status_code == 400
    assert (await _reset(client, "a@x.com", changed["recovery_code"])).status_code == 200


async def test_tokens_from_before_this_version_last_until_a_new_password(client):
    person = await register(client, "a@x.com")
    claims = jwt.decode(
        create_refresh_token(person["user_id"]), settings.jwt_secret, algorithms=["HS256"]
    )
    del claims["iat"]
    old = jwt.encode(claims, settings.jwt_secret, algorithm="HS256")
    assert await _refresh(client, old) == 200
    await _change(client, auth(person["access_token"]), "password123")
    assert await _refresh(client, old) == 401


async def test_password_guesses_are_limited_across_endpoints(client):
    alice = await alone(client)
    for _ in range(5):
        assert (await _change(client, alice, "wrong")).status_code == 403
    for method, path in (("PUT", "/auth/password"), ("POST", "/auth/delete"),
                         ("POST", "/auth/recovery-code"), ("PUT", "/couples/me/pin/reset")):
        body = {"password": "password123", "current_password": "password123",
                "new_password": "a-new-password", "new_pin_hash": "b" * 64}
        resp = await client.request(method, path, json=body, headers=alice)
        assert resp.status_code == 429, path


# ---- PIN ----
async def test_the_password_resets_a_forgotten_pin(client):
    alice, ben = await couple(client)

    async def verify(headers, pin):
        resp = await client.post(
            "/couples/me/pin/verify", json={"pin_hash": pin * 64}, headers=headers
        )
        return resp.status_code

    async def reset(password, pin="b" * 64):
        resp = await client.put(
            "/couples/me/pin/reset", json={"password": password, "new_pin_hash": pin}, headers=alice
        )
        return resp.status_code

    for _ in range(5):
        await verify(alice, "c")
    assert await verify(alice, "a") == 429
    assert await reset("wrong") == 403
    assert await reset("password123", "1234") == 422
    assert await reset("password123") == 204
    assert await verify(alice, "b") == 204
    assert await verify(ben, "b") == 204
    assert await verify(ben, "a") == 403


async def test_pin_reset_needs_a_couple(client):
    person = await register(client, "a@x.com")
    resp = await client.put(
        "/couples/me/pin/reset",
        json={"password": "password123", "new_pin_hash": "b" * 64},
        headers=auth(person["access_token"]),
    )
    assert resp.status_code == 404


# ---- Deleting the account ----
async def _delete(client, headers, password="password123"):
    resp = await client.post("/auth/delete", json={"password": password}, headers=headers)
    return resp.status_code


async def test_a_deleted_account_leaves_what_the_couple_shared(client, db):
    alice, ben = await couple(client)
    ben_id = await my_id(client, ben)
    session = (await _login(client, "ben@x.com")).json()
    await client.post("/journal/entries", json={"text": "Hello", "mood": "calm"}, headers=ben)
    await client.post(
        "/calendar", json={"title": "Dinner", "start_at": "2027-01-04T20:00:00Z"}, headers=ben
    )
    await client.put("/questions/today", json={"text": "Mine"}, headers=ben)
    await client.post(
        "/push/subscriptions",
        json={"endpoint": "https://fcm.googleapis.com/x", "p256dh": "k", "auth": "a",
              "timezone": "UTC"},
        headers=ben,
    )
    code = (await client.get("/couples/me", headers=alice)).json()["couple"]["invite_code"]

    assert await _delete(client, ben, "wrong") == 403
    assert (await client.get("/couples/me", headers=ben)).status_code == 200
    assert await _delete(client, ben) == 204

    me = (await client.get("/couples/me", headers=alice)).json()
    assert me["partner"] is None and me["couple"]["invite_code"] != code
    entry = (await client.get("/journal/entries", headers=alice)).json()["entries"][0]
    assert (entry["text"], entry["mood"]) == ("Hello", "calm")
    assert (entry["author_name"], entry["author_favorite_color"]) == ("Deleted user", None)
    events = (await client.get("/calendar", headers=alice)).json()["events"]
    assert [e["title"] for e in events] == ["Dinner"]

    row = await db.fetchrow("SELECT * FROM users WHERE id = $1", ben_id)
    assert row["email"] == f"deleted-{ben_id}@deleted.invalid" and row["recovery_hash"] is None
    for table, owner in (("push_subscriptions", "user_id"), ("daily_answers", "user_id"),
                         ("news", "author_id")):
        assert await db.fetchval(f"SELECT COUNT(*) FROM {table} WHERE {owner} = $1", ben_id) == 0
    assert await _refresh(client, session["refresh_token"]) == 401
    assert (await _login(client, "ben@x.com")).status_code == 401
    assert (await client.get("/couples/me", headers=ben)).status_code == 401

    again = await register(client, "ben@x.com")
    assert again["user_id"] != ben_id


async def test_the_last_one_to_delete_their_account_takes_the_couple_along(client, db):
    alice, ben = await couple(client)
    point = (await client.post("/prayer/points", json={"title": "P"}, headers=alice)).json()["id"]
    for headers in (alice, ben):
        await client.patch(f"/prayer/points/{point}", json={"done": True}, headers=headers)
        await client.put("/questions/today", json={"text": "x"}, headers=headers)
        await client.post("/journal/entries", json={"text": "x"}, headers=headers)
    assert await _delete(client, ben) == 204
    assert await db.fetchval("SELECT COUNT(*) FROM couples") == 1
    assert await _delete(client, alice) == 204
    for table in ("couples", "couple_members", "journal_entries", "prayer_points",
                  "prayer_point_days", "daily_answers", "news"):
        assert await db.fetchval(f"SELECT COUNT(*) FROM {table}") == 0, table


async def test_someone_without_a_couple_can_delete_their_account(client):
    person = await register(client, "a@x.com")
    assert await _delete(client, auth(person["access_token"])) == 204
    await register(client, "a@x.com")


# ---- Export ----
async def test_export_has_everything_shared_and_no_secrets(client, db):
    alice, ben = await couple(client)
    await client.post("/journal/entries", json={"text": "Hello"}, headers=ben)
    gone = (await client.post("/journal/entries", json={"text": "Oops"}, headers=ben)).json()["id"]
    await client.delete(f"/journal/entries/{gone}", headers=ben)
    await client.post(
        "/calendar", json={"title": "Dinner", "start_at": "2027-01-04T20:00:00Z"}, headers=ben
    )
    await client.post("/prayer/points", json={"title": "Health"}, headers=ben)
    sched = (await client.post(
        "/prayer/schedules", json={"title": "Evening", "weekdays": [0], "time": "20:00"},
        headers=ben,
    )).json()["id"]
    await client.post(
        f"/prayer/schedules/{sched}/occurrences/2027-01-04/confirm", headers=alice
    )
    await client.post(
        "/reading/plans",
        json={"title": "Ruth", "source_type": "bible", "total_chapters": 4,
              "start_date": "2027-01-01", "end_date": "2027-01-04"},
        headers=ben,
    )
    ben_id, alice_id = await my_id(client, ben), await my_id(client, alice)
    page = "00000000-0000-4000-8000-000000000001"
    content = [
        {"insert": "Trip 😀\nPack "}, {"insert": {"person": str(ben_id)}},
        {"insert": "\n", "attributes": {"list": "unchecked"}},
        {"insert": "Book"}, {"insert": "\n", "attributes": {"list": "checked"}},
    ]
    await client.post(
        f"/notes/pages/{page}/changes",
        json={"client_id": page, "base": 0, "delta": json.dumps(content), "props": {"title": "T"}},
        headers=alice,
    )
    await client.post(
        "/push/subscriptions",
        json={"endpoint": "https://fcm.googleapis.com/secret-endpoint", "p256dh": "k", "auth": "a",
              "timezone": "UTC"},
        headers=alice,
    )
    await client.put("/questions/today", json={"text": "Ben's secret"}, headers=ben)

    resp = await client.get("/auth/export", headers=alice)
    assert resp.status_code == 200
    assert resp.headers["content-disposition"] == 'attachment; filename="twofold-data.json"'
    data = resp.json()
    assert data["user"]["email"] == "alice@x.com"
    assert {m["name"] for m in data["couple"]["members"]} == {"Alice", "Ben"}
    assert [m["text"] for m in data["messages"]] == ["Hello"]
    assert [e["title"] for e in data["events"]] == ["Dinner"]
    assert [p["title"] for p in data["prayer_points"]] == ["Health"]
    assert data["prayer_schedules"][0]["prayed"] == [{"day": "2027-01-04", "user_ids": [alice_id]}]
    assert len(data["reading_plans"][0]["chapters"]) == 4
    assert data["notes"][0]["text"] == "Trip 😀\n[ ] Pack @Ben\n[x] Book"
    assert data["questions"] == [] and "Ben's secret" not in resp.text

    row = await db.fetchrow(
        "SELECT password_hash, recovery_hash, (SELECT pin_hash FROM couples) AS pin, "
        "(SELECT invite_code FROM couples) AS code FROM users WHERE id = $1", alice_id
    )
    for secret in (*row, "secret-endpoint", "_hash", "ben@x.com"):
        assert secret not in resp.text

    await client.put("/questions/today", json={"text": "Mine"}, headers=alice)
    data = (await client.get("/auth/export", headers=alice)).json()
    assert [(q["my_answer"], q["partner_answer"]) for q in data["questions"]] == [
        ("Mine", "Ben's secret")
    ]


async def test_export_is_only_about_your_own_couple(client):
    alice = await alone(client)
    await client.post("/journal/entries", json={"text": "Private"}, headers=alice)
    other = await alone(client, "Carol")
    assert "Private" not in (await client.get("/auth/export", headers=other)).text
    single = await register(client, "single@x.com")
    data = (await client.get("/auth/export", headers=auth(single["access_token"]))).json()
    assert data["couple"] is None and data["user"]["email"] == "single@x.com"
    assert (await client.get("/auth/export")).status_code == 401


async def test_accounts_from_before_keep_working(client, db):
    from db.migrate import run_migrations

    person = await register(client, "a@x.com")
    await db.execute("ALTER TABLE users DROP COLUMN recovery_hash, DROP COLUMN sessions_from")
    await database.pool.expire_connections()
    await run_migrations(database.pool)
    await run_migrations(database.pool)
    assert (await _login(client, "a@x.com")).status_code == 200
    assert await _refresh(client, person["refresh_token"]) == 200
