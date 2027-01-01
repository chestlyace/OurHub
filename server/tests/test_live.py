import asyncio

import pytest_asyncio
from fastapi import WebSocketDisconnect

import database
from auth.security import create_refresh_token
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

    receive_text = receive_json

    async def send_json(self, data):
        await self.sent.put(data)

    async def close(self, code=1000, reason=None):
        self.close_code = code


@pytest_asyncio.fixture
async def listener():
    host = await database.pool.fetchval("SELECT current_database()")
    from config import settings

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
            assert (await asyncio.wait_for(socket.sent.get(), 5))["type"] == "ready"
        created = await asyncio.wait_for(
            client.post(
                "/journal/entries", json={"text": "Hi"}, headers={"Authorization": f"Bearer {token}"}
            ),
            5,
        )
        for socket in sockets:
            event = await asyncio.wait_for(socket.sent.get(), 5)
            assert event["type"] == "new_entry"
            assert event["entry_id"] == created.json()["id"]
        assert outsider.sent.empty()
    finally:
        for socket in (*sockets, outsider):
            socket.incoming.put_nowait(None)
        await asyncio.wait_for(asyncio.gather(*tasks), 5)
    assert not live.subscribers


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
