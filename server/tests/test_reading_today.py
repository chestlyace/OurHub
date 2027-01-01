"""Where a plan starts in the Bible, what is due today and what is behind."""

from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import pytest

import database
from db.migrate import run_migrations
from reading.bible import reference
from tests.people import alone, couple, join

TODAY = datetime.now(ZoneInfo("Africa/Lagos")).date()


async def _plan(client, headers, start=-2, end=2, **fields):
    body = {"title": "John", "source_type": "bible", "total_chapters": 5,
            "start_date": str(TODAY + timedelta(days=start)),
            "end_date": str(TODAY + timedelta(days=end)), **fields}
    return await client.post("/reading/plans", json=body, headers=headers)


async def _plans(client, headers):
    return (await client.get("/reading/plans", headers=headers)).json()["plans"]


async def _tick(client, headers, plan, chapter):
    resp = await client.post(f"/reading/plans/{plan}/chapters/{chapter}/confirm", headers=headers)
    assert resp.status_code == 200


@pytest.mark.parametrize(
    "chapter, expected",
    [(1, "Genesis, chapter 1"), (50, "Genesis, chapter 50"), (51, "Exodus, chapter 1"),
     (929, "Malachi, chapter 4"), (930, "Matthew, chapter 1"), (1167, "Jude, chapter 1"),
     (1189, "Revelation, chapter 22")],
)
def test_reference(chapter, expected):
    assert reference(chapter) == expected


async def test_today_and_behind_are_the_readers_own(client):
    alice, ben = await couple(client)
    created = (await _plan(client, alice)).json()
    plan = created["id"]
    assert [c["chapter_number"] for c in created["today"]] == [3] and created["behind"] == 2
    await _tick(client, alice, plan, 1)
    await _tick(client, alice, plan, 3)
    other = (await _plan(client, alice, start=1, end=5)).json()["id"]

    mine = {p["id"]: p for p in await _plans(client, alice)}
    theirs = {p["id"]: p for p in await _plans(client, ben)}
    assert (mine[plan]["behind"], theirs[plan]["behind"]) == (1, 2)
    assert (mine[other]["behind"], mine[other]["today"]) == (0, [])
    chapter = mine[plan]["today"][0]
    assert (chapter["a_done"], chapter["b_done"], chapter["my_slot"]) == (True, False, "a")
    assert theirs[plan]["today"][0]["my_slot"] == "b"

    detail = (await client.get(f"/reading/plans/{plan}", headers=alice)).json()
    assert detail["today"] == [detail["chapters"][2]] and detail["behind"] == 1


async def test_moved_chapters_count_on_their_new_day(client):
    alice, _ = await couple(client)
    plan = (await _plan(client, alice)).json()["id"]
    for chapter, days in ((1, 0), (2, 3), (4, -1)):
        await client.post(
            f"/reading/plans/{plan}/chapters/{chapter}/reschedule",
            json={"to": str(TODAY + timedelta(days=days))}, headers=alice,
        )
    [listed] = await _plans(client, alice)
    assert [c["chapter_number"] for c in listed["today"]] == [1, 3] and listed["behind"] == 1


async def test_chapters_finished_with_an_earlier_partner_are_not_behind(client):
    alice, ben = await couple(client)
    plan = (await _plan(client, alice)).json()["id"]
    for headers in (alice, ben):
        await _tick(client, headers, plan, 1)
    await client.delete("/couples/me", headers=ben)
    carol = await join(client, alice, "Carol")
    assert (await _plans(client, carol))[0]["behind"] == 1


async def test_first_chapter_is_saved_and_checked(client):
    alice, _ = await couple(client)
    john = 998  # John 1
    created = await _plan(client, alice, first_chapter=john)
    assert created.status_code == 201 and created.json()["first_chapter"] == john
    url = f"/reading/plans/{created.json()['id']}"

    async def patch(**fields):
        resp = await client.patch(url, json=fields, headers=alice)
        return resp.status_code, resp.json().get("first_chapter")

    assert await patch(title="John again") == (200, john)
    assert await patch(first_chapter=1185) == (200, 1185)
    assert await patch(total_chapters=6) == (422, None)
    assert await patch(first_chapter=1186) == (422, None)
    assert await patch(first_chapter=None) == (200, None)
    assert await patch(first_chapter=1) == (200, 1)
    assert await patch(source_type="book") == (200, None)
    for bad in (0, 1190):
        assert (await _plan(client, alice, first_chapter=bad)).status_code == 422
    past = await _plan(client, alice, first_chapter=1186)
    assert past.status_code == 422 and past.json()["detail"] == "That goes past the end of the Bible."
    book = await _plan(client, alice, source_type="book", first_chapter=5)
    assert book.json()["first_chapter"] is None


async def test_old_plans_start_at_genesis_only_when_they_are_the_whole_bible(client, db):
    alice = await alone(client)
    await _plan(client, alice, title="Whole", total_chapters=1189)
    await _plan(client, alice, title="Part")
    await _plan(client, alice, title="Long book", source_type="book", total_chapters=1189)
    await db.execute("ALTER TABLE reading_plans DROP COLUMN first_chapter")
    await database.pool.expire_connections()
    await run_migrations(database.pool)
    await run_migrations(database.pool)
    starts = {p["title"]: p["first_chapter"] for p in await _plans(client, alice)}
    assert starts == {"Whole": 1, "Part": None, "Long book": None}
