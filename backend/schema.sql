-- SG Hawker API — Base Schema
-- Phase 2: hawker_centres + food_establishments

PRAGMA journal_mode=WAL;
PRAGMA foreign_keys=ON;

CREATE TABLE IF NOT EXISTS hawker_centres (
    id                      INTEGER PRIMARY KEY AUTOINCREMENT,
    serial_no               TEXT,
    name                    TEXT NOT NULL,
    address                 TEXT,
    postal_code             TEXT,
    lat                     REAL,
    lng                     REAL,
    type_of_centre          TEXT,          -- HC, MHC, MK
    owner                   TEXT,
    total_stalls            INTEGER,
    cooked_food_stalls      INTEGER,
    market_produce_stalls   INTEGER,
    status                  TEXT,
    photo_url               TEXT,
    description             TEXT,
    google_3d_view          TEXT,
    google_for_stall        TEXT,
    source                  TEXT,
    last_updated            TEXT,
    UNIQUE(name, postal_code)
);

CREATE TABLE IF NOT EXISTS food_establishments (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    licence_no          TEXT,
    name                TEXT NOT NULL,
    address             TEXT,
    postal_code         TEXT,
    lat                 REAL,
    lng                 REAL,
    category            TEXT,             -- 1 or 2 (SFA category)
    safe_grade          TEXT,             -- A, B, C, NEW
    demerit_points      INTEGER,
    suspension_history  TEXT,
    hawker_centre_id    INTEGER REFERENCES hawker_centres(id),
    source              TEXT,
    last_updated        TEXT,
    UNIQUE(licence_no)
);

CREATE INDEX IF NOT EXISTS idx_hc_postal ON hawker_centres(postal_code);
CREATE INDEX IF NOT EXISTS idx_hc_name   ON hawker_centres(name);
CREATE INDEX IF NOT EXISTS idx_fe_postal ON food_establishments(postal_code);
CREATE INDEX IF NOT EXISTS idx_fe_hc     ON food_establishments(hawker_centre_id);
