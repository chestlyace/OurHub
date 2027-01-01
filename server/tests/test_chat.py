import asyncio
from uuid import uuid4

import pytest

import database
from db.migrate import run_migrations


async def _register(client, name):
    resp = await client.post(
        "/auth/register", json={"email": f"{name}@chat.com", "password": "password123"}
    )
    return {"Authorization": f"Bearer {resp.json()['access_token']}"}


async def _couple(client, a="alice", b="bob"):
    alice, bob = await _register(client, a), await _register(client, b)
    couple = await client.post(
        "/couples", json={"name": a, "accent_color": "#adc6ff", "pin_hash": "x"}, headers=alice
    )
    await client.post(
        "/couples/join",
        json={"invite_code": couple.json()["invite_code"], "name": b},
        headers=bob,
    )
    return alice, bob


async def _send(client, headers, text="Hi", **body):
    resp = await client.post("/journal/entries", json={"text": text, **body}, headers=headers)
    assert resp.status_code == 201, resp.text
    return resp.json()


async def _sync(client, headers, after=0, limit=200):
    resp = await client.get(
        "/journal/sync", params={"after": after, "limit": limit}, headers=headers
    )
    assert resp.status_code == 200, resp.text
    return resp.json()


# ---- Sending and catching up ----
async def test_sending_twice_stores_one_message(client):
    alice, bob = await _couple(client)
    client_id = str(uuid4())
    first = await _send(client, alice, "Once", client_id=client_id)
    again = await _send(client, alice, "Once", client_id=client_id)
    assert again == first
    assert first["client_id"] == client_id
    assert len((await _sync(client, bob))["entries"]) == 1


async def test_same_message_sent_in_parallel_is_stored_once(client):
    alice, _ = await _couple(client)
    client_id = str(uuid4())
    sent = await asyncio.gather(*(_send(client, alice, client_id=client_id) for _ in range(8)))
    assert len({e["id"] for e in sent}) == 1


async def test_parallel_messages_are_numbered_without_gaps_in_id_order(client):
    alice, bob = await _couple(client)
    await asyncio.gather(*(_send(client, h, f"{i}") for i in range(10) for h in (alice, bob)))
    entries = (await _sync(client, alice))["entries"]
    assert [e["rev"] for e in entries] == list(range(1, 21))
    assert [e["id"] for e in entries] == sorted(e["id"] for e in entries)


async def test_a_reader_that_keeps_syncing_misses_nothing(client):
    alice, bob = await _couple(client)
    seen, after, done = set(), 0, False

    async def read():
        nonlocal after
        while True:
            last_round = done
            page = await _sync(client, bob, after, limit=3)
            seen.update(e["id"] for e in page["entries"])
            after = page["rev"]
            if last_round and not page["entries"]:
                return

    reader = asyncio.create_task(read())
    sent = await asyncio.gather(*(_send(client, alice, f"{i}") for i in range(30)))
    done = True
    await asyncio.wait_for(reader, 20)
    assert seen == {e["id"] for e in sent}


async def test_sync_pages_and_returns_changes_after_a_number(client):
    alice, bob = await _couple(client)
    sent = [await _send(client, alice, f"{i}") for i in range(5)]
    first = await _sync(client, bob, limit=2)
    assert [e["id"] for e in first["entries"]] == [sent[0]["id"], sent[1]["id"]]
    assert first["has_more"] is True
    rest = await _sync(client, bob, first["rev"])
    assert [e["id"] for e in rest["entries"]] == [e["id"] for e in sent[2:]]
    assert rest["has_more"] is False
    caught_up = await _sync(client, bob, rest["rev"])
    assert caught_up["entries"] == [] and caught_up["rev"] == rest["rev"]


async def test_history_pages_backwards_from_the_newest(client):
    alice, _ = await _couple(client)
    ids = [(await _send(client, alice, f"{i}"))["id"] for i in range(5)]
    page = (await client.get("/journal/entries?limit=2", headers=alice)).json()
    assert [e["id"] for e in page["entries"]] == [ids[4], ids[3]]
    assert page["has_more"] is True and page["rev"] == 5
    page = (
        await client.get(f"/journal/entries?limit=3&before={ids[3]}", headers=alice)
    ).json()
    assert [e["id"] for e in page["entries"]] == [ids[2], ids[1], ids[0]]
    assert page["has_more"] is False


@pytest.mark.parametrize(
    "body",
    [
        {"text": "x" * 20_001},
        {"text": "  "},
        {},
        {"text": "Hi", "image_urls": ["https://example.com/a.jpg"]},
        {"text": "Hi", "image_urls": [f"twofold/999999/{'a' * 32}"]},
        {"text": "Hi", "voice_url": "https://example.com/a.m4a"},
        {"text": "Hi", "reply_to_id": 999_999},
        {"text": "Hi", "client_id": "nope"},
    ],
)
async def test_bad_messages_are_refused(client, body):
    alice, _ = await _couple(client)
    resp = await client.post("/journal/entries", json=body, headers=alice)
    assert resp.status_code == 422


async def test_a_mood_alone_is_a_message(client):
    alice, _ = await _couple(client)
    assert (await _send(client, alice, "", mood="happy"))["mood"] == "happy"


# ---- Deleting, editing, reacting ----
async def test_deleting_leaves_a_marker_and_keeps_the_streak(client, db):
    alice, bob = await _couple(client)
    entry = await _send(client, alice, "Oops", mood="calm")
    await _send(client, bob, "Morning")
    before = await _sync(client, bob)
    await client.put(
        f"/journal/entries/{entry['id']}/reaction", json={"emoji": "❤️"}, headers=bob
    )
    for _ in range(2):  # A retry after a lost answer is fine.
        resp = await client.delete(f"/journal/entries/{entry['id']}", headers=alice)
        assert resp.status_code == 204

    [marker] = (await _sync(client, bob, before["rev"]))["entries"]
    assert marker["id"] == entry["id"] and marker["deleted"] is True
    assert marker["text"] == "" and marker["mood"] is None and marker["reactions"] == []
    assert await db.fetchval("SELECT text FROM journal_entries WHERE id = $1", entry["id"]) == ""
    listed = (await client.get("/journal/entries", headers=bob)).json()["entries"]
    assert entry["id"] not in [e["id"] for e in listed]
    streak = (await client.get("/journal/streak", headers=alice)).json()
    assert streak["current_streak"] == 1


async def test_editing(client):
    alice, bob = await _couple(client)
    entry = await _send(client, alice, "Helo")
    url = f"/journal/entries/{entry['id']}"
    assert (await client.patch(url, json={"text": "x"}, headers=bob)).status_code == 403
    assert (await client.patch(url, json={"text": " "}, headers=alice)).status_code == 422
    edited = (await client.patch(url, json={"text": "Hello"}, headers=alice)).json()
    assert edited["text"] == "Hello" and edited["edited_at"] and edited["rev"] == 2
    assert edited["created_at"] == entry["created_at"]
    [seen] = (await _sync(client, bob, entry["rev"]))["entries"]
    assert seen == edited
    await client.delete(url, headers=alice)
    assert (await client.patch(url, json={"text": "Back"}, headers=alice)).status_code == 404


async def test_reacting_replaces_and_removes_your_own(client):
    alice, bob = await _couple(client)
    entry = await _send(client, alice)
    url = f"/journal/entries/{entry['id']}/reaction"
    await client.put(url, json={"emoji": "😂"}, headers=alice)
    await client.put(url, json={"emoji": "👍"}, headers=bob)
    both = (await client.put(url, json={"emoji": "❤️"}, headers=bob)).json()
    assert sorted(r["emoji"] for r in both["reactions"]) == sorted(["😂", "❤️"])
    left = (await client.delete(url, headers=bob)).json()
    assert [r["emoji"] for r in left["reactions"]] == ["😂"]
    assert left["rev"] == 5


async def test_reply_names_the_message(client):
    alice, bob = await _couple(client)
    first = await _send(client, alice, "Dinner?")
    assert (await _send(client, bob, "Yes", reply_to_id=first["id"]))["reply_to_id"] == first["id"]


async def test_search_finds_text_literally(client):
    alice, bob = await _couple(client)
    await _send(client, alice, "100% Sure")
    await _send(client, alice, "1000 reasons")
    gone = await _send(client, bob, "100% gone")
    await client.delete(f"/journal/entries/{gone['id']}", headers=bob)
    found = (await client.get("/journal/search", params={"q": "100% s"}, headers=bob)).json()
    assert [e["text"] for e in found] == ["100% Sure"]


# ---- Read positions ----
async def test_receipts_never_move_back_or_past_the_newest(client):
    alice, bob = await _couple(client)
    ids = [(await _send(client, alice, f"{i}"))["id"] for i in range(3)]

    async def report(**body):
        assert (await client.put("/journal/receipts", json=body, headers=bob)).status_code == 204
        return [
            (r["delivered_id"], r["read_id"]) for r in (await _sync(client, alice))["receipts"]
        ]

    assert await report(delivered_id=ids[1]) == [(ids[1], 0)]
    assert await report(read_id=ids[1]) == [(ids[1], ids[1])]
    assert await report(delivered_id=ids[0], read_id=ids[0]) == [(ids[1], ids[1])]
    assert await report(delivered_id=ids[2] + 50, read_id=ids[2] + 50) == [(ids[2], ids[2])]


# ---- Other couples ----
async def test_another_couple_sees_and_changes_nothing(client):
    alice, _ = await _couple(client)
    carol, _ = await _couple(client, "carol", "dan")
    entry = await _send(client, alice, "Private")
    url = f"/journal/entries/{entry['id']}"
    assert (await _sync(client, carol))["entries"] == []
    assert (await client.get("/journal/search?q=private", headers=carol)).json() == []
    for resp in (
        await client.get(url, headers=carol),
        await client.patch(url, json={"text": "x"}, headers=carol),
        await client.delete(url, headers=carol),
        await client.put(f"{url}/reaction", json={"emoji": "👍"}, headers=carol),
        await client.delete(f"{url}/reaction", headers=carol),
    ):
        assert resp.status_code == 404
    reply = {"text": "x", "reply_to_id": entry["id"]}
    assert (await client.post("/journal/entries", json=reply, headers=carol)).status_code == 422


@pytest.mark.parametrize(
    "method, path",
    [
        ("GET", "/journal/entries"),
        ("GET", "/journal/sync?after=0"),
        ("GET", "/journal/search?q=a"),
        ("PUT", "/journal/receipts"),
        ("PATCH", "/journal/entries/1"),
        ("PUT", "/journal/entries/1/reaction"),
        ("DELETE", "/journal/entries/1/reaction"),
        ("GET", f"/journal/media/1/{'a' * 32}"),
    ],
)
async def test_chat_requires_login(client, method, path):
    assert (await client.request(method, path)).status_code == 401


# ---- Upgrading ----
async def test_old_entries_are_numbered_and_unchanged_by_the_upgrade(client, db):
    alice, bob = await _couple(client)
    couple_id, *_ = await db.fetchrow("SELECT couple_id FROM couple_members")
    users = [r["user_id"] for r in await db.fetch("SELECT user_id FROM couple_members ORDER BY 1")]
    for day in range(3):
        for user in users:
            await db.execute(
                "INSERT INTO journal_entries (couple_id, author_id, text, mood, image_urls, "
                "voice_url, created_at) VALUES ($1, $2, $3, 'calm', $4, $5, "
                "NOW() - make_interval(days => $6))",
                couple_id, user, f"Day {day} by {user}",
                ["https://res.cloudinary.com/x/image/upload/v1/a.jpg"],
                "https://res.cloudinary.com/x/video/upload/v1/a.m4a", 2 - day,
            )
    # As the database was before this upgrade.
    await db.execute(
        "DROP TRIGGER journal_entry_number ON journal_entries; "
        "DROP TRIGGER journal_entry_notify ON journal_entries; "
        "ALTER TABLE journal_entries DROP COLUMN rev, DROP COLUMN client_id, "
        "DROP COLUMN reply_to_id, DROP COLUMN edited_at, DROP COLUMN deleted_at, DROP COLUMN media; "
        "ALTER TABLE couples DROP COLUMN journal_rev; DELETE FROM journal_reads;"
    )
    columns = "id, text, mood, image_urls, voice_url, created_at, author_id"
    before = await db.fetch(f"SELECT {columns} FROM journal_entries ORDER BY id")

    await database.pool.expire_connections()
    await run_migrations(database.pool)
    await run_migrations(database.pool)  # Every start runs it again.

    assert await db.fetch(f"SELECT {columns} FROM journal_entries ORDER BY id") == before
    page = await _sync(client, alice)
    assert [e["rev"] for e in page["entries"]] == [1, 2, 3, 4, 5, 6]
    assert {r["read_id"] for r in page["receipts"]} == {before[-1]["id"]}
    assert (await client.get("/journal/streak", headers=bob)).json()["current_streak"] == 3
    assert (await _send(client, bob, "New"))["rev"] == 7


async def test_changes_while_the_partner_leaves_do_not_collide(client):
    for n in range(6):
        alice, bob = await _couple(client, f"stay{n}", f"go{n}")
        ids = [(await _send(client, bob, str(i)))["id"] for i in range(5)]
        answers = await asyncio.gather(
            *(client.put(f"/journal/entries/{i}/reaction", json={"emoji": "👍"}, headers=alice)
              for i in ids),
            client.delete("/couples/me", headers=bob),
            client.post("/journal/entries", json={"text": "Too late?"}, headers=bob),
        )
        codes = [a.status_code for a in answers]
        assert codes[:5] == [200] * 5 and codes[5] == 204 and codes[6] in (201, 404), codes
