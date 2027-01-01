from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import pytest

from streaks import count_streaks

TODAY = date(2026, 3, 10)


def _days(*ago):
    return {TODAY - timedelta(days=n) for n in ago}


@pytest.mark.parametrize(
    "complete, expected",
    [
        (set(), (0, 0)),
        (_days(0), (1, 1)),
        (_days(1, 2), (2, 2)),  # today isn't finished yet, so the streak still stands
        (_days(2, 3), (0, 2)),
        (_days(0, 1, 4, 5, 6), (2, 3)),
        (_days(*range(40)), (40, 40)),
    ],
)
def test_count_streaks(complete, expected):
    assert count_streaks(complete, TODAY) == expected


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def _person(client, email):
    resp = await client.post("/auth/register", json={"email": email, "password": "password123"})
    return resp.json()["user_id"], resp.json()["access_token"]


async def _couple(client, name, timezone="Africa/Lagos"):
    """Alice has the lower user ID, so she holds slot a."""
    alice = await _person(client, f"{name}-a@s.com")
    bob = await _person(client, f"{name}-b@s.com")
    couple = (
        await client.post(
            "/couples",
            json={"name": "Alice", "accent_color": "#adc6ff", "pin_hash": "x", "timezone": timezone},
            headers=_auth(alice[1]),
        )
    ).json()
    await client.post(
        "/couples/join",
        json={"invite_code": couple["invite_code"], "name": "Bob"},
        headers=_auth(bob[1]),
    )
    return couple["id"], alice, bob


async def _post_on(db, couple_id, user_ids, moment):
    for user_id in user_ids:
        await db.execute(
            "INSERT INTO journal_entries (couple_id, author_id, text, created_at) "
            "VALUES ($1, $2, 'x', $3)",
            couple_id, user_id, moment,
        )


async def test_journal_calendar_counts_streaks_across_months(client, db):
    couple_id, alice, bob = await _couple(client, "across")
    now = datetime.now(ZoneInfo("Africa/Lagos"))
    noon = now.replace(hour=12, minute=0)
    for n in range(1, 41):
        await _post_on(db, couple_id, (alice[0], bob[0]), noon - timedelta(days=n))

    streak = (await client.get("/journal/streak", headers=_auth(alice[1]))).json()
    calendar = (await client.get("/journal/streak/calendar", headers=_auth(alice[1]))).json()
    assert streak == {"current_streak": 40, "longest_streak": 40}
    assert calendar["current_streak"] == 40
    assert calendar["longest_streak"] == 40
    assert calendar["total_complete_days"] == 40


async def test_empty_journal_calendar_has_no_longest_streak(client):
    _, alice, _ = await _couple(client, "empty")
    calendar = (await client.get("/journal/streak/calendar", headers=_auth(alice[1]))).json()
    assert calendar["longest_streak"] == 0


async def test_journal_days_follow_the_couples_time_zone(client, db):
    couple_id, alice, bob = await _couple(client, "zone", timezone="Pacific/Auckland")
    # 20:00 UTC on the 1st is already the 2nd in Auckland.
    await _post_on(
        db, couple_id, (alice[0], bob[0]), datetime(2026, 6, 1, 20, tzinfo=ZoneInfo("UTC"))
    )
    calendar = (
        await client.get(
            "/journal/streak/calendar", params={"month": 6, "year": 2026}, headers=_auth(alice[1])
        )
    ).json()
    assert [d["date"] for d in calendar["days"] if d["is_complete"]] == ["2026-06-02"]


async def _plan(client, token, chapters=3):
    return (
        await client.post(
            "/reading/plans",
            json={
                "title": "Ruth", "source_type": "bible", "total_chapters": chapters,
                "start_date": "2026-06-01", "end_date": "2026-06-30",
            },
            headers=_auth(token),
        )
    ).json()["id"]


async def test_reading_day_is_the_day_the_second_partner_finished(client, db):
    _, alice, bob = await _couple(client, "second")
    plan = await _plan(client, alice[1])
    url = f"/reading/plans/{plan}/chapters/1/confirm"
    await client.post(url, headers=_auth(alice[1]))
    await db.execute(
        "UPDATE reading_chapters SET confirmed_at = NOW() - INTERVAL '5 days' "
        "WHERE plan_id = $1 AND confirmed_at IS NOT NULL", plan,
    )
    await client.post(url, headers=_auth(bob[1]))
    streak = (await client.get("/reading/streak", headers=_auth(alice[1]))).json()
    assert streak["current_streak"] == 1

    # Ticking again later doesn't move the day.
    await db.execute(
        "UPDATE reading_chapters SET confirmed_at = NOW() - INTERVAL '5 days' WHERE plan_id = $1", plan
    )
    await client.post(url, headers=_auth(bob[1]))
    streak = (await client.get("/reading/streak", headers=_auth(alice[1]))).json()
    assert streak == {"current_streak": 0, "longest_streak": 1}


@pytest.mark.parametrize("creator", [0, 1])
async def test_ticks_made_before_the_partner_joined_still_belong_to_their_owner(client, creator):
    """Slots go by user ID, so the creator can be on either side once someone joins."""
    people = [await _person(client, f"early{creator}-{n}@s.com") for n in "ab"]
    first, second = people[creator], people[1 - creator]
    code = (
        await client.post(
            "/couples",
            json={"name": "First", "accent_color": "#adc6ff", "pin_hash": "x"},
            headers=_auth(first[1]),
        )
    ).json()["invite_code"]

    plan = await _plan(client, first[1])
    point = (
        await client.post("/prayer/points", json={"title": "P"}, headers=_auth(first[1]))
    ).json()["id"]
    sched = (
        await client.post(
            "/prayer/schedules",
            json={"title": "S", "weekdays": [0, 1, 2, 3, 4, 5, 6], "time": "07:00"},
            headers=_auth(first[1]),
        )
    ).json()["id"]
    today = datetime.now(ZoneInfo("Africa/Lagos")).date().isoformat()
    chapter_url = f"/reading/plans/{plan}/chapters/1/confirm"
    prayer_url = f"/prayer/schedules/{sched}/occurrences/{today}/confirm"
    await client.post(chapter_url, headers=_auth(first[1]))
    await client.post(prayer_url, headers=_auth(first[1]))
    await client.patch(f"/prayer/points/{point}", json={"done": True}, headers=_auth(first[1]))

    await client.post(
        "/couples/join", json={"invite_code": code, "name": "Second"}, headers=_auth(second[1])
    )

    def mine(item):
        return item[f"{item['my_slot']}_done"]

    for person, ticked in ((first, True), (second, False)):
        headers = _auth(person[1])
        chapter = (await client.get(f"/reading/plans/{plan}", headers=headers)).json()["chapters"][0]
        points = (await client.get("/prayer/points", headers=headers)).json()["points"]
        occurrences = (
            await client.get(
                f"/prayer/schedules/{sched}/occurrences",
                params={"from": today, "to": today}, headers=headers,
            )
        ).json()["occurrences"]
        assert [mine(chapter), mine(points[0]), mine(occurrences[0])] == [ticked] * 3

    await client.post(chapter_url, headers=_auth(second[1]))
    await client.post(prayer_url, headers=_auth(second[1]))
    for area in ("reading", "prayer"):
        streak = (await client.get(f"/{area}/streak", headers=_auth(first[1]))).json()
        assert streak["current_streak"] == 1, area


async def test_a_new_partner_does_not_inherit_ticks(client):
    _, alice, bob = await _couple(client, "inherit")
    plan = await _plan(client, alice[1])
    for person, chapter in ((alice, 1), (bob, 1), (bob, 2), (alice, 3)):
        await client.post(
            f"/reading/plans/{plan}/chapters/{chapter}/confirm", headers=_auth(person[1])
        )
    await client.delete("/couples/me", headers=_auth(bob[1]))
    code = (await client.get("/couples/me", headers=_auth(alice[1]))).json()["couple"]["invite_code"]
    carol = await _person(client, "inherit-c@s.com")
    await client.post(
        "/couples/join", json={"invite_code": code, "name": "Carol"}, headers=_auth(carol[1])
    )
    chapters = (await client.get(f"/reading/plans/{plan}", headers=_auth(carol[1]))).json()["chapters"]
    assert chapters[0]["status"] == "done"  # finished together stays finished
    assert [(c["a_done"], c["b_done"]) for c in chapters[1:]] == [(False, False), (True, False)]


async def test_startup_repairs_rows_made_before_the_partner_joined(client, db):
    import database
    from db.migrate import run_migrations

    _, alice, bob = await _couple(client, "repair")
    plan = await _plan(client, alice[1])
    for person in (alice, bob):
        await client.post(f"/reading/plans/{plan}/chapters/1/confirm", headers=_auth(person[1]))
    await db.execute("UPDATE reading_chapters SET b_user_id = a_user_id WHERE plan_id = $1", plan)
    await run_migrations(database.pool)
    streak = (await client.get("/reading/streak", headers=_auth(alice[1]))).json()
    assert streak["current_streak"] == 1
