import asyncio
import json
import logging
from collections.abc import Mapping

import asyncpg
from pywebpush import WebPushException, webpush

from config import settings

logger = logging.getLogger(__name__)


async def send_push(pool: asyncpg.Pool, subscription: Mapping, payload: dict, ttl: int) -> None:
    """Sends [payload] to one browser, and forgets browsers that unsubscribed."""
    try:
        await asyncio.to_thread(
            webpush,
            subscription_info={
                "endpoint": subscription["endpoint"],
                "keys": {"p256dh": subscription["p256dh"], "auth": subscription["auth"]},
            },
            data=json.dumps(payload),
            vapid_private_key=settings.vapid_private_key,
            vapid_claims={"sub": settings.vapid_subject},
            ttl=ttl,
            timeout=10,
            headers={"Urgency": "high"},
        )
    except WebPushException as e:
        status = e.response.status_code if e.response is not None else None
        if status in (404, 410):
            await pool.execute("DELETE FROM push_subscriptions WHERE id = $1", subscription["id"])
        else:
            logger.warning("Push service refused a notification (status %s)", status)
    except Exception as e:
        logger.warning("Could not send a notification: %s", type(e).__name__)
