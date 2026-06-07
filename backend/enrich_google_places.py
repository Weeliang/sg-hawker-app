"""
Google Places enrichment — fills opening_hours for stalls that have none.

Usage:
    python enrich_google_places.py [--dry-run] [--limit N] [--reset-failed]
                                   [--skip-find] [--skip-detail]

Phases:
    1. FIND   — Find Place from Text → store google_place_id
                Skips stalls that already have one (resume-safe).
    2. DETAIL — Place Details → store opening_hours JSON
                Skips stalls that already have opening_hours (resume-safe).

Cost (Maps Platform pricing, USD):
    Phase 1  Find Place from Text : $5.00  / 1,000 = $0.005 / stall
    Phase 2  Place Details        : $17.00 / 1,000 = $0.017 / stall
    For 9,000 stalls at ~30% match: Phase1 $45 + Phase2 ~$46 ≈ $90 total

    Run with --dry-run first to confirm before spending.

Rate: 5 QPS (Google default limit is 10; staying at half for safety).
Resume: re-running skips already-enriched rows; use --reset-failed to retry
        stalls where Phase 1 returned ZERO_RESULTS.
"""

import os
import sys
import json
import time
import sqlite3
import logging
import argparse
from pathlib import Path
from datetime import datetime, timezone

import requests

# ── Paths ─────────────────────────────────────────────────────────────────────

DB_PATH  = Path(__file__).parent / "hawker.db"
ENV_PATH = Path(__file__).parent / ".env"

# ── Google Places API endpoints (legacy REST — widely supported) ───────────────

FIND_URL   = "https://maps.googleapis.com/maps/api/place/findplacefromtext/json"
DETAIL_URL = "https://maps.googleapis.com/maps/api/place/details/json"

# Singapore bounding box for location bias (south,west|north,east)
SG_BIAS = "rectangle:1.1304,103.6020|1.4555,104.0945"

# ── Tuning ────────────────────────────────────────────────────────────────────

QPS        = 5            # requests per second (Google default cap is 10)
BATCH_SIZE = 50           # SQLite commit cadence
BACKOFF    = [2, 8, 30]   # seconds between retries on transient errors

NOW_ISO = datetime.now(timezone.utc).isoformat()

# ── Logging ───────────────────────────────────────────────────────────────────

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger(__name__)

# ── .env loader (no external dep) ─────────────────────────────────────────────

def load_env(path: Path) -> None:
    if not path.exists():
        return
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, _, val = line.partition("=")
            key = key.strip()
            val = val.strip().strip('"').strip("'")
            os.environ.setdefault(key, val)

# ── Rate limiter ──────────────────────────────────────────────────────────────

class RateLimiter:
    def __init__(self, qps: float):
        self._interval = 1.0 / qps
        self._last = 0.0

    def wait(self):
        gap = self._interval - (time.monotonic() - self._last)
        if gap > 0:
            time.sleep(gap)
        self._last = time.monotonic()

_limiter = RateLimiter(QPS)

# ── HTTP helper with exponential backoff ──────────────────────────────────────

def _get(url: str, params: dict) -> dict | None:
    for attempt, wait in enumerate(BACKOFF, 1):
        _limiter.wait()
        try:
            r = requests.get(url, params=params, timeout=15)
            data = r.json()
            status = data.get("status", "UNKNOWN")

            if status in ("OK", "ZERO_RESULTS"):
                return data

            if status == "OVER_QUERY_LIMIT":
                log.warning("OVER_QUERY_LIMIT — sleeping 60s (attempt %d)", attempt)
                time.sleep(60)
            elif status == "REQUEST_DENIED":
                log.error("REQUEST_DENIED — check API key and billing")
                return None
            elif status == "INVALID_REQUEST":
                log.warning("INVALID_REQUEST for %s", params.get("input", params.get("place_id")))
                return data  # return so callers can skip
            else:
                log.warning("status=%s attempt=%d/%d — wait %ds", status, attempt, len(BACKOFF), wait)
                time.sleep(wait)

        except requests.RequestException as exc:
            log.warning("HTTP error attempt %d/%d: %s — wait %ds", attempt, len(BACKOFF), exc, wait)
            time.sleep(wait)

    log.error("All retries failed for %s", url)
    return None

# ── Phase 1: Find Place ID ────────────────────────────────────────────────────

def find_place_id(name: str, centre_name: str, centre_address: str | None,
                  api_key: str) -> str | None:
    # Build a targeted query: stall name + centre name + optional street address
    addr_part = centre_address or centre_name or ""
    query = f"{name} {addr_part} Singapore".strip()

    data = _get(FIND_URL, {
        "input": query,
        "inputtype": "textquery",
        "fields": "place_id",
        "locationbias": SG_BIAS,
        "key": api_key,
    })
    if not data or data.get("status") != "OK":
        return None
    candidates = data.get("candidates", [])
    return candidates[0]["place_id"] if candidates else None

# ── Phase 2: Fetch opening hours via Place Details ────────────────────────────

def fetch_hours(place_id: str, api_key: str) -> dict | None:
    data = _get(DETAIL_URL, {
        "place_id": place_id,
        "fields": "opening_hours,name",
        "key": api_key,
    })
    if not data or data.get("status") != "OK":
        return None
    oh = data.get("result", {}).get("opening_hours")
    if not oh:
        return None
    return {
        "weekday_text": oh.get("weekday_text", []),
        "periods": oh.get("periods", []),
        "open_now": oh.get("open_now"),
        "source": "google_places",
    }

# ── DB helpers ────────────────────────────────────────────────────────────────

def ensure_columns(conn: sqlite3.Connection) -> None:
    cols = {r[1] for r in conn.execute("PRAGMA table_info(stalls)")}
    if "google_place_id" not in cols:
        conn.execute("ALTER TABLE stalls ADD COLUMN google_place_id TEXT")
    if "places_failed" not in cols:
        conn.execute("ALTER TABLE stalls ADD COLUMN places_failed INTEGER DEFAULT 0")
    conn.commit()

# ── Main ──────────────────────────────────────────────────────────────────────

def run(dry_run: bool, limit: int | None, reset_failed: bool,
        skip_find: bool, skip_detail: bool) -> None:

    load_env(ENV_PATH)
    api_key = os.environ.get("GOOGLE_PLACES_API_KEY", "").strip()
    if not api_key and not dry_run:
        log.error("GOOGLE_PLACES_API_KEY is not set in %s", ENV_PATH)
        sys.exit(1)

    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    ensure_columns(conn)

    if reset_failed:
        n = conn.execute("UPDATE stalls SET places_failed=0 WHERE places_failed=1").rowcount
        conn.commit()
        log.info("Reset %d failed stalls — they will be retried in Phase 1", n)

    # ── Phase 1: Find place IDs ───────────────────────────────────────────────

    if not skip_find:
        sql = """
            SELECT s.id, s.name,
                   hc.name    AS centre_name,
                   hc.address AS centre_address
            FROM   stalls s
            JOIN   hawker_centres hc ON hc.id = s.hawker_centre_id
            WHERE  s.google_place_id IS NULL
              AND (s.places_failed IS NULL OR s.places_failed = 0)
            ORDER  BY s.id
        """
        if limit:
            sql += f" LIMIT {limit}"
        rows = conn.execute(sql).fetchall()

        total = len(rows)
        log.info("=== Phase 1 FIND: %d stalls need a place_id ===", total)
        if dry_run:
            log.info("DRY RUN — showing first 5 queries:")
            for r in rows[:5]:
                query = f"{r['name']} {r['centre_address'] or r['centre_name']} Singapore"
                log.info("  Would search: %s", query)
        else:
            found = failed = 0
            for i, row in enumerate(rows, 1):
                place_id = find_place_id(
                    row["name"], row["centre_name"], row["centre_address"], api_key
                )
                if place_id:
                    conn.execute(
                        "UPDATE stalls SET google_place_id=?, last_enriched=? WHERE id=?",
                        (place_id, NOW_ISO, row["id"]),
                    )
                    found += 1
                    log.info("[%d/%d] FOUND  %-38s → %s", i, total, row["name"][:38], place_id)
                else:
                    conn.execute(
                        "UPDATE stalls SET places_failed=1 WHERE id=?",
                        (row["id"],),
                    )
                    failed += 1
                    log.info("[%d/%d] MISS   %s", i, total, row["name"][:50])

                if i % BATCH_SIZE == 0:
                    conn.commit()
                    log.info("  ── committed %d rows (found=%d failed=%d)", i, found, failed)

            conn.commit()
            log.info("Phase 1 complete — found=%d failed=%d / %d total", found, failed, total)

    # ── Phase 2: Fetch opening hours ──────────────────────────────────────────

    if not skip_detail:
        sql = """
            SELECT s.id, s.name, s.google_place_id
            FROM   stalls s
            WHERE  s.google_place_id IS NOT NULL
              AND  s.opening_hours IS NULL
            ORDER  BY s.id
        """
        if limit:
            sql += f" LIMIT {limit}"
        rows = conn.execute(sql).fetchall()

        total = len(rows)
        log.info("=== Phase 2 DETAIL: %d stalls have place_id but no hours ===", total)
        if dry_run:
            log.info("DRY RUN — would fetch details for %d place_ids", total)
        else:
            enriched = no_hours = 0
            for i, row in enumerate(rows, 1):
                hours = fetch_hours(row["google_place_id"], api_key)
                if hours:
                    conn.execute(
                        "UPDATE stalls SET opening_hours=?, last_enriched=? WHERE id=?",
                        (json.dumps(hours), NOW_ISO, row["id"]),
                    )
                    enriched += 1
                    log.info("[%d/%d] HOURS  %s", i, total, row["name"][:50])
                else:
                    no_hours += 1
                    log.info("[%d/%d] NO_HRS %s (place_id=%s)",
                             i, total, row["name"][:35], row["google_place_id"])

                if i % BATCH_SIZE == 0:
                    conn.commit()
                    log.info("  ── committed %d rows (enriched=%d no_hours=%d)", i, enriched, no_hours)

            conn.commit()
            log.info("Phase 2 complete — enriched=%d no_hours=%d / %d total", enriched, no_hours, total)

    # ── Summary stats ─────────────────────────────────────────────────────────

    total_s    = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    with_hours = conn.execute("SELECT COUNT(*) FROM stalls WHERE opening_hours IS NOT NULL").fetchone()[0]
    with_pid   = conn.execute("SELECT COUNT(*) FROM stalls WHERE google_place_id IS NOT NULL").fetchone()[0]
    failed_ct  = conn.execute("SELECT COUNT(*) FROM stalls WHERE places_failed=1").fetchone()[0]

    pct = 100 * with_hours / total_s if total_s else 0
    log.info("=== Database state ===")
    log.info("  Total stalls    : %d", total_s)
    log.info("  With hours      : %d  (%.0f%%)", with_hours, pct)
    log.info("  With place_id   : %d", with_pid)
    log.info("  Failed / not found: %d", failed_ct)

    # Rough cost (won't be exact because we don't know actual API calls made this run)
    est_cost = with_pid * 0.005 + with_hours * 0.017
    log.info("  Est. cumulative API cost: $%.2f", est_cost)

    conn.close()


# ── Entry point ───────────────────────────────────────────────────────────────

if __name__ == "__main__":
    ap = argparse.ArgumentParser(
        description="Enrich stall opening_hours via Google Places API",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    ap.add_argument("--dry-run",      action="store_true",
                    help="Print what would be done; no API calls, no DB writes")
    ap.add_argument("--limit",        type=int, metavar="N",
                    help="Process at most N stalls per phase (good for testing)")
    ap.add_argument("--reset-failed", action="store_true",
                    help="Clear places_failed=1 so those stalls are retried")
    ap.add_argument("--skip-find",    action="store_true",
                    help="Skip Phase 1; only run Phase 2 with existing place_ids")
    ap.add_argument("--skip-detail",  action="store_true",
                    help="Skip Phase 2; only run Phase 1 to collect place_ids")
    args = ap.parse_args()

    run(
        dry_run=args.dry_run,
        limit=args.limit,
        reset_failed=args.reset_failed,
        skip_find=args.skip_find,
        skip_detail=args.skip_detail,
    )
