import asyncio
import json
import logging
import time as clock
from calendar import monthrange
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo

import asyncpg
from pywebpush import WebPushException, webpush

from config import settings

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


def _goal_fires_on(goal, day: date, tz: ZoneInfo) -> bool:
    match goal["reminder_cadence"]:
        case "daily":
            return True
        case "weekly":
            return day.weekday() == 0
        case _:
            anchor = goal["created_at"].astimezone(tz).day
            return day.day == min(anchor, monthrange(day.year, day.month)[1])


def _goal_time(goal) -> time:
    hour, minute = goal["reminder_hour"], goal["reminder_minute"]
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

    Goal, prayer and reading times are wall-clock times, so they are read in
    each browser's own timezone. The rules match the phone app's
    LocalReminderService.
    """
    subscriptions = await db.fetch(
        "SELECT s.id, s.endpoint, s.p256dh, s.auth, s.timezone, m.couple_id "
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
    goals = await _by_couple(
        db,
        "SELECT id, couple_id, title, reminder_cadence, reminder_hour, reminder_minute, created_at "
        "FROM goals WHERE couple_id = ANY($1) AND reminder_cadence IS NOT NULL",
        couples,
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

            for goal in goals[couple_id]:
                if _goal_fires_on(goal, day, tz):
                    add("goal", goal, f"Reminder: {goal['title']}", at(_goal_time(goal)))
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


async def _send(pool: asyncpg.Pool, reminder: DueReminder) -> None:
    try:
        await asyncio.to_thread(
            webpush,
            subscription_info={
                "endpoint": reminder.endpoint,
                "keys": {"p256dh": reminder.p256dh, "auth": reminder.auth},
            },
            data=json.dumps(
                {"title": reminder.title, "body": reminder.body, "tag": reminder.tag}
            ),
            vapid_private_key=settings.vapid_private_key,
            vapid_claims={"sub": settings.vapid_subject},
            ttl=3600,
            timeout=10,
            headers={"Urgency": "high"},
        )
    except WebPushException as e:
        status = e.response.status_code if e.response is not None else None
        if status in (404, 410):
            await pool.execute(
                "DELETE FROM push_subscriptions WHERE id = $1", reminder.subscription_id
            )
        else:
            logger.warning("Push service refused a reminder (status %s)", status)
    except Exception as e:
        logger.warning("Could not send a reminder: %s", type(e).__name__)


async def send_due(pool: asyncpg.Pool, since: datetime, until: datetime) -> None:
    async with pool.acquire() as db:
        due = [r for r in await due_reminders(db, since, until) if await _claim(db, r)]
        await db.execute(
            "DELETE FROM push_deliveries WHERE fire_at < $1", until - timedelta(days=1)
        )
    await asyncio.gather(*(_send(pool, r) for r in due))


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
