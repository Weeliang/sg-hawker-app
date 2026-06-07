"""
Phase 3 — SFA Hygiene Grade Scraper
Fetches SAFE grades and stall data from sfa.gov.sg for all hawker centres in hawker.db.
Uses SFA's internal jQuery API (no DOM scraping needed).

Run: python ingest_sfa_grades.py
"""

import sys
import re
import json
import asyncio
import sqlite3
import logging
from datetime import datetime, timezone
from pathlib import Path

from playwright.async_api import async_playwright

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger(__name__)

DB_PATH = Path(__file__).parent / "hawker.db"
CACHE_DIR = Path(__file__).parent / "cache"
CACHE_DIR.mkdir(exist_ok=True)

SFA_URL = "https://www.sfa.gov.sg/tools-and-resources/track-records"
NOW_SGT = datetime.now(timezone.utc).astimezone().isoformat()
DELAY_SECONDS = 2.0  # polite scraping delay


# ── Schema migration (adds columns if not present) ────────────────────────

EXTRA_COLUMNS = [
    ("unit_no",        "TEXT"),
    ("licensee_name",  "TEXT"),
    ("type_of_business", "TEXT"),
    ("appl_type",      "TEXT"),
]

def migrate_db(conn: sqlite3.Connection):
    existing = {row[1] for row in conn.execute("PRAGMA table_info(food_establishments)").fetchall()}
    for col, dtype in EXTRA_COLUMNS:
        if col not in existing:
            conn.execute(f"ALTER TABLE food_establishments ADD COLUMN {col} {dtype}")
            log.info("Added column food_establishments.%s", col)
    conn.commit()


# ── Extract unit number from address string ────────────────────────────────

def extract_unit(address: str) -> str | None:
    m = re.search(r"(#\d{2}-\d+[A-Z]?)", address or "")
    return m.group(1) if m else None


def extract_postal(address: str) -> str | None:
    m = re.search(r"Singapore\s+(\d{6})", address or "", re.IGNORECASE)
    if not m:
        m = re.search(r"\b(\d{6})\b", address or "")
    return m.group(1) if m else None


# ── SFA API caller (runs inside Playwright page context) ─────────────────

SFA_JS = """
(postal) => new Promise((resolve) => {
    $.get('/api/TrackRecord/GetTrackRecord', {
        postalCode: postal,
        establishmentAddress: '',
        licenceNumber: '',
        businessName: '',
        licenseeName: '',
        typeOfFoodBussiness: '',
        isShowLicenceSuspended: false,
        grades: ''
    }, resolve).fail((e) => resolve({data: [], _error: e.status}));
})
"""


async def fetch_by_postal(page, postal: str) -> list[dict]:
    """Call SFA GetTrackRecord API from within the Playwright page context."""
    result = await page.evaluate(SFA_JS, postal)
    if isinstance(result, dict) and result.get("_error"):
        log.warning("SFA API error for postal %s: HTTP %s", postal, result["_error"])
        return []
    return result.get("data", []) if isinstance(result, dict) else []


# ── DB upsert ─────────────────────────────────────────────────────────────

def upsert_establishment(conn: sqlite3.Connection, rec: dict, centre_id: int | None) -> str:
    """Upsert one food establishment record. Returns 'inserted'|'updated'|'skipped'."""
    lic = (rec.get("licenceNumber") or "").strip()
    if not lic:
        return "skipped"

    business_name = (rec.get("businessName") or "").strip()
    licensee_name = (rec.get("licenseeName") or "").strip()
    address = (rec.get("establishmentAddress") or "").strip()
    grade = (rec.get("grades") or "").strip()
    type_biz = (rec.get("typeOfFoodBussiness") or "").strip()
    appl_type = (rec.get("applType") or "").strip()
    unit_no = extract_unit(address)
    postal = extract_postal(address)

    # Use licensee name as stall name when businessName is "NA" or blank
    name = business_name if business_name and business_name.upper() != "NA" else licensee_name

    existing = conn.execute(
        "SELECT id FROM food_establishments WHERE licence_no = ?", (lic,)
    ).fetchone()

    if existing:
        conn.execute(
            """UPDATE food_establishments SET
               name=?, address=?, postal_code=?, unit_no=?,
               safe_grade=?, licensee_name=?, type_of_business=?,
               appl_type=?, hawker_centre_id=COALESCE(hawker_centre_id,?),
               source=?, last_updated=?
               WHERE licence_no=?""",
            (name, address, postal, unit_no, grade, licensee_name,
             type_biz, appl_type, centre_id, "SFA_scrape", NOW_SGT, lic),
        )
        return "updated"
    else:
        conn.execute(
            """INSERT INTO food_establishments
               (licence_no, name, address, postal_code, unit_no,
                safe_grade, licensee_name, type_of_business, appl_type,
                hawker_centre_id, source, last_updated)
               VALUES (?,?,?,?,?,?,?,?,?,?,?,?)""",
            (lic, name, address, postal, unit_no, grade, licensee_name,
             type_biz, appl_type, centre_id, "SFA_scrape", NOW_SGT),
        )
        return "inserted"


# ── Main scraper ──────────────────────────────────────────────────────────

async def run():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    migrate_db(conn)

    # Load all postal codes from hawker_centres
    centres = conn.execute(
        "SELECT id, name, postal_code FROM hawker_centres WHERE postal_code IS NOT NULL ORDER BY id"
    ).fetchall()
    log.info("Loaded %d centres with postal codes", len(centres))

    inserted = updated = skipped = errors = 0
    all_raw = []

    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page(
            user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"
        )

        log.info("Loading SFA track records page to establish session...")
        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(2)

        for i, centre in enumerate(centres):
            postal = centre["postal_code"]
            name = centre["name"][:45]
            centre_id = centre["id"]

            log.info("[%d/%d] %s (postal %s)", i + 1, len(centres), name, postal)

            records = await fetch_by_postal(page, postal)

            if not records:
                log.info("  No records returned")
                errors += 1
                await asyncio.sleep(DELAY_SECONDS)
                continue

            # Cache raw response
            cache_file = CACHE_DIR / f"sfa_{postal}.json"
            cache_file.write_text(
                json.dumps(records, ensure_ascii=False, indent=2), encoding="utf-8"
            )

            log.info("  %d establishments found", len(records))
            all_raw.extend(records)

            for rec in records:
                status = upsert_establishment(conn, rec, centre_id)
                if status == "inserted":
                    inserted += 1
                elif status == "updated":
                    updated += 1
                else:
                    skipped += 1

            conn.commit()
            await asyncio.sleep(DELAY_SECONDS)

        await browser.close()

    total_fe = conn.execute("SELECT COUNT(*) FROM food_establishments").fetchone()[0]
    grade_dist = dict(conn.execute(
        "SELECT safe_grade, COUNT(*) FROM food_establishments GROUP BY safe_grade"
    ).fetchall())

    log.info("=== Ingestion complete ===")
    log.info("Inserted: %d | Updated: %d | Skipped: %d | Errors: %d", inserted, updated, skipped, errors)
    log.info("Total food_establishments: %d", total_fe)
    log.info("Grade distribution: %s", grade_dist)

    conn.close()
    return {
        "inserted": inserted, "updated": updated, "skipped": skipped,
        "errors": errors, "total_establishments": total_fe, "grade_dist": grade_dist,
    }


if __name__ == "__main__":
    result = asyncio.run(run())
    print("\nSFA scrape complete:")
    for k, v in result.items():
        print(f"  {k}: {v}")
