import asyncio
import json
import time
from datetime import date, datetime, timedelta, timezone
from types import SimpleNamespace
from uuid import uuid4

import pytest
from pywebpush import WebPushException

from config import settings
from journal import live
from push import messages, reminders, send
from questions.bank import question_of

ENDPOINT = "https://fcm.googleapis.com/fcm/send/abc"


def _utc(*args):
    return datetime(*args, tzinfo=timezone.utc)


async def _couple(client):
    """Registers Alice and Bob as a couple and returns their auth headers."""
    headers = []
    for email in ("alice@p.com", "bob@p.com"):
        resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
        headers.append({"Authorization": f"Bearer {resp.json()['access_token']}"})
    couple = await client.post(
        "/couples",
        json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "abc123"},
        headers=headers[0],
    )
    await client.post(
        "/couples/join",
        json={"invite_code": couple.json()["invite_code"], "name": "Bob"},
        headers=headers[1],
    )
    return headers


async def _subscribe(client, headers, endpoint=ENDPOINT, tz="UTC", **options):
    return await client.post(
        "/push/subscriptions",
        json={"endpoint": endpoint, "p256dh": "key", "auth": "secret", "timezone": tz,
              "prompts": False, **options},
        headers=headers,
    )


async def _schedule(client, headers, time="08:00", weekdays=(0, 1, 2, 3, 4, 5, 6)):
    resp = await client.post(
        "/prayer/schedules",
        json={"title": "Morning", "weekdays": list(weekdays), "time": time, "grace_minutes": 60},
        headers=headers,
    )
    schedule_id = resp.json()["id"]
    await client.post(
        f"/prayer/schedules/{schedule_id}/reminder", json={"enabled": True}, headers=headers
    )


async def _due(db, at, minutes=1):
    return await reminders.due_reminders(db, at - timedelta(minutes=minutes), at)


@pytest.fixture
def sent(monkeypatch):
    """Records pushes instead of contacting a push service."""
    calls = []
    monkeypatch.setattr(send, "webpush", lambda **kwargs: calls.append(kwargs))
    return calls


# ---- Subscriptions ----
async def test_key_is_null_until_push_is_configured(client, monkeypatch):
    headers, _ = await _couple(client)
    monkeypatch.setattr(settings, "vapid_private_key", "")
    resp = await client.get("/push/key", headers=headers)
    assert resp.status_code == 200
    assert resp.json() == {"public_key": None}


async def test_key_matches_the_configured_private_key(client, monkeypatch):
    # Example key pair from RFC 8291, appendix A (application server).
    monkeypatch.setattr(
        settings, "vapid_private_key", "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"
    )
    monkeypatch.setattr(settings, "vapid_subject", "https://example.com")
    headers, _ = await _couple(client)
    resp = await client.get("/push/key", headers=headers)
    assert resp.json()["public_key"] == (
        "BP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A8"
    )


async def test_endpoints_require_login(client):
    assert (await client.get("/push/key")).status_code == 401
    assert (await _subscribe(client, {})).status_code == 401
    resp = await client.request("DELETE", "/push/subscriptions", json={"endpoint": ENDPOINT})
    assert resp.status_code == 401


@pytest.mark.parametrize(
    "endpoint",
    [
        "http://fcm.googleapis.com/x",
        "https://localhost/x",
        "https://169.254.169.254/latest",
        "https://evilfcm.googleapis.com/x",
        "https://fcm.googleapis.com.evil.com/x",
        "https://evilpush.apple.com/x",
        "https://fcm.googleapis.com@evil.com/x",
        "https://fcm.googleapis.com:8443/x",
    ],
)
async def test_rejects_endpoints_that_are_not_push_services(client, endpoint):
    headers, _ = await _couple(client)
    assert (await _subscribe(client, headers, endpoint=endpoint)).status_code == 422


@pytest.mark.parametrize(
    "endpoint",
    [
        "https://jmt17.google.com/fcm/send/x",
        "https://updates.push.services.mozilla.com/wpush/v2/x",
        "https://web.push.apple.com/x",
        "https://wns2-am3p.notify.windows.com/w/?token=x",
    ],
)
async def test_accepts_known_push_services(client, endpoint):
    headers, _ = await _couple(client)
    assert (await _subscribe(client, headers, endpoint=endpoint)).status_code == 204


async def test_rejects_unknown_timezone(client):
    headers, _ = await _couple(client)
    assert (await _subscribe(client, headers, tz="Mars/Base")).status_code == 422


async def test_resubscribing_moves_the_browser_to_the_current_user(client, db):
    alice, bob = await _couple(client)
    await _subscribe(client, alice)
    await _subscribe(client, bob, tz="Africa/Lagos")
    rows = await db.fetch("SELECT user_id, timezone FROM push_subscriptions")
    bob_id = await db.fetchval("SELECT id FROM users WHERE email = 'bob@p.com'")
    assert [tuple(r) for r in rows] == [(bob_id, "Africa/Lagos")]


async def test_unsubscribe_only_removes_your_own(client, db):
    alice, bob = await _couple(client)
    await _subscribe(client, alice)
    body = {"endpoint": ENDPOINT}
    await client.request("DELETE", "/push/subscriptions", json=body, headers=bob)
    assert await db.fetchval("SELECT count(*) FROM push_subscriptions") == 1
    resp = await client.request("DELETE", "/push/subscriptions", json=body, headers=alice)
    assert resp.status_code == 204
    assert await db.fetchval("SELECT count(*) FROM push_subscriptions") == 0


# ---- What is due ----
async def test_prayer_uses_each_browsers_own_timezone(client, db):
    alice, bob = await _couple(client)
    await _subscribe(client, alice, tz="Africa/Lagos")
    await _subscribe(client, bob, endpoint=ENDPOINT + "2", tz="America/New_York")
    await _schedule(client, alice)

    due = await _due(db, _utc(2027, 1, 4, 7, 0))
    assert [(d.endpoint, d.title, d.body) for d in due] == [
        (ENDPOINT, "Morning", "Time to pray together")
    ]
    assert [d.endpoint for d in await _due(db, _utc(2027, 1, 4, 13, 0))] == [ENDPOINT + "2"]


async def test_prayer_only_on_chosen_weekdays(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _schedule(client, alice, weekdays=[0])
    assert len(await _due(db, _utc(2027, 1, 4, 8, 0))) == 1  # Monday
    assert await _due(db, _utc(2027, 1, 5, 8, 0)) == []


async def test_prayer_without_reminder_is_silent(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _schedule(client, alice)
    await db.execute("UPDATE prayer_schedules SET reminder_enabled = FALSE")
    assert await _due(db, _utc(2027, 1, 4, 8, 0)) == []


async def test_window_includes_its_end_but_not_its_start(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _schedule(client, alice)
    assert len(await _due(db, _utc(2027, 1, 4, 8, 0))) == 1
    assert await _due(db, _utc(2027, 1, 4, 8, 1)) == []


async def test_window_can_cross_midnight(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _schedule(client, alice, time="23:59")
    assert len(await _due(db, _utc(2027, 1, 5, 0, 1), minutes=5)) == 1


async def test_event_fires_at_its_lead_time(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    for title, location in (("Dinner", "Mozza"), ("Call", None)):
        await client.post(
            "/calendar",
            json={"title": title, "start_at": "2027-01-04T20:00:00Z", "location": location,
                  "reminder_lead_minutes": 60},
            headers=alice,
        )
    await client.post(
        "/calendar", json={"title": "Quiet", "start_at": "2027-01-04T19:00:00Z"}, headers=alice
    )
    due = await _due(db, _utc(2027, 1, 4, 19, 0))
    assert sorted(d.body for d in due) == ["Coming up: Call", "Dinner • Mozza"]


async def _page(client, headers, delta="[]", **props):
    page_id = str(uuid4())
    resp = await client.post(
        f"/notes/pages/{page_id}/changes",
        json={"client_id": str(uuid4()), "base": 0, "props": props,
              "delta": delta if delta != "[]" else json.dumps([{"insert": "\n"}])},
        headers=headers,
    )
    assert resp.status_code == 200, resp.text
    return page_id


async def test_page_cadences(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    for cadence in ("daily", "weekly", "monthly"):
        await _page(client, alice, title=cadence, reminder_cadence=cadence, reminder_hour=9,
                    reminder_minute=30)
    await _page(client, alice, title="gone", reminder_cadence="daily", reminder_hour=9,
                reminder_minute=30, deleted=True)
    await _page(client, alice, title="template", reminder_cadence="daily", reminder_hour=9,
                reminder_minute=30, is_template=True)
    await db.execute("UPDATE note_pages SET created_at = '2026-12-31T12:00:00Z'")

    async def titles(day, month=1):
        return sorted(d.title for d in await _due(db, _utc(2027, month, day, 9, 30)))

    assert await titles(5) == ["daily"]
    assert await titles(4) == ["daily", "weekly"]  # Monday
    assert await titles(31) == ["daily", "monthly"]
    assert await titles(28, month=2) == ["daily", "monthly"]  # clamped to a short month


async def test_page_without_a_time_defaults_to_nine(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _page(client, alice, title="Run", reminder_cadence="daily")
    due = await _due(db, _utc(2027, 1, 5, 9, 0))
    assert [d.body for d in due] == ["Reminder: Run"]


async def test_tasks_remind_the_person_they_are_for(client, db):
    alice, bob = await _couple(client)
    await _subscribe(client, alice, ENDPOINT + "/a")
    await _subscribe(client, bob, ENDPOINT + "/b")
    me = (await client.get("/couples/me", headers=alice)).json()["user"]["id"]
    line = lambda text, state, *details: [  # noqa: E731
        {"insert": text}, *({"insert": d} for d in details),
        {"insert": "\n", "attributes": {"list": state}},
    ]
    at_nine = {"due": "2027-01-05 09:00"}
    await _page(client, alice, json.dumps([
        *line("Mine", "unchecked", {"person": str(me)}, at_nine),
        *line("Ours", "unchecked", at_nine),
        *line("Done", "checked", at_nine),
        *line("Some time that day", "unchecked", {"due": "2027-01-05"}),
        *line("Tomorrow", "unchecked", {"due": "2027-01-06 09:00"}),
    ]), title="Trip")
    due = await _due(db, _utc(2027, 1, 5, 9, 0))
    assert sorted((d.endpoint[-1], d.title, d.body) for d in due) == [
        ("a", "Trip", "Mine"), ("a", "Trip", "Ours"), ("b", "Trip", "Ours"),
    ]


async def test_reading_fires_at_eight_during_the_plan(client, db):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await client.post(
        "/reading/plans",
        json={"title": "John", "source_type": "bible", "total_chapters": 2,
              "start_date": "2027-01-04", "end_date": "2027-01-05"},
        headers=alice,
    )
    await db.execute("UPDATE reading_plans SET reminder_enabled = TRUE")
    counts = [len(await _due(db, _utc(2027, 1, day, 8, 0))) for day in (3, 4, 5, 6)]
    assert counts == [0, 1, 1, 0]


async def test_other_couples_items_are_never_sent(client, db):
    alice, _ = await _couple(client)
    await _schedule(client, alice)
    resp = await client.post("/auth/register", json={"email": "eve@p.com", "password": "password123"})
    eve = {"Authorization": f"Bearer {resp.json()['access_token']}"}
    await client.post(
        "/couples", json={"name": "Eve", "accent_color": "#adc6ff", "pin_hash": "abc123"}, headers=eve
    )
    await _subscribe(client, eve)
    assert await _due(db, _utc(2027, 1, 4, 8, 0)) == []


async def test_question_of_the_day_for_who_has_not_answered(client, db):
    alice, bob = await _couple(client)
    await _subscribe(client, alice, prompts=True, show_text=True)
    await _subscribe(client, bob, endpoint=ENDPOINT + "2", prompts=True)
    await _subscribe(client, bob, endpoint=ENDPOINT + "3")
    await client.put("/questions/today", json={"text": "Yes"}, headers=bob)
    asked = (await client.get("/questions/today", headers=alice)).json()
    day = datetime.fromisoformat(asked["day"]).replace(tzinfo=timezone.utc)
    nine, tomorrow = day + timedelta(hours=9), day + timedelta(days=1, hours=9)

    def texts(due):
        return sorted((d.endpoint[-1], d.tag, d.title, d.body) for d in due)

    [only] = texts(await _due(db, nine))
    assert only == ("c", "question", "Question of the day", asked["question"])
    both = texts(await _due(db, tomorrow))
    assert [d[0] for d in both] == ["2", "c"]
    assert both[0][3] == "Today's question is ready" and both[1][3] != asked["question"]
    assert await _due(db, nine + timedelta(minutes=1)) == []
    await client.delete("/couples/me", headers=bob)
    assert await _due(db, tomorrow) == []


async def test_question_comes_at_nine_where_the_browser_is_for_the_couples_day(client, db):
    alice, _ = await _couple(client)  # The couple is in Lagos.
    await _subscribe(client, alice, tz="Pacific/Kiritimati", prompts=True, show_text=True)
    # 09:00 on the 5th there is 20:00 on the 4th in Lagos.
    [due] = await _due(db, _utc(2027, 1, 4, 19, 0))
    couple_id = await db.fetchval("SELECT id FROM couples")
    assert due.body == question_of(couple_id, date(2027, 1, 4))


async def test_question_is_sent_once_a_day(client, sent):
    alice, _ = await _couple(client)
    await _subscribe(client, alice, prompts=True)
    for day in (4, 4, 5):
        await _send(_utc(2027, 1, day, 9, 0))
    assert [json.loads(s["data"])["tag"] for s in sent] == ["question"] * 2


async def test_subscription_choices_are_saved_and_default_to_on(client, db):
    alice, _ = await _couple(client)
    await client.post(
        "/push/subscriptions",
        json={"endpoint": ENDPOINT, "p256dh": "k", "auth": "s", "timezone": "UTC"}, headers=alice,
    )
    row = "SELECT notes, news, prompts FROM push_subscriptions"
    assert tuple(await db.fetchrow(row)) == (True, True, True)
    await _subscribe(client, alice, news=False, prompts=False)
    assert tuple(await db.fetchrow(row)) == (True, False, False)


# ---- Sending ----
async def _send(at):
    import database
    await reminders.send_due(database.pool, at - timedelta(minutes=1), at)


async def test_sends_once_even_if_the_window_repeats(client, sent):
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _schedule(client, alice)
    await _send(_utc(2027, 1, 4, 8, 0))
    await _send(_utc(2027, 1, 4, 8, 0))
    assert len(sent) == 1
    assert sent[0]["subscription_info"] == {
        "endpoint": ENDPOINT, "keys": {"p256dh": "key", "auth": "secret"}
    }
    await _send(_utc(2027, 1, 5, 8, 0))
    assert len(sent) == 2


@pytest.mark.parametrize("status, remaining", [(410, 0), (404, 0), (500, 1)])
async def test_expired_subscriptions_are_removed(client, db, monkeypatch, sent, status, remaining):
    class Response:
        status_code = status

    def fail(**_):
        raise WebPushException("failed", response=Response())

    monkeypatch.setattr(send, "webpush", fail)
    alice, _ = await _couple(client)
    await _subscribe(client, alice)
    await _schedule(client, alice)
    await _send(_utc(2027, 1, 4, 8, 0))
    assert await db.fetchval("SELECT count(*) FROM push_subscriptions") == remaining


async def test_one_failure_does_not_stop_the_others(client, monkeypatch, sent):
    def flaky(**kwargs):
        if kwargs["subscription_info"]["endpoint"] == ENDPOINT:
            raise ConnectionError("unreachable")
        sent.append(kwargs)

    monkeypatch.setattr(send, "webpush", flaky)
    alice, bob = await _couple(client)
    await _subscribe(client, alice)
    await _subscribe(client, bob, endpoint=ENDPOINT + "2")
    await _schedule(client, alice)
    await _send(_utc(2027, 1, 4, 8, 0))
    assert [s["subscription_info"]["endpoint"] for s in sent] == [ENDPOINT + "2"]


# ---- Messages ----
@pytest.fixture
def push_on(monkeypatch):
    monkeypatch.setattr(settings, "vapid_private_key", "key")
    monkeypatch.setattr(settings, "vapid_subject", "https://example.com")


async def _write(client, headers, text):
    await client.post("/journal/entries", json={"text": text}, headers=headers)


async def _payloads(sent):
    return [json.loads(s["data"]) for s in sent]


async def test_message_reaches_only_the_partner_and_hides_its_text(client, sent, push_on):
    alice, bob = await _couple(client)
    await _subscribe(client, alice)
    await _subscribe(client, bob, endpoint=ENDPOINT + "2")
    await _write(client, alice, "A secret")
    assert [s["subscription_info"]["endpoint"] for s in sent] == [ENDPOINT + "2"]
    assert await _payloads(sent) == [{"title": "Twofold", "body": "New message", "tag": "chat"}]


async def test_messages_in_a_row_are_counted_in_one_notification(client, sent, push_on):
    alice, bob = await _couple(client)
    await _subscribe(client, bob)
    for text in ("One", "Two", "Three"):
        await _write(client, alice, text)
    assert [p["body"] for p in await _payloads(sent)] == [
        "New message", "2 new messages", "3 new messages"
    ]
    assert {p["tag"] for p in await _payloads(sent)} == {"chat"}


async def test_text_is_shown_when_that_browser_allows_it(client, sent, push_on):
    alice, bob = await _couple(client)
    await client.post(
        "/push/subscriptions",
        json={"endpoint": ENDPOINT, "p256dh": "k", "auth": "s", "timezone": "UTC", "show_text": True},
        headers=bob,
    )
    await _write(client, alice, "Dinner?")
    assert await _payloads(sent) == [{"title": "Alice", "body": "Dinner?", "tag": "chat"}]


async def test_no_message_push_while_the_app_is_open_or_for_a_retry(client, db, sent, push_on):
    alice, bob = await _couple(client)
    await _subscribe(client, bob)
    retry = {"text": "Hi", "client_id": "7b0cf6e2-5d0c-4e0a-9a53-0d6f0a3f1a11"}
    for _ in range(2):
        await client.post("/journal/entries", json=retry, headers=alice)
    assert len(sent) == 1

    row = await db.fetchrow("SELECT couple_id, MAX(user_id) AS bob FROM couple_members GROUP BY 1")
    connection = live.Connection(None, row["bob"], active=True)
    live.connections[row["couple_id"]].add(connection)
    try:
        await _write(client, alice, "You are looking")
    finally:
        live.connections.clear()
    assert len(sent) == 1


async def test_many_messages_at_once_do_not_block_the_server(client, db, push_on, monkeypatch):
    alice, bob = await _couple(client)
    await _subscribe(client, bob)
    gone = WebPushException("gone", response=SimpleNamespace(status_code=410))

    def fail(**_):
        time.sleep(0.05)
        raise gone

    monkeypatch.setattr(send, "webpush", fail)
    sent = await asyncio.wait_for(
        asyncio.gather(*(
            client.post("/journal/entries", json={"text": str(n)}, headers=alice)
            for n in range(30)
        )),
        20,
    )
    assert {r.status_code for r in sent} == {201}


async def test_message_is_pushed_if_the_open_app_turns_out_to_be_cut_off(
    client, db, sent, push_on, monkeypatch
):
    monkeypatch.setattr(messages, "_RECHECK_AFTER", 0.1)
    alice, bob = await _couple(client)
    await _subscribe(client, bob)
    row = await db.fetchrow("SELECT couple_id, MAX(user_id) AS bob FROM couple_members GROUP BY 1")
    connection = live.Connection(None, row["bob"], active=True)
    live.connections[row["couple_id"]].add(connection)
    entry = (await client.post("/journal/entries", json={"text": "1"}, headers=alice)).json()
    await asyncio.sleep(0.3)
    assert sent == []  # Still open.
    await client.post("/journal/entries", json={"text": "2"}, headers=alice)
    live._forget(row["couple_id"], connection)
    await asyncio.sleep(0.3)
    assert len(sent) == 1
    live.connections[row["couple_id"]].add(connection)
    entry = (await client.post("/journal/entries", json={"text": "3"}, headers=alice)).json()
    await client.put("/journal/receipts", json={"read_id": entry["id"]}, headers=bob)
    live._forget(row["couple_id"], connection)
    await asyncio.sleep(0.3)
    assert len(sent) == 1  # It was read.
