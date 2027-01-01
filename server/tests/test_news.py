import asyncio
import time
import json

import pytest

from config import settings
from journal import live
from news import router, tell
from push import send
from tests.people import alone, couple, join, my_id

ENDPOINT = "https://fcm.googleapis.com/fcm/send/abc"


async def _news(client, headers, after=0):
    resp = await client.get("/news", params={"after": after}, headers=headers)
    assert resp.status_code == 200
    return resp.json()


async def _texts(client, headers):
    return [n["text"] for n in (await _news(client, headers))["news"]]


async def _event(client, headers, title="Dinner"):
    resp = await client.post(
        "/calendar", json={"title": title, "start_at": "2027-01-04T20:00:00Z"}, headers=headers
    )
    return resp.json()["id"]


async def _everything(client, headers):
    """One of each thing that is news, done twice where that can be."""
    event = await _event(client, headers)
    for title in ("Lunch", "Brunch"):
        await client.patch(f"/calendar/{event}", json={"title": title}, headers=headers)
    await client.patch(
        f"/calendar/{event}", json={"reminder_lead_minutes": 30}, headers=headers
    )
    sched = (await client.post(
        "/prayer/schedules", json={"title": "Evening prayer", "weekdays": [0], "time": "20:00"},
        headers=headers,
    )).json()["id"]
    confirm = f"/prayer/schedules/{sched}/occurrences/2027-01-04/confirm"
    point = (await client.post(
        "/prayer/points", json={"title": "Mum's health"}, headers=headers
    )).json()["id"]
    plans = [
        (await client.post(
            "/reading/plans",
            json={"total_chapters": 21, "start_date": "2027-01-01", "end_date": "2027-02-01",
                  **plan},
            headers=headers,
        )).json()["id"]
        for plan in ({"title": "Gospel", "source_type": "bible", "first_chapter": 998},
                     {"title": "Emma", "source_type": "book"})
    ]
    for _ in range(2):
        await client.post(confirm, headers=headers)
        await client.delete(confirm, headers=headers)
        for done in (True, False):
            await client.patch(f"/prayer/points/{point}", json={"done": done}, headers=headers)
        await client.put("/questions/today", json={"text": "My secret answer"}, headers=headers)
    for plan in plans:
        for chapter in (3, 4):
            await client.post(
                f"/reading/plans/{plan}/chapters/{chapter}/confirm", headers=headers
            )
    await client.post("/news/thinking", headers=headers)
    return event, sched, plans


async def test_the_partner_hears_of_each_thing_once(client):
    alice, ben = await couple(client)
    event, sched, (gospel, emma) = await _everything(client, ben)
    heard = await _news(client, alice)
    ben_id = await my_id(client, ben)
    assert {(n["author_id"], n["author_name"]) for n in heard["news"]} == {(ben_id, "Ben")}
    assert [(n["kind"], n["tag"], n["text"]) for n in heard["news"]] == [
        ("event", f"event-{event}", "Ben added an event: Dinner"),
        ("event", f"event-{event}", "Ben changed an event: Lunch"),
        ("prayer", f"prayer-{sched}", "Ben prayed: Evening prayer"),
        ("prayer", "points", "Ben prayed for: Mum's health"),
        ("question", "question", "Ben answered today's question"),
        ("reading", f"reading-{gospel}", "Ben read: John, chapter 3"),
        ("reading", f"reading-{emma}", "Ben read a chapter of Emma"),
        ("thinking", "thinking", "Ben is thinking of you"),
    ]
    ids = [n["id"] for n in heard["news"]]
    assert ids == sorted(ids) and heard["last_id"] == ids[-1]
    assert set(heard["news"][0]) == {
        "id", "kind", "text", "tag", "author_id", "author_name", "created_at"
    }
    assert [n["id"] for n in (await _news(client, alice, after=ids[2]))["news"]] == ids[3:]
    # Your own are not news, but their number is known.
    assert await _news(client, ben) == {"news": [], "last_id": ids[-1]}
    assert (await client.get("/news")).status_code == 401


async def test_each_day_is_told_again(client, db):
    alice, ben = await couple(client)
    event = await _event(client, ben)
    for n, title in enumerate(("B", "C")):
        await client.patch(f"/calendar/{event}", json={"title": title}, headers=ben)
        await db.execute("UPDATE news SET once = once || $1", f"-{n}-days-ago")
    assert await _texts(client, alice) == [
        "Ben added an event: Dinner", "Ben changed an event: B", "Ben changed an event: C"
    ]


async def test_an_edit_that_changes_nothing_is_no_news(client):
    alice, ben = await couple(client)
    event = await _event(client, alice)
    for body in ({}, {"title": "Dinner"}, {"reminder_lead_minutes": 5},
                 {"start_at": "2027-01-04T21:00:00+01:00"}):
        await client.patch(f"/calendar/{event}", json=body, headers=ben)
    assert await _texts(client, alice) == []


async def test_no_news_while_you_are_alone(client, db):
    alice = await alone(client)
    await _event(client, alice)
    resp = await client.post("/news/thinking", headers=alice)
    assert resp.status_code == 409 and resp.json()["detail"] == "Your partner hasn't joined yet."
    assert await db.fetchval("SELECT COUNT(*) FROM news") == 0
    await join(client, alice)
    assert (await client.post("/news/thinking", headers=alice)).status_code == 204


async def test_thinking_of_you_once_a_minute(client, monkeypatch):
    alice, ben = await couple(client)
    now = 0.0
    monkeypatch.setattr(router.thinking_limiter, "_clock", lambda: now)
    url = "/news/thinking"
    assert (await client.post(url, headers=ben)).status_code == 204
    again = await client.post(url, headers=ben)
    assert again.status_code == 429 and again.json()["detail"] == "You just sent one."
    assert (await client.post(url, headers=alice)).status_code == 204
    now = 60
    assert (await client.post(url, headers=ben)).status_code == 204
    assert await _texts(client, alice) == ["Ben is thinking of you"] * 2


async def test_news_keeps_up_with_names_and_people(client):
    alice, ben = await couple(client)
    await _event(client, ben)
    await client.patch("/couples/me/profile", json={"name": "Benjamin"}, headers=ben)
    [item] = (await _news(client, alice))["news"]
    assert (item["author_name"], item["text"]) == (
        "Benjamin", "Benjamin added an event: Dinner"
    )
    await client.delete("/couples/me", headers=ben)
    carol = await join(client, alice, "Carol")
    assert await _texts(client, alice) == await _texts(client, carol) == []


async def test_old_news_goes(client, db):
    alice, ben = await couple(client)
    for days in (8, 31):
        await _event(client, ben, f"{days} days ago")
        await db.execute(
            "UPDATE news SET created_at = NOW() - make_interval(days => $1) "
            "WHERE text LIKE '%' || $1::int || ' days ago'", days,
        )
    await _event(client, ben, "New")
    assert await _texts(client, alice) == ["Ben added an event: New"]
    assert await db.fetchval("SELECT COUNT(*) FROM news") == 2


async def test_parallel_ticks_are_told_once(client):
    alice, ben = await couple(client)
    point = (await client.post("/prayer/points", json={"title": "P"}, headers=ben)).json()["id"]
    await asyncio.gather(*(
        client.patch(f"/prayer/points/{point}", json={"done": True}, headers=ben) for _ in range(12)
    ))
    assert await _texts(client, alice) == ["Ben prayed for: P"]


# ---- Live and by push ----
@pytest.fixture
def sent(monkeypatch):
    calls = []
    monkeypatch.setattr(settings, "vapid_private_key", "key")
    monkeypatch.setattr(settings, "vapid_subject", "https://example.com")
    monkeypatch.setattr(send, "webpush", lambda **kwargs: calls.append(json.loads(kwargs["data"])))
    return calls


async def _subscribe(client, headers, **options):
    resp = await client.post(
        "/push/subscriptions",
        json={"endpoint": ENDPOINT, "p256dh": "k", "auth": "a", "timezone": "UTC", **options},
        headers=headers,
    )
    assert resp.status_code == 204


@pytest.fixture
async def connect(client, db):
    added = []

    async def connect(headers, active=False):
        user_id = await my_id(client, headers)
        couple_id = await db.fetchval(
            "SELECT couple_id FROM couple_members WHERE user_id = $1", user_id
        )
        connection = live.Connection(None, user_id, active=active)
        live.connections[couple_id].add(connection)
        added.append(connection)
        return connection

    yield connect
    live.connections.clear()


async def test_only_the_partner_hears_it_live(client, connect):
    alice, ben = await couple(client)
    phone, laptop = await connect(alice), await connect(alice)
    author = await connect(ben)
    await client.post("/news/thinking", headers=ben)
    [item] = (await _news(client, alice))["news"]
    for connection in (phone, laptop):
        assert connection.outbox.get_nowait() == {"type": "news", "item": item, "quiet": False}
    assert author.outbox.empty()
    phone.active = True
    await _event(client, ben)
    assert laptop.outbox.get_nowait()["quiet"] is True


async def test_push_says_little_unless_the_browser_shows_text(client, sent):
    alice, ben = await couple(client)
    await _subscribe(client, alice)
    await _subscribe(client, ben, endpoint=ENDPOINT + "2")
    event = await _event(client, ben)
    await client.post("/news/thinking", headers=ben)
    assert sent == [
        {"title": "Twofold", "body": "Something new in Twofold", "tag": f"event-{event}"},
        {"title": "Twofold", "body": "Ben is thinking of you", "tag": "thinking"},
    ]
    sent.clear()
    await _subscribe(client, alice, show_text=True)
    event = await _event(client, ben, "Lunch")
    assert sent == [
        {"title": "Twofold", "body": "Ben added an event: Lunch", "tag": f"event-{event}"}
    ]
    sent.clear()
    await _subscribe(client, alice, news=False)
    await _event(client, ben)
    assert sent == []


async def test_no_push_while_the_partner_is_in_the_app(client, sent, connect, monkeypatch):
    monkeypatch.setattr(tell, "_RECHECK_AFTER", 0.1)
    alice, ben = await couple(client)
    await _subscribe(client, alice)
    connection = await connect(alice, active=True)
    await _event(client, ben)
    connection.heard_at = time.monotonic()
    await asyncio.sleep(0.3)
    assert sent == []
    await _event(client, ben)
    connection.active = False  # It turned out to be cut off.
    await asyncio.sleep(0.3)
    assert len(sent) == 1
    connection.active = True
    await _event(client, ben)
    connection.heard_at = time.monotonic()  # It arrived, and then the app was closed.
    connection.active = False
    await asyncio.sleep(0.3)
    assert len(sent) == 1


async def test_many_at_once_do_not_block_the_server(client, sent):
    alice, ben = await couple(client)
    await _subscribe(client, alice)
    answers = await asyncio.wait_for(
        asyncio.gather(*(
            client.post("/calendar", json={"title": str(n), "start_at": "2027-01-04T20:00:00Z"},
                        headers=ben)
            for n in range(30)
        )),
        20,
    )
    assert {a.status_code for a in answers} == {201} and len(sent) == 30
