import asyncio
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from auth.router import auth_router
from auth.security import load_ended_sessions
from calendars.router import calendar_router
from couples.router import couples_router
from journal.live import run_listener, ws_journal
from journal.media import run_purge
from journal.router import journal_router
from news.router import news_router
from notes.cleanup import run_cleanup
from notes.router import notes_router
from prayer.router import prayer_router
from push.reminders import run_reminders
from push.router import push_router
from questions.router import questions_router
from reading.router import reading_router
from wallpapers.router import wallpapers_router
from wallpapers.store import run_cleanup as run_wallpaper_cleanup
from config import settings
from database import init_pool, close_pool
from db.migrate import run_migrations


@asynccontextmanager
async def lifespan(app: FastAPI):
    pool = await init_pool()
    await run_migrations(pool)
    await load_ended_sessions(pool)
    tasks = [
        asyncio.create_task(run_listener(settings.database_url)),
        asyncio.create_task(run_cleanup(pool)),
    ]
    if settings.push_enabled:
        tasks.append(asyncio.create_task(run_reminders(pool)))
    if settings.media_enabled:
        tasks.append(asyncio.create_task(run_purge(pool)))
        tasks.append(asyncio.create_task(run_wallpaper_cleanup(pool)))
    yield
    for task in tasks:
        task.cancel()
    await close_pool()


app = FastAPI(lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth_router)
app.include_router(couples_router)
app.include_router(calendar_router)
app.include_router(journal_router)
app.include_router(news_router)
app.include_router(notes_router)
app.include_router(prayer_router)
app.include_router(push_router)
app.include_router(questions_router)
app.include_router(reading_router)
app.include_router(wallpapers_router)
app.websocket("/ws/journal")(ws_journal)
