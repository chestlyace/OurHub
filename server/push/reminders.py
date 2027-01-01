import asyncio
import logging
import time as clock
from calendar import monthrange
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo

import asyncpg

from calendars.repeats import starts_between
from push.send import send_push
from questions.bank import question_of

logger = logging.getLogger(__name__)

READING_TIME = time(8)
QUESTION_TIME = time(9)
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
    each browser's own timezone; repeating events keep their time in the
    couple's. The rules match the phone app's LocalReminderService.
    """
    subscriptions = await db.fetch(
        "SELECT s.id, s.endpoint, s.p256dh, s.auth, s.timezone, s.user_id, s.show_text, "
        "s.prompts, m.couple_id, c.timezone AS couple_zone, "
        "(SELECT COUNT(*) FROM couple_members WHERE couple_id = c.id) = 2 AS has_partner "
        "FROM push_subscriptions s JOIN couple_members m ON m.user_id = s.user_id "
        "JOIN couples c ON c.id = m.couple_id"
    )
    if not subscriptions:
        return []
    couples = list({s["couple_id"] for s in subscriptions})

    events = await _by_couple(
        db,
        "SELECT id, couple_id, title, location, start_at, repeat, repeat_until, "
        "make_interval(mins => reminder_lead_minutes) AS lead "
        "FROM calendar_events WHERE couple_id = ANY($1) "
        "AND start_at - make_interval(mins => reminder_lead_minutes) <= $3 "
        "AND (repeat IS NOT NULL OR start_at - make_interval(mins => reminder_lead_minutes) > $2)",
        couples, since, until,
    )
    answers = await _by_couple(
        db,
        "SELECT couple_id, day, user_id, question FROM daily_answers "
        "WHERE couple_id = ANY($1) AND day BETWEEN $2 AND $3",
        # A day more on both sides, for couples in other timezones.
        couples, since.date() - timedelta(days=1), until.date() + timedelta(days=1),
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

        def remind(tag: str, title: str, body: str, fire_at: datetime) -> None:
            if since < fire_at <= until:
                due.append(DueReminder(
                    subscription_id=sub["id"],
                    endpoint=sub["endpoint"],
                    p256dh=sub["p256dh"],
                    auth=sub["auth"],
                    tag=tag,
                    title=title,
                    body=body,
                    fire_at=fire_at,
                ))

        def add(kind: str, item, body: str, fire_at: datetime) -> None:
            remind(f"{kind}-{item['id']}", item["title"], body, fire_at)

        for event in events[couple_id]:
            title, location = event["title"], event["location"]
            body = f"{title} • {location}" if location else f"Coming up: {title}"
            lead = event["lead"]
            for start in starts_between(
                event["start_at"], event["repeat"], event["repeat_until"],
                tz, since + lead, until + lead,
            ):
                add("event", event, body, start - lead)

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
            if sub["prompts"] and sub["has_partner"]:
                # The question belongs to the couple's day, which may differ from this browser's.
                asked_on = at(QUESTION_TIME).astimezone(ZoneInfo(sub["couple_zone"])).date()
                given = {
                    a["user_id"]: a["question"] for a in answers[couple_id] if a["day"] == asked_on
                }
                if sub["user_id"] not in given:
                    question = next(iter(given.values()), None) or question_of(couple_id, asked_on)
                    remind(
                        "question",
                        "Question of the day",
                        question if sub["show_text"] else "Today's question is ready",
                        at(QUESTION_TIME),
                    )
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
