import asyncio
from datetime import date
from zoneinfo import ZoneInfo

import pytest

import database
from db.migrate import run_migrations
from journal import media
from tests.people import alone, couple, my_id
from wallpapers import store
from wallpapers.starters import STARTERS
from wallpapers.store import change_times, purge_removed, steps_between

SATURDAY = date(2027, 1, 2)


@pytest.fixture
def day(monkeypatch):
    """Sets what day it is for every couple."""

    def set_day(value):
        async def today(_db, _couple_id):
            return value

        monkeypatch.setattr(store, "couple_today", today)

    set_day(SATURDAY)
    return set_day


@pytest.fixture
def deleted(monkeypatch):
    """Photos that were deleted from Cloudinary, and whether that works."""

    class Deleted(list):
        works = True

    refs = Deleted()

    async def delete(photos):
        if refs.works:
            refs.extend(photos)
        return refs.works

    monkeypatch.setattr(media, "delete_photos", delete)
    return refs


async def _get(client, headers):
    resp = await client.get("/wallpapers", headers=headers)
    assert resp.status_code == 200, resp.text
    return resp.json()


async def _patch(client, headers, path="/wallpapers", **body):
    resp = await client.patch(path, json=body, headers=headers)
    assert resp.status_code == 200, resp.text
    return resp.json()


async def _ref(client, headers, n):
    couple_id = (await client.get("/couples/me", headers=headers)).json()["couple"]["id"]
    return f"twofold/{couple_id}/{n:032x}"


async def _add(client, headers, *numbers):
    pictures = [{"ref": await _ref(client, headers, n), "min_dim": 73} for n in numbers]
    return await client.post("/wallpapers", json={"pictures": pictures}, headers=headers)


def _shown(state):
    """The place of today's picture in the gallery."""
    return [p["id"] for p in state["pictures"]].index(state["current_id"])


def test_steps():
    sunday, monday = date(2027, 1, 3), date(2027, 1, 4)
    assert steps_between(SATURDAY, monday, "daily") == 2
    assert steps_between(SATURDAY, sunday, "weekly") == 0
    assert steps_between(SATURDAY, monday, "weekly") == 1
    assert steps_between(SATURDAY, monday, "never") == 0
    # The couple's clock went back.
    assert steps_between(monday, SATURDAY, "daily") == 0


def test_change_times_follow_summer_time():
    times = change_times(date(2027, 3, 27), "daily", ZoneInfo("Europe/Berlin"), 3)
    assert [t.isoformat() for t in times] == [
        "2027-03-27T23:00:00+00:00",
        "2027-03-28T22:00:00+00:00",
        "2027-03-29T22:00:00+00:00",
    ]
    weekly = change_times(SATURDAY, "weekly", ZoneInfo("UTC"), 2)
    assert [t.date() for t in weekly] == [date(2027, 1, 4), date(2027, 1, 11)]


async def test_a_new_couple_has_six_pictures_and_a_plain_background(client):
    alice, ben = await couple(client)
    state = await _get(client, alice)
    assert [p["ref"] for p in state["pictures"]] == list(STARTERS)
    assert (state["current_id"], state["every"], state["changes"]) == (None, "never", [])
    assert await _get(client, ben) == state


async def test_older_couples_get_the_pictures_once(client, db):
    alice, _ = await couple(client)
    await db.execute("DELETE FROM couple_wallpaper")
    await db.execute("DELETE FROM wallpapers")
    for _ in range(2):
        await run_migrations(database.pool)
        assert len((await _get(client, alice))["pictures"]) == 6
    first = (await _get(client, alice))["pictures"][0]["id"]
    await client.delete(f"/wallpapers/{first}", headers=alice)
    await run_migrations(database.pool)
    assert len((await _get(client, alice))["pictures"]) == 5


async def test_it_changes_daily_and_starts_again_after_the_last(client, day):
    alice, ben = await couple(client)
    state = await _patch(client, alice, every="daily")
    assert _shown(state) == 0 and len(state["changes"]) == 30
    # Midnight in Lagos.
    assert state["changes"][0] == "2027-01-02T23:00:00Z"
    day(date(2027, 1, 4))
    assert _shown(await _get(client, ben)) == 2
    day(date(2027, 1, 8))
    assert _shown(await _get(client, ben)) == 0


async def test_it_changes_weekly_on_monday(client, day):
    alice, _ = await couple(client)
    await _patch(client, alice, every="weekly")
    day(date(2027, 1, 3))
    assert _shown(await _get(client, alice)) == 0
    day(date(2027, 1, 4))
    assert _shown(await _get(client, alice)) == 1
    day(date(2027, 1, 10))
    assert _shown(await _get(client, alice)) == 1


async def test_changing_the_gallery_keeps_todays_picture(client, day):
    alice, ben = await couple(client)
    await _patch(client, alice, every="daily")
    day(date(2027, 1, 4))
    current = (await _get(client, alice))["current_id"]

    added = await _add(client, ben, 1)
    assert added.status_code == 201 and added.json()["current_id"] == current
    picture = added.json()["pictures"][-1]
    assert picture["added_by"] == await my_id(client, ben)
    assert (picture["dim"], picture["min_dim"], picture["min_dim_light"]) == (20, 73, 40)

    ids = [p["id"] for p in added.json()["pictures"]]
    wanted = list(reversed(ids))
    ordered = (await client.put("/wallpapers/order", json={"ids": wanted}, headers=ben)).json()
    assert [p["id"] for p in ordered["pictures"]] == wanted
    assert ordered["current_id"] == current

    path = f"/wallpapers/{current}"
    adjusted = await _patch(client, alice, path, dim=55, focus_y=-1)
    assert adjusted["current_id"] == current
    mine = next(p for p in adjusted["pictures"] if p["id"] == current)
    assert (mine["dim"], mine["focus_x"], mine["focus_y"]) == (55, 0, -1)

    day(date(2027, 1, 5))
    assert (await _get(client, alice))["current_id"] == wanted[wanted.index(current) + 1]


async def test_an_order_from_before_another_change_loses_nothing(client):
    alice, ben = await couple(client)
    ids = [p["id"] for p in (await _get(client, alice))["pictures"]]
    new = (await _add(client, ben, 1)).json()["pictures"][-1]["id"]
    await client.delete(f"/wallpapers/{ids[0]}", headers=ben)
    ordered = await client.put(
        "/wallpapers/order", json={"ids": [ids[5], *ids[:5], ids[5], 2**70]}, headers=alice
    )
    assert [p["id"] for p in ordered.json()["pictures"]] == [ids[5], *ids[1:5], new]


async def test_choosing_and_going_back_to_plain(client):
    alice, ben = await couple(client)
    third = (await _get(client, alice))["pictures"][2]["id"]
    assert (await _patch(client, alice, current_id=third))["changes"] == []
    assert (await _get(client, ben))["current_id"] == third
    # Not naming it leaves it.
    assert (await _patch(client, ben, every="daily"))["current_id"] == third
    plain = await _patch(client, ben, current_id=None)
    assert plain["current_id"] is None and plain["changes"] == []


async def test_removing_todays_picture_shows_the_next(client):
    alice, _ = await couple(client)
    ids = [p["id"] for p in (await _get(client, alice))["pictures"]]
    await _patch(client, alice, current_id=ids[5])
    after = await client.delete(f"/wallpapers/{ids[5]}", headers=alice)
    assert after.json()["current_id"] == ids[0]
    for wallpaper_id in ids[:5]:
        after = await client.delete(f"/wallpapers/{wallpaper_id}", headers=alice)
    assert after.json() == {"current_id": None, "every": "never", "changes": [], "pictures": []}
    assert (await _patch(client, alice, every="daily"))["current_id"] is None


async def test_removed_photos_are_deleted_even_if_it_fails_at_first(client, db, deleted):
    alice, _ = await couple(client)
    state = (await _add(client, alice, 1)).json()
    builtin, photo = state["pictures"][0], state["pictures"][-1]
    await client.delete(f"/wallpapers/{builtin['id']}", headers=alice)
    assert deleted == []

    deleted.works = False
    await client.delete(f"/wallpapers/{photo['id']}", headers=alice)
    assert len((await _get(client, alice))["pictures"]) == 5
    assert deleted == []
    deleted.works = True
    await purge_removed(database.pool)
    assert deleted == [photo["ref"]]
    assert await db.fetchval("SELECT COUNT(*) FROM wallpapers") == 5


async def test_the_photos_go_with_the_couple(client, deleted):
    alice, ben = await couple(client)
    ref = (await _add(client, alice, 1)).json()["pictures"][-1]["ref"]
    await client.delete("/couples/me", headers=alice)
    assert len((await _get(client, ben))["pictures"]) == 7
    assert deleted == []
    await client.delete("/couples/me", headers=ben)
    assert deleted == [ref]


async def test_only_their_own_photos_can_be_added(client):
    alice, _ = await couple(client)
    carol = await alone(client, "Carol")
    sent = await _ref(client, alice, 5)
    await client.post("/journal/entries", json={"text": "", "image_urls": [sent]}, headers=alice)
    for ref in (await _ref(client, carol, 1), "builtin:dusk", "builtin:nope", sent):
        resp = await client.post("/wallpapers", json={"pictures": [{"ref": ref}]}, headers=alice)
        assert resp.status_code == 422, ref


async def test_another_couple_can_change_nothing(client):
    alice, _ = await couple(client)
    carol = await alone(client, "Carol")
    theirs = (await _get(client, alice))["pictures"][0]["id"]
    path = f"/wallpapers/{theirs}"
    assert (await client.patch(path, json={"dim": 50}, headers=carol)).status_code == 404
    assert (await client.delete(path, headers=carol)).status_code == 404
    use = {"current_id": theirs}
    assert (await client.patch("/wallpapers", json=use, headers=carol)).status_code == 404
    assert (await _get(client, alice))["pictures"][0]["dim"] == 20


async def test_the_gallery_has_a_limit(client):
    alice, _ = await couple(client)
    for start in (0, 10):
        assert (await _add(client, alice, *range(start, start + 10))).status_code == 201
    assert (await _add(client, alice, *range(20, 25))).status_code == 409
    assert (await _add(client, alice, *range(20, 24))).status_code == 201
    assert (await _add(client, alice, 30)).json()["detail"] == "The gallery is full (30 pictures)."


async def test_both_can_add_at_the_same_time(client, db):
    alice, ben = await couple(client)
    answers = await asyncio.gather(_add(client, alice, 1), _add(client, ben, 2))
    assert [a.status_code for a in answers] == [201, 201]
    assert len((await _get(client, alice))["pictures"]) == 8
    assert await db.fetchval("SELECT COUNT(DISTINCT position) FROM wallpapers") == 8


async def test_the_export_names_them(client):
    alice, _ = await couple(client)
    await _add(client, alice, 1)
    data = (await client.get("/auth/export", headers=alice)).json()
    assert data["wallpapers"] == [*STARTERS, await _ref(client, alice, 1)]
