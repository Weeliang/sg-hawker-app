"""
Phase 4 — Data Enrichment Engine
Enriches hawker stall data with cuisine types and opening hours from:
  - OpenStreetMap Overpass API (free, no key)
  - OneMap geocoding API (free, SG-specific)

Google Places and Foursquare enrichment stubs are included but require API keys.

Run: python enrich_stalls.py
"""

import sys
import re
import json
import time
import sqlite3
import logging
import requests
from pathlib import Path
from datetime import datetime, timezone

try:
    from rapidfuzz import fuzz
    HAS_FUZZ = True
except ImportError:
    HAS_FUZZ = False

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger(__name__)

DB_PATH = Path(__file__).parent / "hawker.db"
CONFLICTS_PATH = Path(__file__).parent / "enrichment_conflicts.csv"
NOW_SGT = datetime.now(timezone.utc).astimezone().isoformat()

SESSION = requests.Session()
SESSION.headers.update({"User-Agent": "sg-hawker-api-enrichment/1.0 (educational project)"})

OVERPASS_URL = "https://overpass-api.de/api/interpreter"
ONEMAP_URL   = "https://www.onemap.gov.sg/api/common/elastic/search"


# ── Schema migration ──────────────────────────────────────────────────────

STALLS_DDL = """
CREATE TABLE IF NOT EXISTS stalls (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    hawker_centre_id    INTEGER REFERENCES hawker_centres(id),
    food_est_id         INTEGER REFERENCES food_establishments(id),
    name                TEXT NOT NULL,
    licensee_name       TEXT,
    unit_no             TEXT,
    cuisine_type        TEXT,
    cuisine_tags        TEXT,          -- JSON array of raw tags
    opening_hours       TEXT,          -- JSON object or raw string
    lat                 REAL,
    lng                 REAL,
    safe_grade          TEXT,
    licence_no          TEXT,
    osm_id              TEXT,
    google_place_id     TEXT,
    fsq_id              TEXT,
    completeness_score  INTEGER DEFAULT 0,
    last_enriched       TEXT,
    UNIQUE(licence_no)
);

CREATE INDEX IF NOT EXISTS idx_stalls_centre ON stalls(hawker_centre_id);
CREATE INDEX IF NOT EXISTS idx_stalls_cuisine ON stalls(cuisine_type);
CREATE INDEX IF NOT EXISTS idx_stalls_grade ON stalls(safe_grade);
"""

EXTRA_HC_COLS = [("osm_id", "TEXT")]

def migrate_db(conn: sqlite3.Connection):
    conn.executescript(STALLS_DDL)
    existing_hc = {r[1] for r in conn.execute("PRAGMA table_info(hawker_centres)").fetchall()}
    for col, dtype in EXTRA_HC_COLS:
        if col not in existing_hc:
            conn.execute(f"ALTER TABLE hawker_centres ADD COLUMN {col} {dtype}")
    conn.commit()
    log.info("Stalls table ready")


# ── Completeness score ────────────────────────────────────────────────────

def calc_score(name, cuisine, grade, hours, lat) -> int:
    return (
        (20 if name and name.upper() not in ("NA", "") else 0) +
        (20 if cuisine else 0) +
        (20 if grade and grade not in ("NA", "Not Under SAFE", "") else 0) +
        (20 if hours else 0) +
        (20 if lat else 0)
    )


# ── OpenStreetMap Overpass enrichment ────────────────────────────────────

OVERPASS_QUERY = """
[out:json][timeout:30];
(
  node["amenity"~"restaurant|fast_food|food_court|hawker_stall"](around:{radius},{lat},{lng});
  way["amenity"~"restaurant|fast_food|food_court|hawker_stall"](around:{radius},{lat},{lng});
);
out body;
"""

def fetch_osm(lat: float, lng: float, radius: int = 80) -> list[dict]:
    query = OVERPASS_QUERY.format(radius=radius, lat=lat, lng=lng)
    try:
        r = SESSION.post(OVERPASS_URL, data={"data": query}, timeout=30)
        if r.ok:
            return r.json().get("elements", [])
    except Exception as e:
        log.debug("OSM error at %.4f,%.4f: %s", lat, lng, e)
    return []


def osm_to_hours(tags: dict) -> dict | None:
    raw = tags.get("opening_hours")
    if raw:
        return {"raw": raw, "source": "osm"}
    return None


def osm_to_cuisine(tags: dict) -> str | None:
    return tags.get("cuisine") or tags.get("food") or None


def name_similarity(a: str, b: str) -> int:
    if not HAS_FUZZ:
        return 100 if a.lower() == b.lower() else 0
    return fuzz.token_sort_ratio(a.lower(), b.lower())


# ── OneMap geocoding (fills missing lat/lng) ──────────────────────────────

def onemap_geocode(postal: str) -> tuple[float | None, float | None]:
    if not postal:
        return None, None
    try:
        r = SESSION.get(ONEMAP_URL, params={"searchVal": postal, "returnGeom": "Y", "getAddrDetails": "Y"}, timeout=10)
        results = r.json().get("results", [])
        if results:
            lat = float(results[0].get("LATITUDE", 0))
            lng = float(results[0].get("LONGITUDE", 0))
            return lat, lng
    except Exception as e:
        log.debug("OneMap error for postal %s: %s", postal, e)
    return None, None


# ── Build stalls from food_establishments + OSM ───────────────────────────

def populate_stalls(conn: sqlite3.Connection) -> dict:
    centres = conn.execute(
        "SELECT id, name, lat, lng, postal_code FROM hawker_centres WHERE lat IS NOT NULL ORDER BY id"
    ).fetchall()

    conflicts = []
    inserted = updated = 0

    for ci, centre in enumerate(centres):
        cid = centre[0]
        cname = centre[1]
        lat, lng = centre[2], centre[3]
        postal = centre[4]

        # Geocode missing coordinates
        if not lat or not lng:
            lat, lng = onemap_geocode(postal)
            if lat:
                conn.execute("UPDATE hawker_centres SET lat=?, lng=? WHERE id=?", (lat, lng, cid))
                conn.commit()

        # Get food establishments for this centre
        fes = conn.execute(
            """SELECT id, name, licensee_name, unit_no, safe_grade, licence_no, address, postal_code
               FROM food_establishments WHERE hawker_centre_id=?""",
            (cid,),
        ).fetchall()

        if not fes:
            continue

        log.info("[%d/%d] %s — %d stalls", ci + 1, len(centres), cname[:40], len(fes))

        # Fetch OSM data for this centre
        osm_nodes = []
        if lat and lng:
            osm_nodes = fetch_osm(lat, lng, radius=100)
            time.sleep(1.5)  # polite OSM delay

        log.debug("  OSM returned %d nodes", len(osm_nodes))

        for fe in fes:
            fe_id = fe[0]
            fe_name = fe[1] or ""
            lic_name = fe[2] or ""
            unit_no = fe[3]
            grade = fe[4]
            lic_no = fe[5]

            # Match to OSM node by name similarity
            osm_cuisine = None
            osm_hours = None
            osm_id = None
            osm_lat = None
            osm_lng = None

            for node in osm_nodes:
                node_tags = node.get("tags", {})
                node_name = node_tags.get("name", "")
                if not node_name:
                    continue
                sim = name_similarity(fe_name, node_name)
                if sim >= 85:
                    osm_cuisine = osm_to_cuisine(node_tags)
                    osm_hours = osm_to_hours(node_tags)
                    osm_id = str(node.get("id"))
                    osm_lat = node.get("lat")
                    osm_lng = node.get("lon")
                    break

            # Build stall record
            cuisine = osm_cuisine  # Google Places would go here with API key
            hours = json.dumps(osm_hours) if osm_hours else None
            stall_lat = osm_lat or lat  # fall back to centre coords
            stall_lng = osm_lng or lng
            score = calc_score(fe_name, cuisine, grade, hours, stall_lat)

            existing = conn.execute("SELECT id FROM stalls WHERE licence_no=?", (lic_no,)).fetchone()
            if existing:
                conn.execute(
                    """UPDATE stalls SET name=?, licensee_name=?, unit_no=?, cuisine_type=?,
                       opening_hours=?, lat=?, lng=?, safe_grade=?, osm_id=?,
                       hawker_centre_id=?, food_est_id=?,
                       completeness_score=?, last_enriched=?
                       WHERE licence_no=?""",
                    (fe_name, lic_name, unit_no, cuisine, hours, stall_lat, stall_lng,
                     grade, osm_id, cid, fe_id, score, NOW_SGT, lic_no),
                )
                updated += 1
            else:
                conn.execute(
                    """INSERT INTO stalls
                       (hawker_centre_id, food_est_id, name, licensee_name, unit_no,
                        cuisine_type, opening_hours, lat, lng, safe_grade,
                        licence_no, osm_id, completeness_score, last_enriched)
                       VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
                    (cid, fe_id, fe_name, lic_name, unit_no,
                     cuisine, hours, stall_lat, stall_lng, grade,
                     lic_no, osm_id, score, NOW_SGT),
                )
                inserted += 1

        conn.commit()

    # Write conflicts CSV
    if conflicts:
        with open(CONFLICTS_PATH, "w", encoding="utf-8") as f:
            f.write("licence_no,field,source_a,source_b,value_a,value_b\n")
            for c in conflicts:
                f.write(",".join(str(x) for x in c) + "\n")
        log.info("Conflicts written to %s", CONFLICTS_PATH)

    return {"inserted": inserted, "updated": updated}


# ── Google Places stub ────────────────────────────────────────────────────

def enrich_google_places(conn: sqlite3.Connection, api_key: str):
    """
    Stub: Google Places Nearby Search per hawker centre.
    Enable by setting GOOGLE_PLACES_API_KEY in environment.
    """
    log.info("Google Places enrichment skipped (no API key set)")
    # Implementation: for each centre lat/lng, call:
    # https://maps.googleapis.com/maps/api/place/nearbysearch/json
    #   ?location={lat},{lng}&radius=100&type=restaurant&key={api_key}
    # Then match by name similarity and upsert stalls.google_place_id + cuisine_tags


# ── Main ──────────────────────────────────────────────────────────────────

def run():
    import os
    log.info("=== Phase 4 — Data Enrichment ===")
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    migrate_db(conn)

    stats = populate_stalls(conn)

    total_stalls = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    with_cuisine = conn.execute("SELECT COUNT(*) FROM stalls WHERE cuisine_type IS NOT NULL").fetchone()[0]
    with_hours   = conn.execute("SELECT COUNT(*) FROM stalls WHERE opening_hours IS NOT NULL").fetchone()[0]
    avg_score    = conn.execute("SELECT AVG(completeness_score) FROM stalls").fetchone()[0] or 0

    log.info("=== Enrichment complete ===")
    log.info("Total stalls: %d | Inserted: %d | Updated: %d", total_stalls, stats["inserted"], stats["updated"])
    log.info("With cuisine: %d | With hours: %d | Avg score: %.1f/100", with_cuisine, with_hours, avg_score)

    # If Google Places key available
    api_key = os.getenv("GOOGLE_PLACES_API_KEY", "")
    if api_key:
        enrich_google_places(conn, api_key)
    else:
        log.info("Set GOOGLE_PLACES_API_KEY env var to enable Google Places enrichment")

    conn.close()
    return {"total_stalls": total_stalls, "with_cuisine": with_cuisine,
            "with_hours": with_hours, "avg_score": round(avg_score, 1)}


if __name__ == "__main__":
    result = run()
    print("\nEnrichment complete:")
    for k, v in result.items():
        print(f"  {k}: {v}")
