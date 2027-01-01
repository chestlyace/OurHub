from datetime import datetime
from zoneinfo import ZoneInfo

import pytest

from journal import router
from tests.people import alone, couple, my_id

LAGOS = ZoneInfo("Africa/Lagos")


@pytest.fixture
def now(monkeypatch):
    """Sets what the journal takes for the present."""
    def at(*moment):
        class Fixed(datetime):
            @classmethod
            def now(cls, tz=None):
                return datetime(*moment, tzinfo=LAGOS).astimezone(tz)

        monkeypatch.setattr(router, "datetime", Fixed)

    return at


async def _wrote(client, db, headers, moment, text="", **values):
    entry = await client.post(
        "/journal/entries", json={"text": text, "mood": values.pop("mood", None) or "calm"},
        headers=headers,
    )
    entry_id = entry.json()["id"]
    await db.execute(
        "UPDATE journal_entries SET created_at = $2, mood = CASE WHEN $3 THEN mood END, "
        "image_urls = $4 WHERE id = $1",
        entry_id, datetime(*moment, tzinfo=LAGOS), values.get("keep_mood", True),
        values.get("images", []),
    )
    return entry_id


async def _memories(client, headers):
    resp = await client.get("/journal/memories", headers=headers)
    assert resp.status_code == 200
    return resp.json()["entries"]


async def test_memories_are_from_this_day_in_earlier_years(client, db, now):
    alice, ben = await couple(client)
    early = await _wrote(client, db, alice, (2025, 3, 10, 0, 15), "Just after midnight")
    photo = await _wrote(client, db, ben, (2026, 3, 10, 12), images=["https://x/a.jpg"])
    await _wrote(client, db, ben, (2026, 3, 10, 13))  # Only a mood.
    await _wrote(client, db, ben, (2026, 3, 11, 0, 15), "The day after")
    await _wrote(client, db, ben, (2027, 3, 10, 7), "This year")
    gone = await _wrote(client, db, alice, (2026, 3, 10, 9), "Deleted")
    await client.delete(f"/journal/entries/{gone}", headers=alice)
    carol = await alone(client, "Carol")
    await _wrote(client, db, carol, (2026, 3, 10, 9), "Not yours")

    now(2027, 3, 10, 8)
    found = await _memories(client, alice)
    assert [e["id"] for e in found] == [photo, early]
    assert found[1] == (await client.get(f"/journal/entries/{early}", headers=alice)).json()
    now(2027, 3, 12, 8)
    assert await _memories(client, alice) == []


async def test_leap_days_are_remembered_every_year(client, db, now):
    alice = await alone(client)
    leap = await _wrote(client, db, alice, (2024, 2, 29, 12), "Leap")
    for day, found in (((2027, 2, 28), [leap]), ((2027, 3, 1), []),
                       ((2028, 2, 28), []), ((2028, 2, 29), [leap])):
        now(*day, 12)
        assert [e["id"] for e in await _memories(client, alice)] == found, day


async def test_at_most_twenty_memories(client, db, now):
    alice = await alone(client)
    for minute in range(22):
        await _wrote(client, db, alice, (2026, 3, 10, 12, minute), str(minute))
    now(2027, 3, 10, 8)
    assert [e["text"] for e in await _memories(client, alice)] == [str(n) for n in range(21, 1, -1)]


async def test_moods_of_a_month(client, db, now):
    alice, ben = await couple(client)
    first = await _wrote(client, db, alice, (2026, 3, 1, 0, 10), mood="happy")
    last = await _wrote(client, db, ben, (2026, 3, 31, 23, 50), "With words", mood="tired")
    await _wrote(client, db, ben, (2026, 4, 1, 0, 10), mood="later")
    await _wrote(client, db, ben, (2026, 3, 5, 12), "No mood", keep_mood=False)
    gone = await _wrote(client, db, ben, (2026, 3, 6, 12), mood="deleted")
    await client.delete(f"/journal/entries/{gone}", headers=ben)
    now(2026, 4, 2, 12)
    resp = await client.get("/journal/moods", params={"month": 3, "year": 2026}, headers=alice)
    assert resp.json() == {"moods": [
        {"day": "2026-03-01", "user_id": await my_id(client, alice), "mood": "happy",
         "entry_id": first},
        {"day": "2026-03-31", "user_id": await my_id(client, ben), "mood": "tired",
         "entry_id": last},
    ]}
    current = (await client.get("/journal/moods", headers=alice)).json()["moods"]
    assert [m["mood"] for m in current] == ["later"]
    for path in ("/journal/moods", "/journal/memories"):
        assert (await client.get(path)).status_code == 401
    wrong = await client.get("/journal/moods", params={"month": 13}, headers=alice)
    assert wrong.status_code == 422
