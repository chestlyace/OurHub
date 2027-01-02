"""Triggers that tell open apps which part of a couple's data changed.

They only name the area; the apps then ask for it again. Postgres sends equal
messages of one transaction once, so a plan of 1189 chapters is one message.
Messages and notes have their own numbered changes.
"""

# table -> (area, its column, the table that column points to, if it has no couple_id)
_TABLES = {
    "calendar_events": ("calendar", "couple_id", None),
    "prayer_points": ("prayer", "couple_id", None),
    "prayer_point_days": ("prayer", "point_id", "prayer_points"),
    "prayer_schedules": ("prayer", "couple_id", None),
    "prayer_confirmations": ("prayer", "schedule_id", "prayer_schedules"),
    "reading_plans": ("reading", "couple_id", None),
    "reading_chapters": ("reading", "plan_id", "reading_plans"),
    "daily_answers": ("question", "couple_id", None),
    "couple_members": ("couple", "couple_id", None),
    "couples": ("couple", "id", None),
    "wallpapers": ("wallpaper", "couple_id", None),
    "couple_wallpaper": ("wallpaper", "couple_id", None),
}
# A couple's row also counts its messages and notes.
_EVENTS = {"couples": "UPDATE OF timezone, invite_code, accent_color"}


def _trigger(table: str, area: str, column: str, parent: str | None) -> str:
    arguments = ", ".join(f"'{a}'" for a in (area, column, parent) if a)
    return f"""
DROP TRIGGER IF EXISTS couple_change ON {table};
CREATE TRIGGER couple_change AFTER {_EVENTS.get(table, "INSERT OR UPDATE OR DELETE")} ON {table}
    FOR EACH ROW EXECUTE FUNCTION notify_couple_change({arguments});
"""


CHANGES_SQL = """
CREATE OR REPLACE FUNCTION notify_couple_change() RETURNS trigger AS $$
DECLARE
    changed JSONB;
    couple BIGINT;
BEGIN
    IF TG_OP = 'DELETE' THEN changed := to_jsonb(OLD); ELSE changed := to_jsonb(NEW); END IF;
    couple := changed ->> TG_ARGV[1];
    IF TG_NARGS > 2 THEN
        EXECUTE format('SELECT couple_id FROM %I WHERE id = $1', TG_ARGV[2]) INTO couple USING couple;
    END IF;
    -- None when the parent is being deleted, which has its own trigger.
    IF couple IS NOT NULL THEN
        PERFORM pg_notify('couple_change',
            json_build_object('couple_id', couple, 'area', TG_ARGV[0])::text);
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;
""" + "".join(_trigger(table, *row) for table, row in _TABLES.items())
