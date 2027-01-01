from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

import pytest

import database
from calendars.repeats import falls_on, starts_between
from db.migrate import run_migrations
from push import reminders
from tests.people import couple

UTC = timezone.utc


@pytest.mark.parametrize(
    "repeat, first, days, expected",
    [
        (None, "2027-01-04", ["2027-01-03", "2027-01-04", "2027-01-05"], [0, 1, 0]),
        ("daily", "2027-01-04", ["2027-01-03", "2027-01-04", "2027-01-05"], [0, 1, 1]),
        ("weekly", "2027-01-04", ["2026-12-28", "2027-01-10", "2027-01-11"], [0, 0, 1]),
        ("monthly", "2027-01-31", ["2027-02-28", "2027-03-28", "2027-03-31", "2027-04-30"],
         [1, 0, 1, 1]),
        ("monthly", "2028-01-30", ["2028-02-29", "2028-03-29", "2028-03-30"], [1, 0, 1]),
        ("yearly", "2028-02-29", ["2029-02-28", "2029-03-01", "2032-02-28", "2032-02-29"],
         [1, 0, 0, 1]),
        ("yearly", "2027-01-31", ["2027-03-31", "2028-01-31"], [0, 1]),
    ],
)
def test_days_an_event_falls_on(repeat, first, days, expected):
    first = date.fromisoformat(first)
    assert [falls_on(repeat, first, date.fromisoformat(d)) for d in days] == expected


def test_the_wall_clock_time_stays_when_summer_time_begins():
    zone = ZoneInfo("America/New_York")  # Summer time begins on 14 March 2027.
    start = datetime(2027, 3, 12, 18, tzinfo=zone)
    found = starts_between(start, "daily", None, zone, start, start + timedelta(days=3))
    assert [s.astimezone(UTC).hour for s in found] == [23, 22, 22]


def test_repeating_ends_on_its_last_day():
    start = datetime(2027, 1, 4, 18, tzinfo=UTC)
    after, to = start - timedelta(days=9), start + timedelta(days=30)
    found = starts_between(start, "weekly", date(2027, 1, 18), ZoneInfo("UTC"), after, to)
    assert [s.day for s in found] == [4, 11, 18]


# ---- Saving ----
async def _add(client, headers, **fields):
    body = {"title": "Dinner", "start_at": "2027-01-04T19:00:00Z", **fields}
    return await client.post("/calendar", json=body, headers=headers)


async def test_repeat_is_saved_changed_and_cleared(client):
    alice, _ = await couple(client)
    plain = (await _add(client, alice)).json()
    assert (plain["repeat"], plain["repeat_until"]) == (None, None)
    event = (await _add(client, alice, repeat="weekly", repeat_until="2027-02-01")).json()
    assert (event["repeat"], event["repeat_until"]) == ("weekly", "2027-02-01")

    async def patch(**fields):
        resp = await client.patch(f"/calendar/{event['id']}", json=fields, headers=alice)
        assert resp.status_code == 200, resp.text
        return resp.json()["repeat"], resp.json()["repeat_until"]

    assert await patch(title="Dinner out") == ("weekly", "2027-02-01")
    assert await patch(repeat="monthly") == ("monthly", "2027-02-01")
    assert await patch(repeat_until=None) == ("monthly", None)
    assert await patch(repeat_until="2027-03-01") == ("monthly", "2027-03-01")
    assert await patch(repeat=None) == (None, None)
    listed = (await client.get("/calendar", headers=alice)).json()["events"]
    assert {(e["repeat"], e["repeat_until"]) for e in listed} == {(None, None)}


async def test_repeating_cannot_end_before_the_event(client):
    alice, _ = await couple(client, timezone="Asia/Tokyo")
    # 23:30 UTC on the 4th is already the 5th in Tokyo, but not where a partner may be.
    late = {"start_at": "2027-01-04T23:30:00Z", "repeat": "daily"}
    assert (await _add(client, alice, **late, repeat_until="2027-01-04")).status_code == 201
    refused = await _add(client, alice, **late, repeat_until="2027-01-03")
    assert refused.status_code == 422
    assert refused.json()["detail"] == "An event can't stop repeating before it starts."
    event = await _add(client, alice, **late, repeat_until="2027-01-05")
    assert event.status_code == 201
    url = f"/calendar/{event.json()['id']}"
    for body in ({"repeat_until": "2027-01-01"}, {"start_at": "2027-02-01T10:00:00Z"}):
        assert (await client.patch(url, json=body, headers=alice)).status_code == 422
    assert (await _add(client, alice, repeat="hourly")).status_code == 422


async def test_old_events_do_not_repeat_after_the_upgrade(client, db):
    alice, _ = await couple(client)
    await _add(client, alice)
    await db.execute("ALTER TABLE calendar_events DROP COLUMN repeat, DROP COLUMN repeat_until")
    await database.pool.expire_connections()
    await run_migrations(database.pool)
    await run_migrations(database.pool)
    event = (await client.get("/calendar", headers=alice)).json()["events"][0]
    assert (event["title"], event["repeat"]) == ("Dinner", None)
    assert await db.fetchval(
        "SELECT COUNT(*) FROM pg_constraint WHERE conrelid = 'calendar_events'::regclass "
        "AND contype = 'c'"
    ) == 1


# ---- Reminders ----
async def _subscribe(client, headers, tz="UTC"):
    await client.post(
        "/push/subscriptions",
        json={"endpoint": "https://fcm.googleapis.com/fcm/send/abc", "p256dh": "k", "auth": "a",
              "timezone": tz, "prompts": False},
        headers=headers,
    )


async def _due(db, at):
    return await reminders.due_reminders(db, at - timedelta(minutes=1), at)


async def test_every_repeat_is_reminded_once(client, db, monkeypatch):
    sent = []

    async def record(_pool, _subscription, payload, ttl):
        sent.append(payload)

    monkeypatch.setattr(reminders, "send_push", record)
    alice, _ = await couple(client, timezone="Asia/Tokyo")
    # The days and times are those that this browser shows.
    await _subscribe(client, alice, tz="America/New_York")
    event = (await _add(
        client, alice, start_at="2027-03-08T23:00:00Z", repeat="weekly",
        repeat_until="2027-03-22", reminder_lead_minutes=1440,
    )).json()
    # Mondays at 18:00 in New York, a day ahead; summer time begins on 14 March.
    # A day is 24 hours here, as on the phone: on the 14th at 18:00 it is already summer.
    for at in (datetime(2027, 3, 7, 23, tzinfo=UTC), datetime(2027, 3, 14, 22, tzinfo=UTC),
               datetime(2027, 3, 14, 22, tzinfo=UTC), datetime(2027, 3, 21, 22, tzinfo=UTC),
               datetime(2027, 3, 28, 22, tzinfo=UTC)):
        await reminders.send_due(database.pool, at - timedelta(minutes=1), at)
    assert [p["tag"] for p in sent] == [f"event-{event['id']}"] * 3


async def test_a_reminder_across_the_change_to_summer_time_is_sent(client, db):
    alice, _ = await couple(client, timezone="Europe/London")
    await _subscribe(client, alice, tz="Europe/London")
    # 28 March, 12:00 in London, where summer time begins that night.
    await _add(client, alice, start_at="2027-03-28T11:00:00Z", reminder_lead_minutes=1440)
    assert len(await _due(db, datetime(2027, 3, 27, 11, tzinfo=UTC))) == 1
    assert await _due(db, datetime(2027, 3, 27, 12, tzinfo=UTC)) == []


async def test_all_day_repeats_follow_the_browsers_midnight(client, db):
    alice, _ = await couple(client, timezone="Africa/Lagos")
    await _subscribe(client, alice, tz="Africa/Lagos")
    # Midnight on 31 January in Lagos.
    await _add(client, alice, start_at="2027-01-30T23:00:00Z", all_day=True, repeat="monthly",
               reminder_lead_minutes=0)
    assert len(await _due(db, datetime(2027, 2, 27, 23, tzinfo=UTC))) == 1  # 28 February
    assert await _due(db, datetime(2027, 2, 28, 23, tzinfo=UTC)) == []
    assert len(await _due(db, datetime(2027, 3, 30, 23, tzinfo=UTC))) == 1
