from calendar import monthrange
from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo


def falls_on(repeat: str | None, first: date, day: date) -> bool:
    """Whether an event that first takes place on [first] does so on [day]."""
    if day <= first or repeat is None:
        return day == first
    if repeat == "daily":
        return True
    if repeat == "weekly":
        return (day - first).days % 7 == 0
    # The 29th to 31st fall on the last day of shorter months.
    return day.day == min(first.day, monthrange(day.year, day.month)[1]) and (
        repeat == "monthly" or day.month == first.month
    )


def starts_between(
    start: datetime,
    repeat: str | None,
    until: date | None,
    zone: ZoneInfo,
    after: datetime,
    to: datetime,
) -> list[datetime]:
    """When the event starts after [after], up to and including [to].

    It keeps its wall-clock time in [zone], also when summer time begins or ends.
    """
    local = start.astimezone(zone)
    day = max(local.date(), after.astimezone(zone).date())
    last = to.astimezone(zone).date()
    if until:
        last = min(last, until)
    starts = []
    while day <= last:
        if falls_on(repeat, local.date(), day):
            at = datetime.combine(day, local.time(), zone)
            if after < at <= to:
                # In UTC, where an hour before is an hour before.
                starts.append(at.astimezone(timezone.utc))
        day += timedelta(days=1)
    return starts
