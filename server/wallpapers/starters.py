# Backgrounds the app draws itself. Every couple's gallery begins with them.
STARTERS = tuple(
    f"builtin:{name}" for name in ("dusk", "ocean", "forest", "rose", "ember", "night")
)

WALLPAPERS_SQL = f"""
CREATE TABLE IF NOT EXISTS wallpapers (
    id            BIGSERIAL PRIMARY KEY,
    couple_id     BIGINT NOT NULL REFERENCES couples(id) ON DELETE CASCADE,
    ref           TEXT NOT NULL,
    added_by      BIGINT REFERENCES users(id) ON DELETE SET NULL,
    position      INT NOT NULL,
    -- Percent. What the two chose, and what text needs in the dark and the light theme.
    dim           INT NOT NULL DEFAULT 20 CHECK (dim BETWEEN 0 AND 90),
    min_dim       INT NOT NULL DEFAULT 40 CHECK (min_dim BETWEEN 40 AND 90),
    min_dim_light INT NOT NULL DEFAULT 40 CHECK (min_dim_light BETWEEN 40 AND 90),
    focus_x       DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (focus_x BETWEEN -1 AND 1),
    focus_y       DOUBLE PRECISION NOT NULL DEFAULT 0 CHECK (focus_y BETWEEN -1 AND 1),
    -- The photo itself still has to be deleted.
    removed_at    TIMESTAMPTZ,
    UNIQUE (couple_id, ref)
);

CREATE TABLE IF NOT EXISTS couple_wallpaper (
    couple_id  BIGINT PRIMARY KEY REFERENCES couples(id) ON DELETE CASCADE,
    -- What was shown on the day [since]. None is a plain background.
    current_id BIGINT REFERENCES wallpapers(id) ON DELETE SET NULL,
    every      TEXT NOT NULL DEFAULT 'never' CHECK (every IN ('never', 'daily', 'weekly')),
    since      DATE NOT NULL DEFAULT CURRENT_DATE
);

-- Only couples from before there were wallpapers; others get theirs when they are made.
WITH unseeded AS (
    INSERT INTO couple_wallpaper (couple_id) SELECT id FROM couples
    ON CONFLICT DO NOTHING RETURNING couple_id
)
INSERT INTO wallpapers (couple_id, ref, position)
    SELECT couple_id, ref, n FROM unseeded
    CROSS JOIN unnest(ARRAY[{", ".join(f"'{ref}'" for ref in STARTERS)}]) WITH ORDINALITY AS s(ref, n);
"""
