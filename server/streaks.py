from calendar import monthrange
from collections import defaultdict
from collections.abc import Awaitable, Callable
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import asyncpg

from couples.members import couple_zone
from models import (
    StreakCalendarDay,
    StreakCalendarPartner,
    StreakCalendarResponse,
    StreakResponse,
)

# Returns rows of (day, user_id): who took part on which day, in the given zone.
Activity = Callable[[asyncpg.Connection, int, ZoneInfo], Awaitable[list[asyncpg.Record]]]

_DAY = timedelta(days=1)


def count_streaks(complete: set[date], today: date) -> tuple[int, int]:
    """The current and longest run of days in [complete]."""
    longest = run = 0
    previous = None
    for day in sorted(complete):
        run = run + 1 if previous and day - previous == _DAY else 1
        longest = max(longest, run)
        previous = day

    day = today if today in complete else today - _DAY
    current = 0
    while day in complete:
        current += 1
        day -= _DAY
    return current, longest


async def _load(db: asyncpg.Connection, couple_id: int, activity: Activity):
    zone = await couple_zone(db, couple_id)
    members = await db.fetch(
        "SELECT user_id, name, favorite_color FROM couple_members WHERE couple_id = $1",
        couple_id,
    )
    by_day = defaultdict(set)
    for row in await activity(db, couple_id, zone):
        by_day[row["day"]].add(row["user_id"])
    both = {m["user_id"] for m in members}
    complete = {day for day, users in by_day.items() if len(both) == 2 and both <= users}
    return members, by_day, complete, datetime.now(zone).date()


async def streak(db: asyncpg.Connection, couple_id: int, activity: Activity) -> StreakResponse:
    _, _, complete, today = await _load(db, couple_id, activity)
    current, longest = count_streaks(complete, today)
    return StreakResponse(current_streak=current, longest_streak=longest)


async def streak_calendar(
    db: asyncpg.Connection,
    couple_id: int,
    activity: Activity,
    month: int | None,
    year: int | None,
) -> StreakCalendarResponse:
    members, by_day, complete, today = await _load(db, couple_id, activity)
    current, longest = count_streaks(complete, today)
    first = date(year or today.year, month or today.month, 1)
    days = [first + timedelta(days=n) for n in range(monthrange(first.year, first.month)[1])]
    return StreakCalendarResponse(
        days=[
            StreakCalendarDay(
                date=day.isoformat(),
                authors=sorted(by_day.get(day, ())),
                is_complete=day in complete,
            )
            for day in days
        ],
        current_streak=current,
        longest_streak=longest,
        total_complete_days=len(complete),
        partners=[StreakCalendarPartner(**m) for m in members],
    )
