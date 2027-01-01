import asyncpg
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, Response

import database
from auth.attempts import AttemptLimiter
from auth.security import get_current_user
from couples.members import get_couple_id
from database import get_db
from models import MAX_BIGINT, NewsResponse
from news.tell import news_after, partner_of, tell_partner

news_router = APIRouter(prefix="/news", tags=["news"])

thinking_limiter = AttemptLimiter(limit=1, window=60, detail="You just sent one.")


@news_router.get("", response_model=NewsResponse)
async def list_news(
    after: int = Query(0, ge=0, le=MAX_BIGINT),
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    async with db.transaction(isolation="repeatable_read", readonly=True):
        couple_id = await get_couple_id(db, user_id)
        return NewsResponse(
            news=await news_after(db, couple_id, user_id, after),
            last_id=await db.fetchval(
                "SELECT COALESCE(MAX(id), 0) FROM news WHERE couple_id = $1", couple_id
            ),
        )


@news_router.post("/thinking", status_code=204, response_class=Response)
async def thinking_of_you(
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    couple_id = await get_couple_id(db, user_id)
    if await partner_of(db, couple_id, user_id) is None:
        raise HTTPException(status_code=409, detail="Your partner hasn't joined yet.")
    thinking_limiter.attempt(user_id)
    background.add_task(
        tell_partner, database.pool, couple_id, user_id, "thinking", "is thinking of you", "thinking"
    )
