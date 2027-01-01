import asyncio
import json
import logging
from collections import defaultdict

import asyncpg
import jwt
from fastapi import WebSocket, WebSocketDisconnect

import database
from auth.security import decode_token

logger = logging.getLogger(__name__)

AUTH_TIMEOUT = 10
RECONNECT_DELAY = 5

subscribers: dict[int, set[WebSocket]] = defaultdict(set)
listening = asyncio.Event()
_sending: set[asyncio.Task] = set()


async def _send(websocket: WebSocket, message: dict) -> None:
    try:
        await websocket.send_json(message)
    except Exception:
        pass  # It has just closed; ws_journal removes it.


def _on_notify(_conn, _pid, _channel, payload: str) -> None:
    entry = json.loads(payload)
    message = {
        "type": "new_entry",
        "entry_id": entry["id"],
        "author_id": entry["author_id"],
        "created_at": entry["created_at"],
    }
    for websocket in subscribers.get(entry["couple_id"], ()):
        task = asyncio.create_task(_send(websocket, message))
        _sending.add(task)
        task.add_done_callback(_sending.discard)


async def run_listener(dsn: str) -> None:
    """Passes new entries on to every open connection, over one database connection.

    It is not from the pool: that would leave fewer for requests.
    """
    while True:
        conn = None
        try:
            conn = await asyncpg.connect(dsn)
            lost = asyncio.Event()
            conn.add_termination_listener(lambda _conn, lost=lost: lost.set())
            await conn.add_listener("journal_entry", _on_notify)
            listening.set()
            await lost.wait()
            logger.warning("Journal listener lost its database connection")
        except (OSError, asyncpg.PostgresError, asyncpg.InterfaceError) as e:
            logger.warning("Journal listener could not connect: %s", type(e).__name__)
        finally:
            listening.clear()
            if conn and not conn.is_closed():
                await conn.close()
        await asyncio.sleep(RECONNECT_DELAY)


async def _authenticate(websocket: WebSocket) -> int | None:
    """The user's ID, from the token in their first message. URLs end up in logs."""
    try:
        first = await asyncio.wait_for(websocket.receive_json(), AUTH_TIMEOUT)
        return decode_token(first["token"], "access")
    except (TimeoutError, jwt.InvalidTokenError, ValueError, KeyError, TypeError):
        return None


async def ws_journal(websocket: WebSocket) -> None:
    await websocket.accept()
    couple_id = None
    try:
        user_id = await _authenticate(websocket)
        if user_id is None:
            await websocket.close(code=4001, reason="Invalid token")
            return
        couple_id = await database.pool.fetchval(
            "SELECT couple_id FROM couple_members WHERE user_id = $1", user_id
        )
        if couple_id is None:
            await websocket.close(code=4004, reason="Not part of a couple")
            return
        subscribers[couple_id].add(websocket)
        await websocket.send_json({"type": "ready"})
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        pass
    finally:
        if couple_id in subscribers:
            subscribers[couple_id].discard(websocket)
            if not subscribers[couple_id]:
                del subscribers[couple_id]
