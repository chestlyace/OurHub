from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from questions.bank import QUESTIONS, question_of
from tests.people import alone, couple, join

TODAY = datetime.now(ZoneInfo("Africa/Lagos")).date()


async def _today(client, headers):
    resp = await client.get("/questions/today", headers=headers)
    assert resp.status_code == 200
    return resp.json()


async def _answer(client, headers, text, **fields):
    return await client.put("/questions/today", json={"text": text, **fields}, headers=headers)


def test_every_question_comes_once_before_any_returns():
    assert len(set(QUESTIONS)) == len(QUESTIONS) >= 120
    days = [date(2027, 1, 1) + timedelta(days=n) for n in range(len(QUESTIONS))]
    assert {question_of(7, day) for day in days} == set(QUESTIONS)
    assert [question_of(7, d) for d in days[:9]] == [question_of(7, d) for d in days[:9]]
    assert [question_of(7, d) for d in days[:9]] != [question_of(8, d) for d in days[:9]]


async def test_the_partners_answer_shows_only_after_your_own(client):
    alice, ben = await couple(client)
    asked = await _today(client, alice)
    assert asked == {"day": str(TODAY), "question": asked["question"], "my_answer": None,
                     "partner_answer": None, "partner_answered": False}
    assert await _today(client, ben) == asked

    sent = await _answer(client, alice, "  Alice's words \n")
    assert sent.status_code == 200
    assert sent.json() == {**asked, "my_answer": "Alice's words"}
    hidden = await client.get("/questions/today", headers=ben)
    assert hidden.json() == {**asked, "partner_answered": True}
    assert "words" not in hidden.text

    assert (await _answer(client, alice, "Alice's better words")).json()["my_answer"] == (
        "Alice's better words"
    )
    both = (await _answer(client, ben, "Ben's words")).json()
    assert both == {**asked, "my_answer": "Ben's words", "partner_answer": "Alice's better words",
                    "partner_answered": True}
    assert (await _today(client, alice))["partner_answer"] == "Ben's words"
    for headers in (alice, ben):
        assert (await _answer(client, headers, "Changed my mind")).status_code == 409
    assert await _today(client, ben) == both


async def test_answers_are_checked(client):
    alice = await alone(client)
    for text in ("", "   ", "\u0000", "x" * 2001):
        assert (await _answer(client, alice, text)).status_code == 422
    assert (await _answer(client, alice, "x" * 2000)).status_code == 200
    yesterday = str(TODAY - timedelta(days=1))
    assert (await _answer(client, alice, "Late", day=yesterday)).status_code == 409
    assert (await _answer(client, alice, "On time", day=str(TODAY))).status_code == 200
    for method, path in (("GET", "/questions/today"), ("GET", "/questions"),
                         ("PUT", "/questions/today")):
        assert (await client.request(method, path)).status_code == 401


async def test_earlier_days_never_show_what_you_did_not_answer(client, db):
    alice, ben = await couple(client)
    await _answer(client, alice, "A1")
    await _answer(client, ben, "B1")
    await db.execute("UPDATE daily_answers SET day = day - 2")
    await _answer(client, ben, "Only Ben's")
    await db.execute("UPDATE daily_answers SET day = day - 1 WHERE text = 'Only Ben''s'")
    await _answer(client, alice, "Today's")

    async def earlier(headers, **params):
        resp = await client.get("/questions", params=params, headers=headers)
        found = [(q["day"], q["my_answer"], q["partner_answer"]) for q in resp.json()["questions"]]
        return found, resp.json()["has_more"], resp.text

    first, second = str(TODAY - timedelta(days=2)), str(TODAY - timedelta(days=1))
    mine, more, text = await earlier(alice)
    assert mine == [(first, "A1", "B1")] and more is False and "Only Ben" not in text
    assert (await earlier(ben))[0] == [(second, "Only Ben's", None), (first, "B1", "A1")]
    assert (await earlier(ben, before=second))[0] == [(first, "B1", "A1")]
    assert (await earlier(alice, before=str(TODAY + timedelta(days=9))))[0] == mine


async def test_earlier_days_come_in_pages(client, db):
    alice = await alone(client)
    await _answer(client, alice, "x")
    await db.execute(
        "INSERT INTO daily_answers (couple_id, day, user_id, question, text) "
        "SELECT couple_id, day - n, user_id, question, text "
        "FROM daily_answers, generate_series(1, 35) n"
    )
    page = (await client.get("/questions", headers=alice)).json()
    assert len(page["questions"]) == 30 and page["has_more"] is True
    rest = (
        await client.get("/questions", params={"before": page["questions"][-1]["day"]}, headers=alice)
    ).json()
    assert len(rest["questions"]) == 5 and rest["has_more"] is False


async def test_a_new_partner_does_not_see_the_earlier_ones_answers(client, db):
    alice, ben = await couple(client)
    for headers in (alice, ben):
        await _answer(client, headers, "Between us")
    await client.delete("/couples/me", headers=ben)
    carol = await join(client, alice, "Carol")
    seen = await _today(client, carol)
    assert seen["partner_answered"] is True and seen["partner_answer"] is None
    assert (await _answer(client, carol, "Hi")).json()["partner_answer"] == "Between us"  # Alice's
    mine = await _today(client, alice)
    assert mine["partner_answer"] == "Hi"
    await db.execute("UPDATE daily_answers SET day = day - 1, text = text || '!'")
    earlier = (await client.get("/questions", headers=carol)).json()["questions"]
    assert [(q["my_answer"], q["partner_answer"]) for q in earlier] == [("Hi!", "Between us!")]


async def test_the_question_stays_as_it_was_asked(client, db):
    alice, ben = await couple(client)
    await _answer(client, alice, "x")
    await db.execute("UPDATE daily_answers SET question = 'From an older list?'")
    assert (await _today(client, ben))["question"] == "From an older list?"
    assert (await _answer(client, ben, "y")).json()["question"] == "From an older list?"
    assert await db.fetchval("SELECT COUNT(DISTINCT question) FROM daily_answers") == 1


async def test_other_couples_answer_their_own(client):
    alice = await alone(client)
    await _answer(client, alice, "Private")
    carol = await alone(client, "Carol")
    other = await client.get("/questions/today", headers=carol)
    assert other.json()["partner_answered"] is False and "Private" not in other.text
