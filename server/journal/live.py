import asyncio
import contextlib
import json
import logging
import time
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import datetime

import asyncpg
import jwt
from fastapi import WebSocket, WebSocketDisconnect

import database
from auth.security import decode_claims
from journal.entries import fetch_entry

logger = logging.getLogger(__name__)

AUTH_TIMEOUT = 10
SEND_TIMEOUT = 10
RECONNECT_DELAY = 5
# A connection that says nothing for this long is asked whether it is still there.
PING_INTERVAL = 25
# In the background every question wakes the phone.
IDLE_PING_INTERVAL = 240
PONG_TIMEOUT = 15
CLOSE_TIMEOUT = 5

# Codes for closing a connection.
TOKEN_REFUSED = 4001
NO_COUPLE = 4004


@dataclass(eq=False)
class Connection:
    websocket: WebSocket
    user_id: int
    # The app is open in front of the user, rather than connected in the background.
    active: bool = False
    # The note this person is in, and their cursor there.
    note: dict | None = None
    heard_at: float = 0
    outbox: asyncio.Queue = field(default_factory=asyncio.Queue)


connections: dict[int, set[Connection]] = defaultdict(set)
listening = asyncio.Event()
_closing: set[asyncio.Task] = set()


def broadcast(couple_id: int, message: dict, except_user: int | None = None) -> None:
    for connection in connections.get(couple_id, ()):
        if connection.user_id != except_user:
            connection.outbox.put_nowait(message)


def active_connections(couple_id: int, user_id: int) -> list[Connection]:
    return [c for c in connections.get(couple_id, ()) if c.active and c.user_id == user_id]


def is_active(couple_id: int, user_id: int) -> bool:
    return bool(active_connections(couple_id, user_id))


def disconnect_user(user_id: int, code: int = NO_COUPLE) -> None:
    """For someone who may no longer receive the messages of their couple.

    Closing waits for the other side, which may be a phone without a network.
    """
    for couple_id in list(connections):
        for connection in list(connections[couple_id]):
            if connection.user_id == user_id:
                _set_note(couple_id, connection, None)
                _forget(couple_id, connection)
                task = asyncio.create_task(_close(connection.websocket, code))
                _closing.add(task)
                task.add_done_callback(_closing.discard)


async def _close(websocket: WebSocket, code: int) -> None:
    with contextlib.suppress(RuntimeError, TimeoutError):  # Already closed, or no answer.
        await asyncio.wait_for(websocket.close(code=code), CLOSE_TIMEOUT)


def _forget(couple_id: int, connection: Connection) -> None:
    connections[couple_id].discard(connection)
    if not connections[couple_id]:
        del connections[couple_id]


async def _announce_changes(changes: asyncio.Queue) -> None:
    """Sends changed entries on, one after the other so they keep their order."""
    while True:
        change = json.loads(await changes.get())
        if change["couple_id"] not in connections:
            continue
        try:
            entry = await fetch_entry(database.pool, change["couple_id"], change["id"])
        except (OSError, asyncpg.PostgresError, asyncpg.InterfaceError) as e:
            logger.warning("Could not announce an entry: %s", type(e).__name__)
            broadcast(change["couple_id"], {"type": "ready"})
            continue
        if entry:
            body = entry.model_dump(mode="json")
            for connection in connections.get(change["couple_id"], ()):
                # No notification for someone who is looking at it on another device.
                quiet = is_active(change["couple_id"], connection.user_id)
                connection.outbox.put_nowait({"type": "entry", "entry": body, "quiet": quiet})


def _announce_area(_connection, _pid, _channel, payload: str) -> None:
    change = json.loads(payload)
    broadcast(change["couple_id"], {"type": "changed", "area": change["area"]})


async def run_listener(dsn: str) -> None:
    """Passes changes on to every open connection, over one database connection.

    It is not from the pool: that would leave fewer for requests.
    """
    while True:
        conn = None
        changes = asyncio.Queue()
        announcer = asyncio.create_task(_announce_changes(changes))
        try:
            conn = await asyncpg.connect(dsn)
            lost = asyncio.Event()
            conn.add_termination_listener(lambda _conn, lost=lost: lost.set())
            await conn.add_listener(
                "journal_entry", lambda _c, _pid, _ch, payload: changes.put_nowait(payload)
            )
            await conn.add_listener("couple_change", _announce_area)
            listening.set()
            # Apps then ask for what changed while nobody was listening.
            for couple_id in connections:
                broadcast(couple_id, {"type": "ready"})
            await lost.wait()
            logger.warning("Journal listener lost its database connection")
        except (OSError, asyncpg.PostgresError, asyncpg.InterfaceError) as e:
            logger.warning("Journal listener could not connect: %s", type(e).__name__)
        finally:
            listening.clear()
            announcer.cancel()
            if conn and not conn.is_closed():
                await conn.close()
        await asyncio.sleep(RECONNECT_DELAY)


async def _authenticate(websocket: WebSocket) -> tuple[int, float] | None:
    """The user's ID and when their token expires, from the token in their first message.

    URLs end up in logs.
    """
    try:
        first = await asyncio.wait_for(websocket.receive_json(), AUTH_TIMEOUT)
        claims = decode_claims(first["token"], "access")
        return int(claims["sub"]), claims["exp"]
    except (TimeoutError, jwt.InvalidTokenError, ValueError, KeyError, TypeError):
        return None


async def _set_active(couple_id: int, connection: Connection, active: bool) -> None:
    user_id = connection.user_id
    was_online = is_active(couple_id, user_id)
    connection.active = active
    online = is_active(couple_id, user_id)
    if online == was_online:
        return
    last_seen: datetime = await database.pool.fetchval(
        "UPDATE users SET last_seen_at = NOW() WHERE id = $1 RETURNING last_seen_at", user_id
    )
    broadcast(
        couple_id,
        {"type": "presence", "online": online, "last_seen": last_seen.isoformat()},
        except_user=user_id,
    )


async def _partner_presence(couple_id: int, user_id: int) -> dict:
    partner = await database.pool.fetchrow(
        "SELECT u.id, u.last_seen_at FROM couple_members m JOIN users u ON u.id = m.user_id "
        "WHERE m.couple_id = $1 AND m.user_id <> $2",
        couple_id,
        user_id,
    )
    last_seen = partner and partner["last_seen_at"]
    return {
        "type": "presence",
        "online": bool(partner) and is_active(couple_id, partner["id"]),
        "last_seen": last_seen and last_seen.isoformat(),
    }


def _cursor(message: object) -> dict | None:
    """The page and position someone sent, or None if they left the page."""
    if not isinstance(message, dict) or not isinstance(message.get("page"), str):
        return None
    numbers = {k: message.get(k) for k in ("base", "extent", "rev")}
    if len(message["page"]) > 36 or any(type(n) is not int for n in numbers.values()):
        return None
    return {"page": message["page"], **numbers}


def _note_of(couple_id: int, user_id: int) -> dict:
    """Where this person is, on whichever of their devices has a note open."""
    notes = (c.note for c in connections.get(couple_id, ()) if c.user_id == user_id and c.note)
    return {"type": "note_here", "note": next(notes, None)}


def _set_note(couple_id: int, connection: Connection, note: dict | None) -> None:
    if note == connection.note:
        return
    connection.note = note
    here = {"type": "note_here", "note": note} if note else _note_of(couple_id, connection.user_id)
    broadcast(couple_id, here, except_user=connection.user_id)


async def _send_all(connection: Connection) -> None:
    while True:
        message = await connection.outbox.get()
        try:
            await asyncio.wait_for(connection.websocket.send_json(message), SEND_TIMEOUT)
        except Exception:
            # Closed or stuck. Closing it ends ws_journal, and the app connects again.
            with contextlib.suppress(Exception):
                await connection.websocket.close()
            return


async def ws_journal(websocket: WebSocket) -> None:
    await websocket.accept()
    couple_id = connection = sender = None
    try:
        session = await _authenticate(websocket)
        if session is None:
            await websocket.close(code=TOKEN_REFUSED, reason="Invalid token")
            return
        user_id, expires_at = session
        membership = "SELECT couple_id FROM couple_members WHERE user_id = $1"
        couple_id = await database.pool.fetchval(membership, user_id)
        if couple_id is None:
            await websocket.close(code=NO_COUPLE, reason="Not part of a couple")
            return
        connection = Connection(websocket, user_id)
        connection.outbox.put_nowait({"type": "ready"})
        connections[couple_id].add(connection)
        # They may have left before disconnect_user could find this connection.
        if await database.pool.fetchval(membership, user_id) != couple_id:
            await websocket.close(code=NO_COUPLE, reason="Not part of a couple")
            return
        connection.outbox.put_nowait(await _partner_presence(couple_id, user_id))
        for partner in {c.user_id for c in connections[couple_id] if c.note} - {user_id}:
            connection.outbox.put_nowait(_note_of(couple_id, partner))
        sender = asyncio.create_task(_send_all(connection))
        asked = False
        asked_at = time.monotonic()
        while True:
            interval = PING_INTERVAL if connection.active else IDLE_PING_INTERVAL
            valid_for = expires_at - time.time()
            try:
                message = await asyncio.wait_for(
                    websocket.receive_json(), min(PONG_TIMEOUT if asked else interval, valid_for)
                )
            except TimeoutError:
                if time.time() >= expires_at:
                    # The app renews its token and connects again.
                    await websocket.close(code=TOKEN_REFUSED, reason="Token expired")
                    return
                if asked:
                    # Cut off without notice, as when a phone loses its network.
                    await websocket.close(code=1001, reason="No answer")
                    return
                connection.outbox.put_nowait({"type": "ping"})
                asked = True
                asked_at = time.monotonic()
                continue
            except ValueError:
                continue
            asked = False
            connection.heard_at = time.monotonic()
            # Someone who keeps typing also needs to hear from the server.
            if time.monotonic() - asked_at > interval:
                connection.outbox.put_nowait({"type": "ping"})
                asked_at = time.monotonic()
            if not isinstance(message, dict):
                continue
            if isinstance(message.get("active"), bool):
                await _set_active(couple_id, connection, message["active"])
            elif message.get("typing") is True:
                broadcast(couple_id, {"type": "typing"}, except_user=user_id)
            elif "note" in message:
                _set_note(couple_id, connection, _cursor(message["note"]))
    except (WebSocketDisconnect, RuntimeError):
        pass  # RuntimeError: closed from this side by disconnect_user.
    finally:
        if sender:
            sender.cancel()
        if connection in connections.get(couple_id, ()):
            _set_note(couple_id, connection, None)
            try:
                await _set_active(couple_id, connection, False)
            finally:
                _forget(couple_id, connection)
