import asyncio
import json
import random
from uuid import uuid4

import pytest

from config import settings
from db.migrate import run_migrations
from journal import live, media
from notes import alerts, cleanup, pages
from push import send
from tests.test_chat import _couple, _register
from tests.test_live import FakeSocket

EMPTY = [{"insert": "\n"}]


async def _change(client, headers, page, base, delta=None, client_id=None, **props):
    return await client.post(
        f"/notes/pages/{page}/changes",
        json={"client_id": client_id or str(uuid4()), "base": base,
              "delta": json.dumps(delta or []), "props": props},
        headers=headers,
    )


async def _new(client, headers, content=EMPTY, **props):
    page = str(uuid4())
    resp = await _change(client, headers, page, 0, content, **props)
    assert resp.status_code == 200, resp.text
    return page, resp.json()["rev"]


async def _pages(client, headers):
    resp = await client.get("/notes/pages", headers=headers)
    assert resp.status_code == 200, resp.text
    return resp.json()


async def _sync(client, headers, after, limit=200):
    return (
        await client.get("/notes/sync", params={"after": after, "limit": limit}, headers=headers)
    ).json()


async def _id(client, headers):
    return (await client.get("/couples/me", headers=headers)).json()["user"]["id"]


def _task(text, person=None, state="unchecked"):
    given = [{"insert": {"person": str(person)}}] if person else []
    return [{"insert": text}, *given, {"insert": "\n", "attributes": {"list": state}}]


# ---- Writing and merging ----
async def test_both_partners_write_on_one_page(client):
    alice, bob = await _couple(client)
    page, rev = await _new(client, alice, [{"insert": "Trip\n"}], title="Lisbon", kind="trip")
    resp = await _change(client, bob, page, rev, [{"retain": 4}, {"insert": "!"}], period="yearly")
    assert resp.json()["rev"] == rev + 1
    listed = await _pages(client, alice)
    assert listed["rev"] == rev + 1
    (found,) = listed["pages"]
    assert json.loads(found["content"]) == [{"insert": "Trip!\n"}]
    assert found["props"] | {"title": "Lisbon", "kind": "trip", "period": "yearly"} == found["props"]
    assert found["created_by"] == await _id(client, alice)
    assert found["updated_by"] == await _id(client, bob)


async def test_a_change_made_without_the_newest_text_is_sent_back(client):
    alice, bob = await _couple(client)
    page, rev = await _new(client, alice)
    theirs = (await _change(client, bob, page, rev, [{"insert": "B"}])).json()
    late = await _change(client, alice, page, rev, [{"insert": "A"}])
    assert late.status_code == 409
    assert late.json()["changes"] == [theirs]
    assert (await _change(client, alice, page, theirs["rev"], [{"insert": "A"}])).status_code == 200


async def test_sending_twice_changes_the_page_once(client):
    alice, _ = await _couple(client)
    page, rev = await _new(client, alice)
    client_id = str(uuid4())
    answers = await asyncio.gather(*(
        _change(client, alice, page, rev, [{"insert": "A"}], client_id) for _ in range(6)
    ))
    assert len({a.json()["rev"] for a in answers}) == 1
    assert json.loads((await _pages(client, alice))["pages"][0]["content"]) == [{"insert": "A\n"}]


async def test_half_an_emoji_is_kept(client):
    alice, _ = await _couple(client)
    page, rev = await _new(client, alice, [{"insert": "😀\n"}])
    half = '[{"retain":1},{"insert":"\\ude01"},{"delete":1}]'
    for base, delta in ((rev, half), (rev + 1, '[{"retain":1},{"delete":1}]')):
        resp = await client.post(
            f"/notes/pages/{page}/changes",
            json={"client_id": str(uuid4()), "base": base, "delta": delta}, headers=alice,
        )
        assert resp.status_code == 200, resp.text
        content = json.loads((await _pages(client, alice))["pages"][0]["content"])
        assert content == [{"insert": "😁\n" if base == rev else "\ud83d\n"}]


@pytest.mark.parametrize(
    "delta, props",
    [
        ([{"retain": 50}], {}), ([{"delete": 1}], {}), ([{"insert": ""}], {}),
        ([{"insert": {"image": "https://example.com/a.jpg"}}], {}),
        ([{"insert": {"image": "local:1"}}], {}),
        ([{"insert": "x" * 490_000}, {"insert": {"a": "b"}}] , {"title": "x" * 201}),
        ([], {"title": None}), ([], {"period": "daily"}), ([], {"owner_id": 999_999}),
        ([], {"unknown": 1}), ([], {"reminder_hour": 24}),
    ],
)
async def test_bad_changes_are_refused(client, delta, props):
    alice, _ = await _couple(client)
    page, rev = await _new(client, alice)
    assert (await _change(client, alice, page, rev, delta, **props)).status_code == 422
    assert (await _pages(client, alice))["rev"] == rev


async def test_a_page_can_be_filled_only_so_far(client, monkeypatch):
    monkeypatch.setattr(pages, "MAX_CONTENT", 50)
    alice, _ = await _couple(client)
    page, rev = await _new(client, alice)
    assert (await _change(client, alice, page, rev, [{"insert": "x" * 60}])).status_code == 422


async def test_settings_are_changed_one_by_one_and_can_be_cleared(client):
    alice, bob = await _couple(client)
    page, rev = await _new(client, alice, title="Run", deadline="2027-06-01", period="weekly")
    rev = (await _change(client, bob, page, rev, title="Run more")).json()["rev"]
    rev = (await _change(client, alice, page, rev, deadline=None, deleted=True)).json()["rev"]
    props = (await _pages(client, bob))["pages"][0]["props"]
    assert (props["title"], props["deadline"], props["period"]) == ("Run more", None, "weekly")
    assert props["deleted"] is True
    await _change(client, alice, page, rev, deleted=False)
    assert (await _pages(client, bob))["pages"][0]["props"]["deleted"] is False


async def test_other_couples_see_and_change_nothing(client):
    alice, _ = await _couple(client)
    carol, _ = await _couple(client, "carol", "dan")
    page, rev = await _new(client, alice)
    comment = {"id": str(uuid4()), "page_id": page, "text": "Hi"}
    assert (await client.post("/notes/comments", json=comment, headers=alice)).status_code == 200
    for resp in (
        await _change(client, carol, page, rev, [{"insert": "x"}]),
        await _change(client, carol, page, 0, EMPTY),
        await client.get(f"/notes/pages/{page}/history", headers=carol),
        await client.get(f"/notes/pages/{page}/versions/{rev}", headers=carol),
        await client.post("/notes/comments", json=comment | {"id": str(uuid4())}, headers=carol),
        await client.patch(f"/notes/comments/{comment['id']}", json={"resolved": True}, headers=carol),
    ):
        assert resp.status_code == 404, resp.text
    assert (await client.post("/notes/comments", json=comment, headers=carol)).status_code == 409
    assert await _pages(client, carol) == {"pages": [], "comments": [], "rev": 0}
    assert (await _sync(client, carol, 0))["changes"] == []
    alone = await _register(client, "erin")
    assert (await client.get("/notes/pages", headers=alone)).status_code == 404


async def test_a_device_that_was_away_gets_every_change_in_order(client):
    alice, bob = await _couple(client)
    page, rev = await _new(client, alice)
    await _new(client, bob)

    async def write(headers, text):
        base = rev
        while True:
            resp = await _change(client, headers, page, base, [{"insert": text}])
            if resp.status_code == 200:
                return
            base = resp.json()["changes"][-1]["rev"]

    await asyncio.gather(*(write(h, f"{i}") for i in range(10) for h in (alice, bob)))
    comment = {"id": str(uuid4()), "page_id": page, "text": "Hi"}
    await client.post("/notes/comments", json=comment, headers=alice)
    await client.patch(f"/notes/comments/{comment['id']}", json={"resolved": True}, headers=bob)

    seen, after = [], 0
    while True:
        got = await _sync(client, bob, after, limit=7)
        seen += [(c["rev"], "change") for c in got["changes"]]
        seen += [(c["rev"], "comment") for c in got["comments"]]
        assert got["rev"] > after
        after = got["rev"]
        if not got["has_more"]:
            break
    newest = (await _pages(client, alice))["rev"]
    assert after == newest
    # The comment's first number was replaced by its last.
    assert seen == [(n, "change") for n in range(1, newest - 1)] + [(newest, "comment")]


# ---- History ----
async def test_versions_are_grouped_by_person_and_time_and_can_be_read(client, db):
    alice, bob = await _couple(client)
    page, first = await _new(client, alice, [{"insert": "one\n"}])
    second = (await _change(client, alice, page, first, [{"insert": "two "}])).json()["rev"]
    third = (await _change(client, bob, page, second, [{"delete": 4}])).json()["rev"]
    await _change(client, bob, page, third, title="Only the title")
    fourth = (await _change(client, bob, page, third + 1, [{"insert": "x"}])).json()["rev"]
    await db.execute(
        "UPDATE note_changes SET created_at = created_at - INTERVAL '11 minutes' WHERE rev < $1",
        fourth,
    )
    versions = (await client.get(f"/notes/pages/{page}/history", headers=alice)).json()["versions"]
    a, b = await _id(client, alice), await _id(client, bob)
    assert [(v["rev"], v["author_id"]) for v in versions] == [(fourth, b), (third, b), (second, a)]
    version = await client.get(
        f"/notes/pages/{page}/versions/{third}", params={"before": second}, headers=bob
    )
    assert json.loads(version.json()["content"]) == [{"insert": "one\n"}]
    assert json.loads(version.json()["previous"]) == [{"insert": "two one\n"}]


async def test_old_versions_are_right_with_and_without_kept_copies(client, db, monkeypatch):
    monkeypatch.setattr(pages, "SNAPSHOT_EVERY", 5)
    alice, _ = await _couple(client)
    page, rev = await _new(client, alice)
    text, expected = "\n", {}
    for i in range(23):
        at = random.randrange(len(text))
        rev = (await _change(
            client, alice, page, rev, [*([{"retain": at}] if at else []), {"insert": str(i % 10)}]
        )).json()["rev"]
        text = text[:at] + str(i % 10) + text[at:]
        expected[rev] = text
    assert await db.fetchval("SELECT COUNT(*) FROM note_changes WHERE content IS NOT NULL") == 4
    for at, text in expected.items():
        got = (await client.get(f"/notes/pages/{page}/versions/{at}", headers=alice)).json()
        assert json.loads(got["content"]) == [{"insert": text}]


# ---- Comments ----
async def test_comments_replies_and_who_may_change_them(client):
    alice, bob = await _couple(client)
    page, _ = await _new(client, alice)
    root = {"id": str(uuid4()), "page_id": page, "text": "Window seats?", "quote": "flights"}
    made = await client.post("/notes/comments", json=root, headers=alice)
    assert (await client.post("/notes/comments", json=root, headers=alice)).json() == made.json()
    reply = {"id": str(uuid4()), "page_id": page, "parent_id": root["id"], "text": "Yes"}
    await client.post("/notes/comments", json=reply, headers=bob)
    nested = reply | {"id": str(uuid4()), "parent_id": reply["id"]}
    assert (await client.post("/notes/comments", json=nested, headers=alice)).status_code == 422

    async def patch(headers, comment, **body):
        return await client.patch(f"/notes/comments/{comment['id']}", json=body, headers=headers)

    assert (await patch(bob, root, text="Mine now")).status_code == 403
    assert (await patch(bob, root, deleted=True)).status_code == 403
    assert (await patch(bob, root, resolved=True)).json()["resolved"] is True
    assert (await patch(alice, root, resolved=False)).json()["resolved"] is False
    edited = (await patch(alice, root, text="Aisle seats?")).json()
    assert edited["text"] == "Aisle seats?" and edited["edited_at"]
    assert (await patch(bob, reply, deleted=True)).json()["deleted"] is True
    assert [c["id"] for c in (await _pages(client, bob))["comments"]] == [root["id"]]


# ---- Alerts ----
@pytest.fixture
def sent(monkeypatch):
    calls = []
    monkeypatch.setattr(send, "webpush", lambda **kwargs: calls.append(json.loads(kwargs["data"])))
    monkeypatch.setattr(settings, "vapid_private_key", "key")
    monkeypatch.setattr(settings, "vapid_subject", "mailto:a@example.com")
    return calls


async def _subscribe(client, headers, **more):
    resp = await client.post(
        "/push/subscriptions",
        json={"endpoint": "https://fcm.googleapis.com/fcm/send/abc", "p256dh": "k", "auth": "s",
              "timezone": "UTC", **more},
        headers=headers,
    )
    assert resp.status_code == 204


async def test_a_task_given_to_the_partner_is_announced_once(client, sent):
    alice, bob = await _couple(client)
    await _subscribe(client, bob, show_text=True)
    bob_id, alice_id = await _id(client, bob), await _id(client, alice)
    page, rev = await _new(client, alice, [*_task("Flights"), *_task("Mine", alice_id)], title="Trip")
    assert sent == []
    given = await _change(
        client, alice, page, rev, [{"retain": 7}, {"insert": {"person": str(bob_id)}}]
    )
    assert sent == [
        {"title": "alice gave you a task", "body": "Flights · Trip", "tag": f"note-{page}"}
    ]
    rev = given.json()["rev"]
    rev = (await _change(client, alice, page, rev, [{"insert": "Book "}])).json()["rev"]
    await _change(client, bob, page, rev, _task("To myself", bob_id))
    assert len(sent) == 1
    alert = (await client.get("/notes/alerts?after=0", headers=bob)).json()
    assert [(a["kind"], a["text"], a["page_title"]) for a in alert["alerts"]] == [
        ("task", "Flights", "Trip")
    ]
    assert (await client.get(f"/notes/alerts?after={alert['rev']}", headers=bob)).json()["alerts"] == []
    assert (await client.get("/notes/alerts", headers=bob)).json()["alerts"] == []
    assert (await client.get("/notes/alerts?after=0", headers=alice)).json()["alerts"] == []


async def test_replies_are_announced_to_the_other_person_in_the_thread(client, sent):
    alice, bob = await _couple(client)
    await _subscribe(client, alice)
    page, _ = await _new(client, alice, title="Trip")
    root = {"id": str(uuid4()), "page_id": page, "text": "Secret"}

    async def say(headers, **comment):
        body = {"id": str(uuid4()), "page_id": page, **comment}
        assert (await client.post("/notes/comments", json=body, headers=headers)).status_code == 200

    await say(bob, **root)
    assert sent == []  # Not a reply.
    await say(alice, parent_id=root["id"], text="Hello")
    assert sent == []  # Bob has no browser signed up.
    await say(bob, parent_id=root["id"], text="Secret too")
    assert sent == [
        {"title": "Twofold", "body": "New reply to your comment", "tag": f"note-{page}"}
    ]
    await _subscribe(client, alice, notes=False)
    await say(bob, parent_id=root["id"], text="Quiet")
    assert len(sent) == 1


async def test_someone_with_the_app_open_is_told_there(client, db, sent, monkeypatch):
    monkeypatch.setattr(alerts, "_RECHECK_AFTER", 0.05)
    alice, bob = await _couple(client)
    await _subscribe(client, bob)
    bob_id = await _id(client, bob)
    couple_id = await db.fetchval("SELECT id FROM couples")
    connection = live.Connection(None, bob_id, active=True)
    live.connections[couple_id].add(connection)
    try:
        await _new(client, alice, _task("Flights", bob_id))
        kinds = [connection.outbox.get_nowait() for _ in range(connection.outbox.qsize())]
        assert [(m["type"], m.get("quiet")) for m in kinds] == [
            ("note_change", None), ("note_alert", True)
        ]
        await asyncio.sleep(0.15)
        assert sent == []
        await _new(client, alice, _task("Hotel", bob_id))
        gone = await _new(client, alice, _task("Cancelled", bob_id))
        await _change(client, alice, *gone, deleted=True)
    finally:
        live._forget(couple_id, connection)
    await asyncio.sleep(0.15)
    assert len(sent) == 1  # The connection turned out to be gone.


# ---- Live ----
async def test_cursors_and_changes_reach_the_partner(client):
    tokens = [h["Authorization"].split()[1] for h in await _couple(client)]
    alice, bob = [{"Authorization": f"Bearer {t}"} for t in tokens]
    page, rev = await _new(client, alice)
    a, b = [FakeSocket({"token": t}) for t in tokens]
    tasks = [asyncio.create_task(live.ws_journal(a))]
    try:
        await a.next("ready")
        cursor = {"page": page, "base": 0, "extent": 1, "rev": rev}
        a.incoming.put_nowait({"note": cursor})
        for bad in (5, {"page": page}, {"page": "x" * 50, "base": 0, "extent": 0, "rev": 0}):
            a.incoming.put_nowait({"note": bad})
            a.incoming.put_nowait({"note": cursor})
        a.incoming.put_nowait({"active": True})
        await asyncio.sleep(0.1)
        tasks.append(asyncio.create_task(live.ws_journal(b)))
        assert (await b.next("note_here"))["note"] == cursor  # Was there before they came.
        made = (await _change(client, bob, page, rev, [{"insert": "x"}])).json()
        assert (await a.next("note_change"))["change"] == made
        assert (await b.next("note_change"))["change"] == made
        a.incoming.put_nowait({"note": None})
        assert (await b.next("note_here"))["note"] is None
        a.incoming.put_nowait({"note": cursor})
        assert (await b.next("note_here"))["note"] == cursor
        a.incoming.put_nowait(None)
        assert (await b.next("note_here"))["note"] is None
    finally:
        a.incoming.put_nowait(None)
        b.incoming.put_nowait(None)
        await asyncio.wait_for(asyncio.gather(*tasks), 5)


# ---- Old goals ----
async def test_every_goal_becomes_a_page_once(client, db):
    import database

    alice, _ = await _couple(client)
    alice_id, couple_id = await _id(client, alice), await db.fetchval("SELECT id FROM couples")
    goal = await db.fetchval(
        "INSERT INTO goals (couple_id, owner_id, title, description, period, deadline, "
        "reminder_cadence, reminder_hour, reminder_minute, created_by, created_at) VALUES "
        "($1, $2, 'Run 😀', E' First line\nSecond \"line\" ', 'weekly', '2027-03-01', 'daily', 7, 5, "
        "$2, '2026-01-01T00:00Z') RETURNING id",
        couple_id, alice_id,
    )
    for title, done, order in (("Later", False, 2), ("Shoes\n😀", True, 1), ("  ", False, 3)):
        await db.execute(
            "INSERT INTO goal_tasks (goal_id, title, done, sort_order) VALUES ($1, $2, $3, $4)",
            goal, title, done, order,
        )
    await db.execute(
        "INSERT INTO goals (couple_id, title, created_by) VALUES ($1, 'Empty', $2)",
        couple_id, alice_id,
    )
    await run_migrations(database.pool)
    listed = await _pages(client, alice)
    await run_migrations(database.pool)
    assert await _pages(client, alice) == listed
    run, empty = sorted(listed["pages"], key=lambda p: p["rev"])
    unchecked = {"list": "unchecked"}
    assert json.loads(run["content"]) == [
        {"insert": "First line\nSecond \"line\"\n"},
        {"insert": "Shoes 😀"}, {"insert": "\n", "attributes": {"list": "checked"}},
        {"insert": "Later"}, {"insert": "\n", "attributes": unchecked},
        {"insert": " "}, {"insert": "\n", "attributes": unchecked},
    ]
    assert run["props"] == {
        "title": "Run 😀", "kind": "goal", "owner_id": alice_id, "period": "weekly",
        "deadline": "2027-03-01", "reminder_cadence": "daily", "reminder_hour": 7,
        "reminder_minute": 5, "is_template": False, "deleted": False,
    }
    assert run["created_at"].startswith("2026-01-01")
    assert json.loads(empty["content"]) == EMPTY and empty["props"]["owner_id"] is None
    assert await db.fetchval("SELECT COUNT(*) FROM goal_tasks") == 3

    changed = await _change(client, alice, run["id"], run["rev"], [{"insert": "x"}], deleted=True)
    assert changed.status_code == 200
    synced = (await _sync(client, alice, 0))["changes"]
    assert json.loads(synced[0]["delta"]) == json.loads(run["content"])
    assert synced[0]["props"]["deadline"] == "2027-03-01"
    await run_migrations(database.pool)
    assert len((await _pages(client, alice))["pages"]) == 2


# ---- Cleaning up ----
async def test_pages_deleted_long_ago_are_emptied_with_their_own_photos(client, db, monkeypatch):
    import database

    alice, _ = await _couple(client)
    couple_id = await db.fetchval("SELECT id FROM couples")
    own, shared = (f"twofold/{couple_id}/{c * 32}" for c in "ab")
    photos = [{"insert": {"image": own}}, {"insert": {"image": shared}}, *EMPTY]
    old, rev = await _new(client, alice, photos, title="Old", deleted=True)
    kept, kept_rev = await _new(client, alice, photos[1:], title="Kept")
    recent, _ = await _new(client, alice, title="Recent", deleted=True)
    await db.execute(
        "UPDATE note_pages SET deleted_at = NOW() - INTERVAL '31 days' WHERE id = $1", old
    )
    monkeypatch.setattr(settings, "cloudinary_cloud_name", "demo")
    monkeypatch.setattr(settings, "cloudinary_api_key", "key")
    monkeypatch.setattr(settings, "cloudinary_api_secret", "secret")
    destroyed = []

    def fail(*_):
        raise RuntimeError

    monkeypatch.setattr(media, "_destroy", fail)
    await cleanup.purge_deleted(database.pool)
    # The photos are tried again later. It can't come back meanwhile, without some of them.
    assert (await _change(client, alice, old, rev, deleted=False)).status_code == 404
    monkeypatch.setattr(media, "_destroy", lambda ref, kind: destroyed.append(ref))
    await cleanup.purge_deleted(database.pool)
    assert destroyed == [own]
    assert {p["id"] for p in (await _pages(client, alice))["pages"]} == {kept, recent}
    assert (await _change(client, alice, old, rev, [{"insert": "x"}])).status_code == 404
    # A phone that was away all that time still learns that the page is gone.
    told = [c for c in (await _sync(client, alice, 0))["changes"] if c["page_id"] == old]
    assert [(c["rev"], c["delta"], c["props"]) for c in told] == [(rev, "[]", {"deleted": True})]
    await cleanup.purge_deleted(database.pool)
    assert destroyed == [own]
    assert set(await cleanup.photos_of_couple(db, couple_id)) == {shared}


async def test_one_photo_that_stays_does_not_keep_the_others(monkeypatch):
    monkeypatch.setattr(settings, "cloudinary_cloud_name", "demo")
    monkeypatch.setattr(settings, "cloudinary_api_key", "key")
    monkeypatch.setattr(settings, "cloudinary_api_secret", "secret")
    destroyed = []

    def destroy(ref, kind):
        if ref == "a":
            raise RuntimeError
        destroyed.append(ref)

    monkeypatch.setattr(media, "_destroy", destroy)
    assert not await media.delete_photos(["a", "b", "c"])
    assert destroyed == ["b", "c"]


async def test_alerts_missed_while_away_all_arrive(client, monkeypatch):
    from notes import router

    for module in (alerts, router):
        monkeypatch.setattr(module, "MAX_ALERTS", 2)
    alice, bob = await _couple(client)
    page, _ = await _new(client, alice)

    async def say(who, **body):
        sent = {"id": str(uuid4()), "page_id": page, "quote": "", **body}
        resp = await client.post("/notes/comments", json=sent, headers=who)
        assert resp.status_code == 200, resp.text
        return sent["id"]

    root = await say(alice, text="Where?")
    replies = [await say(bob, parent_id=root, text=f"Reply {i}") for i in range(3)]
    after = (await client.get("/notes/alerts", headers=alice)).json()["rev"]
    # Changing one later doesn't hide it from a phone that was away, or show it twice.
    edit = await client.patch(
        f"/notes/comments/{replies[0]}", json={"text": "Changed"}, headers=bob
    )
    assert edit.status_code == 200
    first = (await client.get("/notes/alerts?after=0", headers=alice)).json()
    assert [a["text"] for a in first["alerts"]] == ["Changed", "Reply 1"]
    rest = (await client.get(f"/notes/alerts?after={first['rev']}", headers=alice)).json()
    assert [a["text"] for a in rest["alerts"]] == ["Reply 2"]
    later = (await client.get(f"/notes/alerts?after={after}", headers=alice)).json()
    assert later["alerts"] == []


async def test_who_left_gets_no_late_alert(client, db, sent, monkeypatch):
    monkeypatch.setattr(alerts, "_RECHECK_AFTER", 0.05)
    alice, bob = await _couple(client)
    await _subscribe(client, bob)
    bob_id = await _id(client, bob)
    couple_id = await db.fetchval("SELECT id FROM couples")
    connection = live.Connection(None, bob_id, active=True)
    live.connections[couple_id].add(connection)
    try:
        await _new(client, alice, _task("Flights", bob_id))
    finally:
        live._forget(couple_id, connection)
    assert (await client.delete("/couples/me", headers=bob)).status_code < 300
    await asyncio.sleep(0.15)
    assert sent == []


async def test_what_cannot_be_stored_is_left_out_or_refused(client):
    alice, _ = await _couple(client)
    page = str(uuid4())

    async def send(props="{}", delta="[]"):
        return await client.post(
            f"/notes/pages/{page}/changes",
            content=f'{{"client_id": "{uuid4()}", "base": 0, "delta": {json.dumps(delta)}, '
                    f'"props": {props}}}',
            headers={**alice, "Content-Type": "application/json"},
        )

    assert (await send('{"owner_id": 99999999999999999999}')).status_code == 422
    for number in ("NaN", "Infinity", "1e999"):
        bad = '[{"insert": "x\\n", "attributes": {"size": %s}}]' % number
        assert (await send(delta=bad)).status_code == 422
    half = await send('{"title": "a\\ud83d"}', json.dumps(EMPTY))
    assert half.status_code == 200 and half.json()["props"] == {"title": "a"}
    for path in ("sync?after=", f"pages/{page}/versions/", "alerts?after="):
        assert (await client.get(f"/notes/{path}{10**20}", headers=alice)).status_code == 422


async def test_leaving_keeps_the_pages_for_the_one_who_stays(client, db):
    alice, bob = await _couple(client)
    await _new(client, bob, title="Ours")
    await client.delete("/couples/me", headers=bob)
    assert (await client.get("/notes/pages", headers=bob)).status_code == 404
    assert len((await _pages(client, alice))["pages"]) == 1
    await client.delete("/couples/me", headers=alice)
    assert await db.fetchval("SELECT COUNT(*) FROM note_pages") == 0
