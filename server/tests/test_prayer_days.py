"""Prayer points per day, and schedules that change."""

from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import database
from db.migrate import run_migrations
from tests.people import alone, couple, join, my_id

LAGOS = ZoneInfo("Africa/Lagos")
EVERY_DAY = [0, 1, 2, 3, 4, 5, 6]


def _today():
    return datetime.now(LAGOS).date()


async def _point(client, headers, title="Health"):
    return (await client.post("/prayer/points", json={"title": title}, headers=headers)).json()["id"]


async def _patch(client, headers, point, **fields):
    resp = await client.patch(f"/prayer/points/{point}", json=fields, headers=headers)
    assert resp.status_code == 200, resp.text
    return resp.json()


async def _points(client, headers):
    return (await client.get("/prayer/points", headers=headers)).json()["points"]


def _ticks(point):
    return point["a_done"], point["b_done"], point["done"], point["days_prayed"]


# ---- Points ----
async def test_a_tick_counts_for_one_day(client, db):
    alice, ben = await couple(client)
    point = await _point(client, alice)
    assert _ticks(await _patch(client, alice, point, done=True)) == (True, False, False, 1)
    assert _ticks(await _patch(client, ben, point, done=True)) == (True, True, True, 1)
    await db.execute("UPDATE prayer_point_days SET day = day - 1")
    for headers, slot in ((alice, "a"), (ben, "b")):
        [listed] = await _points(client, headers)
        assert _ticks(listed) == (False, False, False, 1)
        assert listed["my_slot"] == slot and "done_at" not in listed
    for _ in range(2):  # Ticking twice is the same as once.
        assert _ticks(await _patch(client, ben, point, done=True)) == (False, True, False, 2)
    assert _ticks(await _patch(client, ben, point, done=False)) == (False, False, False, 1)


async def test_someone_alone_is_not_done_for_two(client):
    alice = await alone(client)
    point = await _point(client, alice)
    assert _ticks(await _patch(client, alice, point, done=True)) == (True, False, False, 1)
    ben = await join(client, alice)
    assert _ticks(await _patch(client, ben, point, done=True)) == (True, True, True, 1)


async def test_the_day_is_the_couples(client, db):
    alice, _ = await couple(client, timezone="Pacific/Kiritimati")
    point = await _point(client, alice)
    await _patch(client, alice, point, done=True)
    day = await db.fetchval("SELECT day FROM prayer_point_days")
    assert day == datetime.now(ZoneInfo("Pacific/Kiritimati")).date()


async def test_answered_points_stay_in_the_list(client):
    alice, ben = await couple(client)
    point = await _point(client, alice)
    answered = (await _patch(client, ben, point, answered=True))["answered_at"]
    assert answered
    assert (await _patch(client, ben, point, answered=True, title="Better"))["answered_at"] == answered
    [listed] = await _points(client, alice)
    assert (listed["title"], listed["answered_at"]) == ("Better", answered)
    assert (await _patch(client, alice, point, done=True))["answered_at"] == answered
    assert (await _patch(client, alice, point, answered=False))["answered_at"] is None


async def test_points_of_other_couples_cannot_be_ticked(client, db):
    alice, _ = await couple(client)
    point = await _point(client, alice)
    carol = await alone(client, "Carol")
    for body in ({"done": True}, {"answered": True}):
        resp = await client.patch(f"/prayer/points/{point}", json=body, headers=carol)
        assert resp.status_code == 404
    assert await db.fetchval("SELECT COUNT(*) FROM prayer_point_days") == 0
    empty = await client.patch(f"/prayer/points/{point}", json={}, headers=alice)
    assert empty.status_code == 400


async def test_old_ticks_move_to_their_day_once(client, db):
    alice, ben = await couple(client)
    a, b = await my_id(client, alice), await my_id(client, ben)
    couple_id = await db.fetchval("SELECT id FROM couples")

    async def old(title, **values):
        columns = {"couple_id": couple_id, "author_id": a, "title": title,
                   "created_at": datetime(2026, 5, 1, 12, tzinfo=LAGOS), **values}
        names, marks = ", ".join(columns), ", ".join(f"${i + 1}" for i in range(len(columns)))
        await db.execute(f"INSERT INTO prayer_points ({names}) VALUES ({marks})", *columns.values())

    slots = {"a_user_id": a, "b_user_id": b}
    late = datetime(2026, 6, 2, 0, 30, tzinfo=LAGOS)  # Still 1 June in UTC.
    await old("both", **slots, a_done=True, b_done=True, done_at=late)
    await old("one", **slots, b_done=True)
    await old("none", **slots)
    await old("before slots", done=True, done_at=late)
    # Made while Alice was alone, and ticked by Ben after he joined.
    await old("one slot twice", a_user_id=a, b_user_id=a, b_done=True)

    await run_migrations(database.pool)
    rows = "SELECT p.title, d.user_id, d.day::text FROM prayer_point_days d " \
           "JOIN prayer_points p ON p.id = d.point_id ORDER BY 1, 2"
    moved = [tuple(r) for r in await db.fetch(rows)]
    assert moved == [
        ("before slots", a, "2026-06-02"), ("both", a, "2026-06-02"), ("both", b, "2026-06-02"),
        ("one", b, "2026-05-01"), ("one slot twice", b, "2026-05-01"),
    ]
    points = {p["title"]: p for p in await _points(client, alice)}
    assert _ticks(points["both"]) == (False, False, False, 1)
    assert _ticks(points["none"]) == (False, False, False, 0)

    await db.execute("DELETE FROM prayer_point_days")
    await run_migrations(database.pool)
    assert await db.fetch(rows) == []


# ---- Schedules ----
async def _schedule(client, headers, **fields):
    body = {"title": "Evening", "weekdays": EVERY_DAY, "time": "20:00", **fields}
    return (await client.post("/prayer/schedules", json=body, headers=headers)).json()["id"]


async def _days(client, headers, schedule, back=10, ahead=7):
    resp = await client.get(
        f"/prayer/schedules/{schedule}/occurrences",
        params={"from": str(_today() - timedelta(days=back)),
                "to": str(_today() + timedelta(days=ahead))},
        headers=headers,
    )
    return {o["occurrence_date"]: o for o in resp.json()["occurrences"]}


async def _age(db, schedule, days=30):
    await db.execute(
        "UPDATE prayer_schedules SET counts_from = NOW() - make_interval(days => $2) WHERE id = $1",
        schedule, days,
    )


async def test_days_before_the_schedule_are_left_out(client, db):
    alice, _ = await couple(client)
    schedule = await _schedule(client, alice, time="12:00", grace_minutes=0)
    assert min(await _days(client, alice, schedule)) >= str(_today())
    before = str(_today() - timedelta(days=3))
    confirm = f"/prayer/schedules/{schedule}/occurrences/{before}/confirm"
    await client.post(confirm, headers=alice)
    shown = await _days(client, alice, schedule)
    assert sorted(shown)[0] == before and str(_today() - timedelta(days=2)) not in shown
    await client.delete(confirm, headers=alice)
    assert before not in await _days(client, alice, schedule)


async def test_changing_the_days_keeps_what_was_prayed(client, db):
    alice, ben = await couple(client)
    schedule = await _schedule(client, alice)
    await _age(db, schedule)
    url = f"/prayer/schedules/{schedule}"
    both, one, missed, moved = (str(_today() - timedelta(days=n)) for n in (1, 2, 3, 4))
    for headers in (alice, ben):
        await client.post(f"{url}/occurrences/{both}/confirm", headers=headers)
    await client.post(f"{url}/occurrences/{one}/confirm", headers=ben)
    await client.post(
        f"{url}/occurrences/{moved}/reschedule", json={"to": "2027-01-01T12:00:00Z"}, headers=ben
    )
    assert {both, one, missed, moved} <= set(await _days(client, alice, schedule))

    tomorrow = (_today() + timedelta(days=1)).weekday()
    resp = await client.patch(url, json={"weekdays": [tomorrow]}, headers=ben)
    assert resp.status_code == 200
    assert resp.json() == {
        "id": schedule, "couple_id": resp.json()["couple_id"], "created_by": await my_id(client, alice),
        "title": "Evening", "weekdays": [tomorrow], "time": "20:00", "grace_minutes": 60,
        "reminder_enabled": False,
    }
    shown = await _days(client, alice, schedule)
    assert sorted(shown) == [one, both, str(_today() + timedelta(days=1))]
    assert shown[both]["status"] == "done"
    streak = (await client.get("/prayer/streak", headers=alice)).json()
    assert streak == {"current_streak": 1, "longest_streak": 1}


async def test_only_new_days_or_a_new_time_start_over(client, db):
    alice, _ = await couple(client)
    schedule = await _schedule(client, alice)
    await _age(db, schedule)
    yesterday = str(_today() - timedelta(days=1))

    async def patch(**fields):
        resp = await client.patch(f"/prayer/schedules/{schedule}", json=fields, headers=alice)
        assert resp.status_code == 200, resp.text
        return resp.json()

    assert (await patch(title="Night"))["title"] == "Night"
    assert (await patch(title="Night", weekdays=EVERY_DAY[::-1], time="20:00:00"))["time"] == "20:00"
    assert (await patch())["title"] == "Night"
    assert yesterday in await _days(client, alice, schedule)
    assert (await patch(time="21:30"))["time"] == "21:30"
    assert yesterday not in await _days(client, alice, schedule)


async def test_schedule_changes_are_checked(client):
    alice, _ = await couple(client)
    schedule = await _schedule(client, alice)
    url = f"/prayer/schedules/{schedule}"
    for body in ({"weekdays": []}, {"weekdays": [7]}, {"time": "25:00"}, {"title": ""}):
        assert (await client.patch(url, json=body, headers=alice)).status_code == 422, body
    carol = await alone(client, "Carol")
    assert (await client.patch(url, json={"title": "X"}, headers=carol)).status_code == 404


async def test_old_schedules_count_from_when_they_were_made(client, db):
    alice, _ = await couple(client)
    schedule = await _schedule(client, alice)
    await db.execute("ALTER TABLE prayer_schedules DROP COLUMN counts_from")
    await db.execute("UPDATE prayer_schedules SET created_at = NOW() - INTERVAL '5 days'")
    await database.pool.expire_connections()
    await run_migrations(database.pool)
    await run_migrations(database.pool)
    shown = await _days(client, alice, schedule)
    assert str(_today() - timedelta(days=4)) in shown
    assert str(_today() - timedelta(days=6)) not in shown
    later = await _schedule(client, alice)
    assert min(await _days(client, alice, later)) >= str(_today() - timedelta(days=1))
