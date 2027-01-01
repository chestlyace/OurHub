import asyncio
import logging
import time as clock
from calendar import monthrange
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo

import asyncpg

from push.send import send_push

logger = logging.getLogger(__name__)

READING_TIME = time(8)
# After a restart or outage, reminders missed by up to this long are still sent.
CATCH_UP = timedelta(minutes=5)


@dataclass(frozen=True)
class DueReminder:
    subscription_id: int
    endpoint: str
    p256dh: str
    auth: str
    tag: str
    title: str
    body: str
    fire_at: datetime


def _page_fires_on(page, day: date, tz: ZoneInfo) -> bool:
    match page["reminder_cadence"]:
        case "daily":
            return True
        case "weekly":
            return day.weekday() == 0
        case _:
            anchor = page["created_at"].astimezone(tz).day
            return day.day == min(anchor, monthrange(day.year, day.month)[1])


def _page_time(page) -> time:
    hour, minute = page["reminder_hour"], page["reminder_minute"]
    return time(9 if hour is None else hour, minute or 0)


async def _by_couple(db: asyncpg.Connection, query: str, *args) -> dict[int, list]:
    grouped = defaultdict(list)
    for row in await db.fetch(query, *args):
        grouped[row["couple_id"]].append(row)
    return grouped


async def due_reminders(
    db: asyncpg.Connection, since: datetime, until: datetime
) -> list[DueReminder]:
    """Reminders firing after [since], up to and including [until].

    Note, prayer and reading times are wall-clock times, so they are read in
    each browser's own timezone. The rules match the phone app's
    LocalReminderService.
    """
    subscriptions = await db.fetch(
        "SELECT s.id, s.endpoint, s.p256dh, s.auth, s.timezone, s.user_id, m.couple_id "
        "FROM push_subscriptions s JOIN couple_members m ON m.user_id = s.user_id"
    )
    if not subscriptions:
        return []
    couples = list({s["couple_id"] for s in subscriptions})

    events = await _by_couple(
        db,
        "SELECT id, couple_id, title, location, "
        "start_at - make_interval(mins => reminder_lead_minutes) AS fire_at "
        "FROM calendar_events WHERE couple_id = ANY($1) "
        "AND start_at - make_interval(mins => reminder_lead_minutes) > $2 "
        "AND start_at - make_interval(mins => reminder_lead_minutes) <= $3",
        couples, since, until,
    )
    pages = await _by_couple(
        db,
        "SELECT id, couple_id, COALESCE(NULLIF(title, ''), 'Untitled') AS title, "
        "reminder_cadence, reminder_hour, reminder_minute, created_at FROM note_pages "
        "WHERE couple_id = ANY($1) AND reminder_cadence IS NOT NULL "
        "AND deleted_at IS NULL AND NOT is_template",
        couples,
    )
    tasks = await _by_couple(
        db,
        "SELECT t.page_id || '-' || t.position AS id, p.couple_id, t.text, t.person_id, "
        "t.due_on, t.remind_at, COALESCE(NULLIF(p.title, ''), 'Untitled') AS title "
        "FROM note_tasks t JOIN note_pages p ON p.id = t.page_id "
        "WHERE p.couple_id = ANY($1) AND NOT t.done AND t.remind_at IS NOT NULL "
        "AND t.due_on BETWEEN $2 AND $3 AND p.deleted_at IS NULL AND NOT p.is_template",
        # A day more on both sides, for browsers in other timezones.
        couples, since.date() - timedelta(days=1), until.date() + timedelta(days=1),
    )
    prayers = await _by_couple(
        db,
        "SELECT id, couple_id, title, weekdays, time "
        "FROM prayer_schedules WHERE couple_id = ANY($1) AND reminder_enabled",
        couples,
    )
    plans = await _by_couple(
        db,
        "SELECT id, couple_id, title, start_date, end_date "
        "FROM reading_plans WHERE couple_id = ANY($1) AND reminder_enabled",
        couples,
    )

    due = []
    for sub in subscriptions:
        tz = ZoneInfo(sub["timezone"])
        couple_id = sub["couple_id"]

        def add(kind: str, item, body: str, fire_at: datetime) -> None:
            if since < fire_at <= until:
                due.append(DueReminder(
                    subscription_id=sub["id"],
                    endpoint=sub["endpoint"],
                    p256dh=sub["p256dh"],
                    auth=sub["auth"],
                    tag=f"{kind}-{item['id']}",
                    title=item["title"],
                    body=body,
                    fire_at=fire_at,
                ))

        for event in events[couple_id]:
            title, location = event["title"], event["location"]
            body = f"{title} • {location}" if location else f"Coming up: {title}"
            add("event", event, body, event["fire_at"])

        for day in {since.astimezone(tz).date(), until.astimezone(tz).date()}:
            def at(wall_time: time) -> datetime:
                return datetime.combine(day, wall_time, tz).astimezone(timezone.utc)

            for page in pages[couple_id]:
                if _page_fires_on(page, day, tz):
                    add("page", page, f"Reminder: {page['title']}", at(_page_time(page)))
            for task in tasks[couple_id]:
                if task["due_on"] == day and task["person_id"] in (None, sub["user_id"]):
                    add("task", task, task["text"] or "A task is due", at(task["remind_at"]))
            for prayer in prayers[couple_id]:
                if day.weekday() in prayer["weekdays"]:
                    add("prayer", prayer, "Time to pray together", at(prayer["time"]))
            for plan in plans[couple_id]:
                if plan["start_date"] <= day <= plan["end_date"]:
                    add("reading", plan, "Today's reading is due", at(READING_TIME))
    return due


async def _claim(db: asyncpg.Connection, reminder: DueReminder) -> bool:
    """Records the reminder as sent. False if it already was."""
    return await db.fetchval(
        "INSERT INTO push_deliveries (subscription_id, tag, fire_at) VALUES ($1, $2, $3) "
        "ON CONFLICT DO NOTHING RETURNING TRUE",
        reminder.subscription_id,
        reminder.tag,
        reminder.fire_at,
    ) is True


async def send_due(pool: asyncpg.Pool, since: datetime, until: datetime) -> None:
    async with pool.acquire() as db:
        due = [r for r in await due_reminders(db, since, until) if await _claim(db, r)]
        await db.execute(
            "DELETE FROM push_deliveries WHERE fire_at < $1", until - timedelta(days=1)
        )
    await asyncio.gather(*(
        send_push(
            pool,
            {"id": r.subscription_id, "endpoint": r.endpoint, "p256dh": r.p256dh, "auth": r.auth},
            {"title": r.title, "body": r.body, "tag": r.tag},
            ttl=3600,
        )
        for r in due
    ))


async def run_reminders(pool: asyncpg.Pool) -> None:
    """Sends due reminders at the start of every minute, until cancelled."""
    since = datetime.min.replace(tzinfo=timezone.utc)
    while True:
        until = datetime.now(timezone.utc)
        try:
            await send_due(pool, max(since, until - CATCH_UP), until)
            since = until
        except Exception:
            # The next minute covers this window again.
            logger.exception("Reminder check failed")
        await asyncio.sleep(60 - clock.time() % 60)
