import asyncpg
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
from fastapi import APIRouter, Depends, Response
from py_vapid import Vapid02
from py_vapid.utils import b64urlencode

from auth.security import get_current_user
from config import settings
from database import get_db
from models import PushKeyResponse, PushSubscriptionCreate, PushSubscriptionDelete

push_router = APIRouter(prefix="/push", tags=["push"])


@push_router.get("/key", response_model=PushKeyResponse)
async def get_key(user_id: int = Depends(get_current_user)):
    if not settings.push_enabled:
        return PushKeyResponse(public_key=None)
    public_key = Vapid02.from_string(settings.vapid_private_key).public_key
    return PushKeyResponse(
        public_key=b64urlencode(
            public_key.public_bytes(Encoding.X962, PublicFormat.UncompressedPoint)
        )
    )


@push_router.post("/subscriptions", status_code=204, response_class=Response)
async def subscribe(
    body: PushSubscriptionCreate,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await db.execute(
        "INSERT INTO push_subscriptions (user_id, endpoint, p256dh, auth, timezone, show_text, "
        "notes, news, prompts) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) "
        "ON CONFLICT (endpoint) DO UPDATE SET user_id = EXCLUDED.user_id, "
        "p256dh = EXCLUDED.p256dh, auth = EXCLUDED.auth, timezone = EXCLUDED.timezone, "
        "show_text = EXCLUDED.show_text, notes = EXCLUDED.notes, news = EXCLUDED.news, "
        "prompts = EXCLUDED.prompts",
        user_id,
        body.endpoint,
        body.p256dh,
        body.auth,
        body.timezone,
        body.show_text,
        body.notes,
        body.news,
        body.prompts,
    )


@push_router.delete("/subscriptions", status_code=204, response_class=Response)
async def unsubscribe(
    body: PushSubscriptionDelete,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    await db.execute(
        "DELETE FROM push_subscriptions WHERE endpoint = $1 AND user_id = $2",
        body.endpoint,
        user_id,
    )
