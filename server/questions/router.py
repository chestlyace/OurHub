from datetime import date

import asyncpg
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException

import database
from auth.security import get_current_user
from couples.members import couple_today, get_couple_id
from database import get_db
from models import AnswerRequest, DailyQuestion, DailyQuestionsResponse
from news.tell import tell_partner
from questions.bank import question_of

questions_router = APIRouter(prefix="/questions", tags=["questions"])

PAGE = 30

# The partner's words are only ever selected next to the reader's own answer.
_ANSWERED = (
    "SELECT mine.day, mine.question, mine.text AS my_answer, theirs.text AS partner_answer, "
    "theirs.text IS NOT NULL AS partner_answered "
    "FROM daily_answers mine LEFT JOIN daily_answers theirs "
    "ON theirs.couple_id = mine.couple_id AND theirs.day = mine.day AND theirs.user_id = ("
    "SELECT user_id FROM couple_members WHERE couple_id = $1 AND user_id <> $2) "
    "WHERE mine.couple_id = $1 AND mine.user_id = $2 AND "
)


async def fetch_answered(
    db: asyncpg.Connection, couple_id: int, user_id: int, before: date, limit: int | None = None
) -> list[DailyQuestion]:
    """Days before [before] that the user answered, newest first."""
    rows = await db.fetch(
        f"{_ANSWERED} mine.day < $3 ORDER BY mine.day DESC LIMIT $4",
        couple_id, user_id, before, limit,
    )
    return [DailyQuestion(**row) for row in rows]


async def fetch_question(
    db: asyncpg.Connection, couple_id: int, user_id: int, day: date
) -> DailyQuestion:
    answered = await db.fetchrow(f"{_ANSWERED} mine.day = $3", couple_id, user_id, day)
    if answered:
        return DailyQuestion(**answered)
    # The question as the partner saw it, if they answered: the list may have changed since.
    asked = await db.fetchval(
        "SELECT a.question FROM daily_answers a JOIN couple_members m USING (couple_id, user_id) "
        "WHERE a.couple_id = $1 AND a.user_id <> $2 AND a.day = $3",
        couple_id, user_id, day,
    )
    return DailyQuestion(
        day=day,
        question=asked or question_of(couple_id, day),
        my_answer=None,
        partner_answer=None,
        partner_answered=asked is not None,
    )


@questions_router.get("/today", response_model=DailyQuestion)
async def get_today(
    user_id: int = Depends(get_current_user), db: asyncpg.Connection = Depends(get_db)
):
    couple_id = await get_couple_id(db, user_id)
    return await fetch_question(db, couple_id, user_id, await couple_today(db, couple_id))


@questions_router.put("/today", response_model=DailyQuestion)
async def answer_today(
    body: AnswerRequest,
    background: BackgroundTasks,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db, scope="function"),
):
    couple_id = await get_couple_id(db, user_id)
    async with db.transaction():
        # One at a time, so nobody changes their answer after reading the other.
        await db.execute("SELECT 1 FROM couples WHERE id = $1 FOR NO KEY UPDATE", couple_id)
        today = await couple_today(db, couple_id)
        if body.day and body.day != today:
            raise HTTPException(status_code=409, detail="There is a new question now.")
        question = await fetch_question(db, couple_id, user_id, today)
        if question.my_answer is not None and question.partner_answered:
            raise HTTPException(
                status_code=409, detail="You have both answered, so it can't be changed now."
            )
        await db.execute(
            "INSERT INTO daily_answers (couple_id, day, user_id, question, text) "
            "VALUES ($1, $2, $3, $4, $5) ON CONFLICT (couple_id, day, user_id) "
            "DO UPDATE SET text = EXCLUDED.text, updated_at = NOW()",
            couple_id, today, user_id, question.question, body.text,
        )
        answered = await fetch_question(db, couple_id, user_id, today)
    background.add_task(
        tell_partner, database.pool, couple_id, user_id, "question",
        "answered today's question", "question", once="question",
    )
    return answered


@questions_router.get("", response_model=DailyQuestionsResponse)
async def list_earlier(
    before: date | None = None,
    user_id: int = Depends(get_current_user),
    db: asyncpg.Connection = Depends(get_db),
):
    couple_id = await get_couple_id(db, user_id)
    today = await couple_today(db, couple_id)
    found = await fetch_answered(
        db, couple_id, user_id, min(before or today, today), limit=PAGE + 1
    )
    return DailyQuestionsResponse(questions=found[:PAGE], has_more=len(found) > PAGE)
