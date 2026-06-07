"""
Phase 2 — Data Ingestion Pipeline
Fetches NEA hawker centre data from data.gov.sg and populates hawker.db.
Run: python ingest_govdata.py
"""

import re
import sys
import sqlite3
import logging
import requests
from datetime import datetime, timezone
from pathlib import Path

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger(__name__)

DB_PATH = Path(__file__).parent / "hawker.db"
SCHEMA_PATH = Path(__file__).parent / "schema.sql"
API_BASE = "https://data.gov.sg/api/action/datastore_search"
NOW_SGT = datetime.now(timezone.utc).astimezone().isoformat()

SESSION = requests.Session()
SESSION.headers.update({"User-Agent": "sg-hawker-api/1.0"})


# ── DB helpers ────────────────────────────────────────────────────────────

def get_db() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA foreign_keys=ON")
    return conn


def init_db(conn: sqlite3.Connection):
    schema = SCHEMA_PATH.read_text(encoding="utf-8")
    conn.executescript(schema)
    conn.commit()
    log.info("Schema initialised at %s", DB_PATH)


# ── API pagination ────────────────────────────────────────────────────────

def fetch_all(resource_id: str, page_size: int = 100) -> list[dict]:
    records = []
    offset = 0
    while True:
        r = SESSION.get(
            API_BASE,
            params={"resource_id": resource_id, "limit": page_size, "offset": offset},
            timeout=30,
        )
        r.raise_for_status()
        result = r.json().get("result", {})
        batch = result.get("records", [])
        records.extend(batch)
        log.info("  Fetched %d records (offset %d, total so far %d)", len(batch), offset, len(records))
        if len(batch) < page_size:
            break
        offset += page_size
    return records


# ── Postal code extraction ────────────────────────────────────────────────

def extract_postal(text: str) -> str | None:
    """Extract 6-digit Singapore postal code from address strings like 'S(289876)'."""
    if not text:
        return None
    m = re.search(r"S\((\d{6})\)", text) or re.search(r"\b(\d{6})\b", text)
    return m.group(1) if m else None


# ── Source D: NEA Hawker Centres (master — has lat/lng) ─────────────────

def ingest_source_d(conn: sqlite3.Connection) -> dict:
    """NEA Hawker Centres dataset — 123 centres with lat/lng, address, stall counts."""
    log.info("Ingesting Source D: NEA Hawker Centres (d_bda4baa634dd1cc7a6c7cad5f19e2d68)")
    records = fetch_all("d_bda4baa634dd1cc7a6c7cad5f19e2d68")

    inserted = updated = skipped = 0
    for rec in records:
        name = (rec.get("name") or "").strip()
        if not name:
            skipped += 1
            continue

        address = (rec.get("address_myenv") or "").strip()
        postal = extract_postal(address)

        try:
            lat = float(rec["latitude_hc"]) if rec.get("latitude_hc") else None
            lng = float(rec["longitude_hc"]) if rec.get("longitude_hc") else None
        except (ValueError, TypeError):
            lat = lng = None

        def safe_int(v):
            try:
                return int(v) if v else None
            except (ValueError, TypeError):
                return None

        total = safe_int(rec.get("no_of_food_stalls", 0)) or 0
        total += safe_int(rec.get("no_of_market_stalls", 0)) or 0

        existing = conn.execute(
            "SELECT id FROM hawker_centres WHERE name = ? AND (postal_code = ? OR postal_code IS NULL)",
            (name, postal),
        ).fetchone()

        if existing:
            conn.execute(
                """UPDATE hawker_centres SET
                   address=?, postal_code=?, lat=?, lng=?,
                   total_stalls=?, cooked_food_stalls=?, market_produce_stalls=?,
                   status=?, photo_url=?, description=?, google_3d_view=?,
                   google_for_stall=?, serial_no=?, source=?, last_updated=?
                   WHERE id=?""",
                (
                    address, postal, lat, lng,
                    total,
                    safe_int(rec.get("no_of_food_stalls")),
                    safe_int(rec.get("no_of_market_stalls")),
                    rec.get("status"), rec.get("photourl"),
                    rec.get("description_myenv"), rec.get("google_3d_view"),
                    rec.get("google_for_stall"), rec.get("serial_no"),
                    "NEA_source_d", NOW_SGT, existing["id"],
                ),
            )
            updated += 1
        else:
            conn.execute(
                """INSERT INTO hawker_centres
                   (name, address, postal_code, lat, lng,
                    total_stalls, cooked_food_stalls, market_produce_stalls,
                    status, photo_url, description, google_3d_view,
                    google_for_stall, serial_no, source, last_updated)
                   VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
                (
                    name, address, postal, lat, lng,
                    total,
                    safe_int(rec.get("no_of_food_stalls")),
                    safe_int(rec.get("no_of_market_stalls")),
                    rec.get("status"), rec.get("photourl"),
                    rec.get("description_myenv"), rec.get("google_3d_view"),
                    rec.get("google_for_stall"), rec.get("serial_no"),
                    "NEA_source_d", NOW_SGT,
                ),
            )
            inserted += 1

    conn.commit()
    log.info("Source D: inserted=%d updated=%d skipped=%d", inserted, updated, skipped)
    return {"inserted": inserted, "updated": updated, "skipped": skipped}


# ── Source B: NEA Markets & Hawker Centres list (stall counts + type) ────

def ingest_source_b(conn: sqlite3.Connection) -> dict:
    """NEA Markets list — adds type_of_centre + owner, fills gaps where Source D missing."""
    log.info("Ingesting Source B: NEA Markets list (d_68a42f09f350881996d83f9cd73ab02f)")
    records = fetch_all("d_68a42f09f350881996d83f9cd73ab02f")

    matched = inserted = skipped = 0
    for rec in records:
        name = (rec.get("name_of_centre") or "").strip()
        location = (rec.get("location_of_centre") or "").strip()
        postal = extract_postal(location)
        type_centre = rec.get("type_of_centre", "").strip()
        owner = rec.get("owner", "").strip()

        def safe_int(v):
            try:
                return int(v) if v else None
            except (ValueError, TypeError):
                return None

        total_stalls = safe_int(rec.get("no_of_stalls"))
        cooked = safe_int(rec.get("no_of_cooked_food_stalls"))
        market = safe_int(rec.get("no_of_mkt_produce_stalls"))

        # Try to match to existing centre by postal code, then by name
        existing = None
        if postal:
            existing = conn.execute(
                "SELECT id FROM hawker_centres WHERE postal_code = ?", (postal,)
            ).fetchone()

        if not existing:
            # Fallback: exact name match
            existing = conn.execute(
                "SELECT id FROM hawker_centres WHERE name = ?", (name,)
            ).fetchone()

        if existing:
            # Update type/owner fields that Source D doesn't have
            conn.execute(
                """UPDATE hawker_centres SET
                   type_of_centre=COALESCE(type_of_centre, ?),
                   owner=COALESCE(owner, ?),
                   total_stalls=COALESCE(total_stalls, ?),
                   cooked_food_stalls=COALESCE(cooked_food_stalls, ?),
                   market_produce_stalls=COALESCE(market_produce_stalls, ?)
                   WHERE id=?""",
                (type_centre, owner, total_stalls, cooked, market, existing["id"]),
            )
            matched += 1
        else:
            # Insert centres that Source D doesn't have (e.g., private/NTUC)
            conn.execute(
                """INSERT OR IGNORE INTO hawker_centres
                   (name, address, postal_code, type_of_centre, owner,
                    total_stalls, cooked_food_stalls, market_produce_stalls,
                    source, last_updated)
                   VALUES (?,?,?,?,?,?,?,?,?,?)""",
                (name, location, postal, type_centre, owner,
                 total_stalls, cooked, market, "NEA_source_b", NOW_SGT),
            )
            inserted += 1

    conn.commit()
    log.info("Source B: matched=%d inserted_new=%d skipped=%d", matched, inserted, skipped)
    return {"matched": matched, "inserted": inserted, "skipped": skipped}


# ── Main ──────────────────────────────────────────────────────────────────

def run() -> dict:
    log.info("=== SG Hawker API — Phase 2 Ingestion ===")
    conn = get_db()
    init_db(conn)

    stats = {}
    stats["source_d"] = ingest_source_d(conn)
    stats["source_b"] = ingest_source_b(conn)

    total_centres = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
    log.info("Total hawker_centres in DB: %d", total_centres)

    # Quick summary
    sample = conn.execute(
        "SELECT name, postal_code, lat, lng, type_of_centre, total_stalls FROM hawker_centres LIMIT 5"
    ).fetchall()
    log.info("Sample records:")
    for row in sample:
        log.info("  %s | postal=%s | lat=%.4f lng=%.4f | type=%s | stalls=%s",
                 row[0][:40], row[1], row[2] or 0, row[3] or 0, row[4], row[5])

    conn.close()
    stats["total_centres"] = total_centres
    return stats


if __name__ == "__main__":
    result = run()
    print("\nIngestion complete:")
    print(f"  Source D: {result['source_d']}")
    print(f"  Source B: {result['source_b']}")
    print(f"  Total centres in DB: {result['total_centres']}")
