import asyncio

import pytest_asyncio
from fastapi import WebSocketDisconnect

import database
from auth.security import create_refresh_token
from config import settings
from journal import live


class FakeSocket:
    """The parts of a browser's connection that the endpoint uses."""

    def __init__(self, first_message=None):
        self.sent = asyncio.Queue()
        self.incoming = asyncio.Queue()
        self.close_code = None
        if first_message is not None:
            self.incoming.put_nowait(first_message)

    async def accept(self):
        pass

    async def receive_json(self):
        message = await self.incoming.get()
        if message is None:
            raise WebSocketDisconnect()
        return message

    async def send_json(self, data):
        await self.sent.put(data)

    async def close(self, code=1000, reason=None):
        self.close_code = code
        self.incoming.put_nowait(None)

    async def next(self, kind):
        while True:
            message = await asyncio.wait_for(self.sent.get(), 5)
            if message["type"] == kind:
                return message

    def waiting(self):
        """The kinds of messages that arrived and were not read yet."""
        return [self.sent.get_nowait()["type"] for _ in range(self.sent.qsize())]


@pytest_asyncio.fixture
async def listener():
    host = await database.pool.fetchval("SELECT current_database()")
    task = asyncio.create_task(
        live.run_listener(settings.database_url.rsplit("/", 1)[0] + "/" + host)
    )
    for _ in range(100):
        if live.listening.is_set():
            break
        await asyncio.sleep(0.02)
    yield
    task.cancel()


async def _couple(client, name):
    token = (
        await client.post(
            "/auth/register", json={"email": f"{name}@live.com", "password": "password123"}
        )
    ).json()["access_token"]
    await client.post(
        "/couples",
        json={"name": name, "accent_color": "#adc6ff", "pin_hash": "x"},
        headers={"Authorization": f"Bearer {token}"},
    )
    return token


async def test_many_open_connections_leave_the_database_available(client, listener):
    token = await _couple(client, "many")
    other = await _couple(client, "other")
    sockets = [FakeSocket({"token": token}) for _ in range(15)]
    outsider = FakeSocket({"token": other})
    tasks = [asyncio.create_task(live.ws_journal(s)) for s in (*sockets, outsider)]
    try:
        for socket in (*sockets, outsider):
            await socket.next("ready")
            await socket.next("presence")
        created = await asyncio.wait_for(
            client.post(
                "/journal/entries", json={"text": "Hi"}, headers={"Authorization": f"Bearer {token}"}
            ),
            5,
        )
        for socket in sockets:
            assert (await socket.next("entry"))["entry"] == created.json()
        assert outsider.sent.empty()
    finally:
        for socket in (*sockets, outsider):
            socket.incoming.put_nowait(None)
        await asyncio.wait_for(asyncio.gather(*tasks), 5)
    assert not live.connections


async def test_connection_needs_a_valid_access_token(client):
    for first in ({"token": "nonsense"}, {}, [], {"token": create_refresh_token(1)}):
        socket = FakeSocket(first)
        await asyncio.wait_for(live.ws_journal(socket), 5)
        assert socket.close_code == 4001, first


async def test_silent_connection_is_closed(client, monkeypatch):
    monkeypatch.setattr(live, "AUTH_TIMEOUT", 0.05)
    socket = FakeSocket()
    await asyncio.wait_for(live.ws_journal(socket), 5)
    assert socket.close_code == 4001


async def _pair(client, name):
    """Two partners with open connections, and the couple's tokens."""
    alice = await _couple(client, name)
    code = (await client.get("/couples/me", headers=_auth(alice))).json()["couple"]["invite_code"]
    bob = (
        await client.post(
            "/auth/register", json={"email": f"{name}-b@live.com", "password": "password123"}
        )
    ).json()["access_token"]
    await client.post("/couples/join", json={"invite_code": code, "name": "B"}, headers=_auth(bob))
    sockets = [FakeSocket({"token": alice}), FakeSocket({"token": bob})]
    tasks = []
    for socket in sockets:
        tasks.append(asyncio.create_task(live.ws_journal(socket)))
        await socket.next("presence")
    return alice, bob, *sockets, tasks


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


async def _hang_up(sockets, tasks):
    for socket in sockets:
        socket.incoming.put_nowait(None)
    await asyncio.wait_for(asyncio.gather(*tasks), 5)


async def test_changes_arrive_whole_and_in_order(client, listener):
    alice, bob, a, b, tasks = await _pair(client, "order")
    try:
        ids = []
        for n in range(5):
            sent = await client.post(
                "/journal/entries", json={"text": f"{n}"}, headers=_auth(alice)
            )
            ids.append(sent.json()["id"])
        await client.delete(f"/journal/entries/{ids[0]}", headers=_auth(alice))
        got = [(await b.next("entry"))["entry"] for _ in range(6)]
        assert [e["rev"] for e in got] == [1, 2, 3, 4, 5, 6]
        assert got[-1]["id"] == ids[0] and got[-1]["deleted"] is True
        await client.put("/journal/receipts", json={"read_id": ids[4]}, headers=_auth(bob))
        assert (await a.next("receipt"))["read_id"] == ids[4]
    finally:
        await _hang_up((a, b), tasks)


async def test_presence_and_typing_reach_only_the_partner(client):
    _, bob, a, b, tasks = await _pair(client, "presence")
    second = FakeSocket({"token": bob})
    tasks.append(asyncio.create_task(live.ws_journal(second)))
    await second.next("presence")
    try:
        b.incoming.put_nowait({"active": True})
        assert (await a.next("presence"))["online"] is True
        b.incoming.put_nowait({"typing": True})
        await a.next("typing")
        for junk in ([], "x", {"active": "yes"}, {"typing": 1}, {}):
            b.incoming.put_nowait(junk)
        # Still open on the other device.
        second.incoming.put_nowait({"active": True})
        await asyncio.sleep(0.05)
        b.incoming.put_nowait({"active": False})
        await asyncio.sleep(0.1)
        assert a.waiting() == []
        second.incoming.put_nowait(None)
        gone = await a.next("presence")
        assert gone["online"] is False and gone["last_seen"]
        assert b.waiting() == []
    finally:
        await _hang_up((a, b, second), tasks)


async def test_leaving_the_couple_ends_the_live_connection(client, listener):
    alice, bob, a, b, tasks = await _pair(client, "leaving")
    try:
        await client.delete("/couples/me", headers=_auth(bob))
        assert b.close_code == 4004
        b.waiting()
        await client.post("/journal/entries", json={"text": "Gone?"}, headers=_auth(alice))
        await a.next("entry")
        assert b.waiting() == []
    finally:
        await _hang_up((a, b), tasks)


async def test_a_new_password_ends_the_live_connection(client, listener):
    _, bob, a, b, tasks = await _pair(client, "password")
    try:
        await client.put(
            "/auth/password",
            json={"current_password": "password123", "new_password": "a-new-password"},
            headers=_auth(bob),
        )
        assert b.close_code == 4001 and a.close_code is None
        again = FakeSocket({"token": bob})
        await live.ws_journal(again)
        assert again.close_code == 4001
    finally:
        await _hang_up((a, b), tasks)


async def test_a_connection_that_stops_answering_goes_offline(client, listener, monkeypatch):
    monkeypatch.setattr(live, "PING_INTERVAL", 0.05)
    monkeypatch.setattr(live, "PONG_TIMEOUT", 0.2)
    token = await _couple(client, "cut")
    socket = FakeSocket({"token": token})
    task = asyncio.create_task(live.ws_journal(socket))
    await socket.next("ready")
    socket.incoming.put_nowait({"active": True})
    for _ in range(3):
        await socket.next("ping")
        socket.incoming.put_nowait({"pong": True})
    assert socket.close_code is None
    await asyncio.wait_for(task, 5)
    assert socket.close_code == 1001
    assert not live.connections


async def test_background_connections_are_left_alone(client, listener, monkeypatch):
    monkeypatch.setattr(live, "PING_INTERVAL", 0.02)
    token = await _couple(client, "idle")
    socket = FakeSocket({"token": token})
    task = asyncio.create_task(live.ws_journal(socket))
    await socket.next("presence")
    await asyncio.sleep(0.2)
    assert socket.waiting() == []
    socket.incoming.put_nowait(None)
    await asyncio.wait_for(task, 5)


async def test_entries_are_quiet_while_the_person_looks_at_another_device(client, listener):
    token = await _couple(client, "quiet")
    phone, laptop = FakeSocket({"token": token}), FakeSocket({"token": token})
    tasks = [asyncio.create_task(live.ws_journal(s)) for s in (phone, laptop)]
    for socket in (phone, laptop):
        await socket.next("presence")

    async def quiet():
        await client.post(
            "/journal/entries", json={"text": "Hi"}, headers={"Authorization": f"Bearer {token}"}
        )
        return (await phone.next("entry"))["quiet"]

    assert await quiet() is False
    laptop.incoming.put_nowait({"active": True})
    await asyncio.sleep(0.1)
    assert await quiet() is True
    for socket in (phone, laptop):
        socket.incoming.put_nowait(None)
    await asyncio.wait_for(asyncio.gather(*tasks), 5)


async def test_apps_catch_up_after_the_listener_was_away(client, listener, monkeypatch):
    monkeypatch.setattr(live, "RECONNECT_DELAY", 0.3)
    token = await _couple(client, "gap")
    socket = FakeSocket({"token": token})
    task = asyncio.create_task(live.ws_journal(socket))
    await socket.next("presence")
    await database.pool.execute(
        "SELECT pg_terminate_backend(pid) FROM pg_stat_activity "
        "WHERE datname = current_database() AND query ILIKE 'LISTEN%'"
    )
    await asyncio.sleep(0.1)
    await client.post("/journal/entries", json={"text": "Missed"}, headers=_auth(token))
    await socket.next("ready")
    await _hang_up([socket], [task])


async def test_leaving_does_not_wait_for_a_dead_phone(client, listener):
    alice, bob, a, b, tasks = await _pair(client, "deadphone")
    browser = FakeSocket({"token": bob})
    tasks.append(asyncio.create_task(live.ws_journal(browser)))
    await browser.next("presence")
    close, hangs = b.close, asyncio.Event()

    async def never_answers(code=1000, reason=None):
        await hangs.wait()
        await close(code, reason)

    b.close = browser.close = never_answers
    try:
        left = await asyncio.wait_for(client.delete("/couples/me", headers=_auth(bob)), 2)
        assert left.status_code == 204
        b.waiting(), browser.waiting()
        await client.post("/journal/entries", json={"text": "Gone?"}, headers=_auth(alice))
        await a.next("entry")
        assert b.waiting() == browser.waiting() == []
    finally:
        hangs.set()
        await _hang_up((a, b, browser), tasks)


async def test_connection_ends_with_its_token(client, monkeypatch):
    monkeypatch.setattr(settings, "access_token_expire_minutes", 2 / 60)
    token = await _couple(client, "expiring")
    socket = FakeSocket({"token": token})
    await asyncio.wait_for(live.ws_journal(socket), 5)
    assert socket.close_code == 4001
    assert not live.connections


async def test_someone_who_keeps_typing_hears_from_the_server(client, monkeypatch):
    monkeypatch.setattr(live, "PING_INTERVAL", 0.1)
    token = await _couple(client, "typist")
    socket = FakeSocket({"token": token})
    task = asyncio.create_task(live.ws_journal(socket))
    await socket.next("presence")
    socket.incoming.put_nowait({"active": True})
    for _ in range(8):
        socket.incoming.put_nowait({"typing": True})
        await asyncio.sleep(0.03)
    assert "ping" in socket.waiting()
    await _hang_up([socket], [task])


# ---- Changes in other areas ----
async def _areas(socket, wait=0.2):
    """The areas that were announced, in order."""
    await asyncio.sleep(wait)
    messages = [socket.sent.get_nowait() for _ in range(socket.sent.qsize())]
    assert all(set(m) == {"type", "area"} for m in messages if m["type"] == "changed")
    return [m["area"] for m in messages if m["type"] == "changed"]


async def test_changes_in_every_area_reach_all_devices_once(client, listener):
    alice, bob, a, b, tasks = await _pair(client, "areas")
    outsider = FakeSocket({"token": await _couple(client, "areas-other")})
    tasks.append(asyncio.create_task(live.ws_journal(outsider)))
    await outsider.next("presence")
    headers = _auth(alice)

    async def heard(method, path, expected, **body):
        resp = await client.request(method, path, json=body or None, headers=headers)
        assert resp.status_code < 300, resp.text
        assert await _areas(a) == expected, path
        assert await _areas(b, 0) == expected, path
        return resp.json() if resp.content else None

    try:
        await _areas(a)
        await _areas(b, 0)
        event = await heard("POST", "/calendar", ["calendar"], title="E",
                            start_at="2027-01-04T20:00:00Z")
        await heard("PATCH", f"/calendar/{event['id']}", ["calendar"], repeat="daily")
        await heard("DELETE", f"/calendar/{event['id']}", ["calendar"])

        point = await heard("POST", "/prayer/points", ["prayer"], title="P")
        await heard("PATCH", f"/prayer/points/{point['id']}", ["prayer"], done=True)
        await heard("DELETE", f"/prayer/points/{point['id']}", ["prayer"])
        sched = await heard("POST", "/prayer/schedules", ["prayer"], title="S", weekdays=[0],
                            time="08:00")
        url = f"/prayer/schedules/{sched['id']}"
        await heard("POST", f"{url}/occurrences/2027-01-04/confirm", ["prayer"])
        await heard("PATCH", url, ["prayer"], time="09:00")
        await heard("DELETE", url, ["prayer"])

        plan = await heard("POST", "/reading/plans", ["reading"], title="Bible",
                           source_type="bible", total_chapters=1189, start_date="2027-01-01",
                           end_date="2027-12-31")
        url = f"/reading/plans/{plan['id']}"
        await heard("POST", f"{url}/chapters/1/confirm", ["reading"])
        await heard("PATCH", url, ["reading"], end_date="2028-12-31")
        await heard("DELETE", url, ["reading"])

        await heard("PUT", "/questions/today", ["question"], text="Mine")
        await heard("PATCH", "/couples/me/profile", ["couple"], name="Al", favorite_color="#fff")
        await heard("PATCH", "/couples/me/couple", ["couple"], accent_color="#000")
        await heard("PATCH", "/wallpapers", ["wallpaper"], every="daily")
        for path in ("/journal/entries", "/journal/entries"):
            await heard("POST", path, [], text="Hi")
        assert await _areas(outsider, 0) == []
    finally:
        await _hang_up((a, b, outsider), tasks)


async def test_a_partner_joining_or_leaving_is_announced(client, listener):
    alice, bob, a, b, tasks = await _pair(client, "come-and-go")
    try:
        await _areas(a)
        await client.delete("/couples/me", headers=_auth(bob))
        assert await _areas(a) == ["couple"]
        code = (await client.get("/couples/me", headers=_auth(alice))).json()["couple"]["invite_code"]
        await client.post(
            "/couples/join", json={"invite_code": code, "name": "B"}, headers=_auth(bob)
        )
        assert await _areas(a) == ["couple"]
        await client.delete("/couples/me", headers=_auth(bob))
        await client.post("/prayer/points", json={"title": "P"}, headers=_auth(alice))
        # The couple goes with everything in it.
        assert (await client.delete("/couples/me", headers=_auth(alice))).status_code == 204
    finally:
        await _hang_up((a, b), tasks)
