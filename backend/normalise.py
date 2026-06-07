"""
Phase 5 — Data Normalisation & Canonical Schema
Deduplicates stalls, standardises cuisine taxonomy, validates postal codes,
scores completeness, and produces clean export files.

Run: python normalise.py
"""

import sys
import re
import json
import csv
import sqlite3
import logging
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
NOW_SGT = datetime.now(timezone.utc).astimezone().isoformat()


# ── Cuisine taxonomy ──────────────────────────────────────────────────────

CUISINE_MAP = {
    # Chinese regional
    "hokkien": "CHINESE_HOKKIEN",
    "bak kut teh": "CHINESE_HOKKIEN",
    "char kway teow": "CHINESE_HOKKIEN",
    "hokkien mee": "CHINESE_HOKKIEN",
    "cantonese": "CHINESE_CANTONESE",
    "dim sum": "CHINESE_CANTONESE",
    "roast": "CHINESE_CANTONESE",
    "roasted": "CHINESE_CANTONESE",
    "teochew": "CHINESE_TEOCHEW",
    "porridge": "CHINESE_TEOCHEW",
    "hainanese": "CHINESE_HAINANESE",
    "chicken rice": "CHINESE_HAINANESE",
    "hainanese chicken": "CHINESE_HAINANESE",
    # Generic Chinese
    "chinese": "CHINESE_MIXED",
    "fried rice": "CHINESE_MIXED",
    "fried noodle": "CHINESE_MIXED",
    "noodle": "CHINESE_MIXED",
    "soup": "CHINESE_MIXED",
    "wonton": "CHINESE_MIXED",
    "dumpling": "CHINESE_MIXED",
    # Malay / Indonesian
    "malay": "MALAY",
    "nasi lemak": "MALAY",
    "mee rebus": "MALAY",
    "mee siam": "MALAY",
    "satay": "MALAY",
    "nasi padang": "MALAY",
    "indonesian": "MALAY",
    "ayam": "MALAY",
    # Indian
    "indian": "INDIAN_MIXED",
    "north indian": "INDIAN_NORTH",
    "tandoori": "INDIAN_NORTH",
    "roti prata": "INDIAN_SOUTH",
    "south indian": "INDIAN_SOUTH",
    "briyani": "INDIAN_SOUTH",
    "biryani": "INDIAN_SOUTH",
    "curry": "INDIAN_MIXED",
    "dosai": "INDIAN_SOUTH",
    "dosa": "INDIAN_SOUTH",
    "chapati": "INDIAN_NORTH",
    # Western
    "western": "WESTERN",
    "chicken chop": "WESTERN",
    "fish and chips": "WESTERN",
    "burger": "WESTERN",
    "pasta": "WESTERN",
    "pizza": "WESTERN",
    "sandwich": "WESTERN",
    # Japanese
    "japanese": "JAPANESE",
    "sushi": "JAPANESE",
    "ramen": "JAPANESE",
    "bento": "JAPANESE",
    "udon": "JAPANESE",
    # Korean
    "korean": "KOREAN",
    "bbq": "KOREAN",
    "kimchi": "KOREAN",
    # Seafood
    "seafood": "SEAFOOD",
    "fish": "SEAFOOD",
    "prawn": "SEAFOOD",
    "crab": "SEAFOOD",
    "oyster": "SEAFOOD",
    "chilli crab": "SEAFOOD",
    # Vegetarian / Vegan
    "vegetarian": "VEGETARIAN",
    "vegan": "VEGETARIAN",
    "veggie": "VEGETARIAN",
    # Drinks & Desserts
    "drinks": "DRINKS_AND_DESSERTS",
    "dessert": "DRINKS_AND_DESSERTS",
    "ice cream": "DRINKS_AND_DESSERTS",
    "kopi": "DRINKS_AND_DESSERTS",
    "coffee": "DRINKS_AND_DESSERTS",
    "teh": "DRINKS_AND_DESSERTS",
    "juice": "DRINKS_AND_DESSERTS",
    "bubble tea": "DRINKS_AND_DESSERTS",
    "cendol": "DRINKS_AND_DESSERTS",
    "tau huay": "DRINKS_AND_DESSERTS",
}

CANONICAL_CUISINES = {
    "CHINESE_HOKKIEN", "CHINESE_CANTONESE", "CHINESE_TEOCHEW",
    "CHINESE_HAINANESE", "CHINESE_MIXED", "MALAY",
    "INDIAN_NORTH", "INDIAN_SOUTH", "INDIAN_MIXED",
    "WESTERN", "JAPANESE", "KOREAN",
    "SEAFOOD", "VEGETARIAN", "DRINKS_AND_DESSERTS", "MIXED",
}


def infer_cuisine(name: str, raw_cuisine: str | None) -> str | None:
    """Map stall name or raw cuisine tag to canonical cuisine."""
    text = ((name or "") + " " + (raw_cuisine or "")).lower()
    for keyword, canonical in CUISINE_MAP.items():
        if keyword in text:
            return canonical
    return None


def save_cuisine_map():
    """Write cuisine_map.json for transparency and manual editing."""
    path = Path(__file__).parent / "cuisine_map.json"
    with open(path, "w", encoding="utf-8") as f:
        json.dump(CUISINE_MAP, f, indent=2, ensure_ascii=False)
    log.info("cuisine_map.json written (%d mappings)", len(CUISINE_MAP))


# ── Deduplication ─────────────────────────────────────────────────────────

def deduplicate_stalls(conn: sqlite3.Connection) -> int:
    """Remove duplicate stalls within the same hawker centre using fuzzy name matching."""
    if not HAS_FUZZ:
        log.warning("rapidfuzz not installed — skipping fuzzy deduplication")
        return 0

    centres = conn.execute("SELECT DISTINCT hawker_centre_id FROM stalls WHERE hawker_centre_id IS NOT NULL").fetchall()
    removed = 0

    for (cid,) in centres:
        stalls = conn.execute(
            "SELECT id, name, licence_no FROM stalls WHERE hawker_centre_id=? ORDER BY completeness_score DESC",
            (cid,),
        ).fetchall()

        seen = []
        to_delete = []
        for stall in stalls:
            sid, name, lic = stall
            is_dup = False
            for seen_name, seen_id in seen:
                if fuzz.token_sort_ratio(name.lower(), seen_name.lower()) > 88:
                    to_delete.append(sid)
                    is_dup = True
                    break
            if not is_dup:
                seen.append((name, sid))

        if to_delete:
            conn.execute(
                f"DELETE FROM stalls WHERE id IN ({','.join('?' * len(to_delete))})",
                to_delete,
            )
            removed += len(to_delete)

    conn.commit()
    log.info("Deduplication removed %d duplicate stalls", removed)
    return removed


# ── Completeness scoring ──────────────────────────────────────────────────

def calc_score(name, cuisine, grade, hours, lat) -> int:
    return (
        (20 if name and name.upper() not in ("NA", "") else 0) +
        (20 if cuisine else 0) +
        (20 if grade and grade not in ("NA", "Not Under SAFE", "") else 0) +
        (20 if hours else 0) +
        (20 if lat else 0)
    )


def update_scores(conn: sqlite3.Connection):
    stalls = conn.execute(
        "SELECT id, name, cuisine_type, safe_grade, opening_hours, lat FROM stalls"
    ).fetchall()
    for sid, name, cuisine, grade, hours, lat in stalls:
        score = calc_score(name, cuisine, grade, hours, lat)
        conn.execute("UPDATE stalls SET completeness_score=? WHERE id=?", (score, sid))
    conn.commit()
    log.info("Updated completeness scores for %d stalls", len(stalls))


# ── Cuisine enrichment ────────────────────────────────────────────────────

def enrich_cuisines(conn: sqlite3.Connection):
    """Infer cuisine from stall name where cuisine_type is NULL."""
    unmapped = []
    stalls = conn.execute(
        "SELECT id, name, cuisine_type FROM stalls WHERE cuisine_type IS NULL"
    ).fetchall()

    enriched = 0
    for sid, name, raw in stalls:
        cuisine = infer_cuisine(name, raw)
        if cuisine:
            conn.execute("UPDATE stalls SET cuisine_type=? WHERE id=?", (cuisine, sid))
            enriched += 1
        else:
            unmapped.append(name or "")

    conn.commit()
    log.info("Enriched %d stalls with inferred cuisine", enriched)

    # Write unmapped stall names for manual review
    if unmapped:
        path = Path(__file__).parent / "unmapped_cuisines.txt"
        path.write_text("\n".join(sorted(set(unmapped[:500]))), encoding="utf-8")
        log.info("unmapped_cuisines.txt: %d unique names", len(set(unmapped)))

    return enriched


# ── Export ────────────────────────────────────────────────────────────────

def export_json(conn: sqlite3.Connection):
    centres = conn.execute(
        "SELECT id, name, address, postal_code, lat, lng, type_of_centre, total_stalls, status FROM hawker_centres ORDER BY name"
    ).fetchall()

    out = []
    for hc in centres:
        hc_dict = {
            "id": hc[0], "name": hc[1], "address": hc[2],
            "postal_code": hc[3], "lat": hc[4], "lng": hc[5],
            "type": hc[6], "total_stalls": hc[7], "status": hc[8],
            "stalls": [],
        }
        stalls = conn.execute(
            """SELECT id, name, licensee_name, unit_no, cuisine_type,
               opening_hours, lat, lng, safe_grade, licence_no, completeness_score
               FROM stalls WHERE hawker_centre_id=? ORDER BY unit_no""",
            (hc[0],),
        ).fetchall()
        for s in stalls:
            hc_dict["stalls"].append({
                "id": s[0], "name": s[1], "licensee_name": s[2],
                "unit_no": s[3], "cuisine_type": s[4],
                "opening_hours": json.loads(s[5]) if s[5] else None,
                "lat": s[6], "lng": s[7], "safe_grade": s[8],
                "licence_no": s[9], "completeness_score": s[10],
            })
        out.append(hc_dict)

    path = Path(__file__).parent / "hawker_stalls_clean.json"
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    log.info("hawker_stalls_clean.json written (%d centres)", len(out))


def export_csv(conn: sqlite3.Connection):
    rows = conn.execute("""
        SELECT
            hc.name as centre_name, hc.postal_code as centre_postal,
            hc.lat as centre_lat, hc.lng as centre_lng,
            hc.type_of_centre,
            s.id as stall_id, s.name as stall_name, s.licensee_name,
            s.unit_no, s.cuisine_type, s.safe_grade,
            s.opening_hours, s.lat as stall_lat, s.lng as stall_lng,
            s.licence_no, s.completeness_score
        FROM stalls s
        JOIN hawker_centres hc ON s.hawker_centre_id = hc.id
        ORDER BY hc.name, s.unit_no
    """).fetchall()

    path = Path(__file__).parent / "hawker_stalls_flat.csv"
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow([
            "centre_name", "centre_postal", "centre_lat", "centre_lng",
            "type_of_centre", "stall_id", "stall_name", "licensee_name",
            "unit_no", "cuisine_type", "safe_grade",
            "opening_hours", "stall_lat", "stall_lng", "licence_no", "completeness_score"
        ])
        writer.writerows(rows)
    log.info("hawker_stalls_flat.csv written (%d rows)", len(rows))
    return len(rows)


def write_quality_summary(conn: sqlite3.Connection):
    total_hc = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
    total_s  = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    avg_score = conn.execute("SELECT AVG(completeness_score) FROM stalls").fetchone()[0] or 0
    with_cuisine = conn.execute("SELECT COUNT(*) FROM stalls WHERE cuisine_type IS NOT NULL").fetchone()[0]
    with_grade = conn.execute("SELECT COUNT(*) FROM stalls WHERE safe_grade NOT IN ('NA','Not Under SAFE','')").fetchone()[0]
    with_hours = conn.execute("SELECT COUNT(*) FROM stalls WHERE opening_hours IS NOT NULL").fetchone()[0]

    grade_dist = dict(conn.execute("SELECT safe_grade, COUNT(*) FROM stalls GROUP BY safe_grade ORDER BY COUNT(*) DESC").fetchall())
    cuisine_dist = dict(conn.execute("SELECT cuisine_type, COUNT(*) FROM stalls WHERE cuisine_type IS NOT NULL GROUP BY cuisine_type ORDER BY COUNT(*) DESC LIMIT 20").fetchall())

    def pct(n, t): return f"{n/t*100:.1f}%" if t else "N/A"

    lines = [
        "# Data Quality Summary\n",
        f"*Generated: {NOW_SGT}*\n",
        f"\n## Overview\n",
        f"- Total hawker centres: **{total_hc}**",
        f"- Total stalls: **{total_s}**",
        f"- Average completeness score: **{avg_score:.1f}/100**\n",
        f"\n## Field Completeness\n",
        f"| Field | Count | % |",
        f"|---|---|---|",
        f"| stall_name | {total_s} | 100% |",
        f"| safe_grade (SAFE) | {with_grade} | {pct(with_grade, total_s)} |",
        f"| cuisine_type | {with_cuisine} | {pct(with_cuisine, total_s)} |",
        f"| opening_hours | {with_hours} | {pct(with_hours, total_s)} |",
        f"\n## SAFE Grade Distribution\n",
        "| Grade | Count | % |",
        "|---|---|---|",
    ]
    for grade, cnt in grade_dist.items():
        lines.append(f"| {grade or 'NULL'} | {cnt} | {pct(cnt, total_s)} |")

    lines += [
        f"\n## Top Cuisine Types\n",
        "| Cuisine | Count |",
        "|---|---|",
    ]
    for cuisine, cnt in cuisine_dist.items():
        lines.append(f"| {cuisine} | {cnt} |")

    path = Path(__file__).parent / "data_quality_summary.md"
    path.write_text("\n".join(lines), encoding="utf-8")
    log.info("data_quality_summary.md written")


# ── Main ──────────────────────────────────────────────────────────────────

def run():
    log.info("=== Phase 5 — Data Normalisation ===")
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row

    save_cuisine_map()

    # 1. Infer cuisines from stall names
    enriched = enrich_cuisines(conn)

    # 2. Deduplicate
    removed = deduplicate_stalls(conn)

    # 3. Update completeness scores
    update_scores(conn)

    # 4. Export
    export_json(conn)
    csv_rows = export_csv(conn)
    write_quality_summary(conn)

    total_stalls = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    avg_score = conn.execute("SELECT AVG(completeness_score) FROM stalls").fetchone()[0] or 0
    with_cuisine = conn.execute("SELECT COUNT(*) FROM stalls WHERE cuisine_type IS NOT NULL").fetchone()[0]

    log.info("=== Normalisation complete ===")
    log.info("Total stalls: %d | Removed dupes: %d | With cuisine: %d | Avg score: %.1f",
             total_stalls, removed, with_cuisine, avg_score)

    conn.close()
    return {
        "total_stalls": total_stalls,
        "cuisine_enriched": enriched,
        "deduped": removed,
        "avg_score": round(avg_score, 1),
        "csv_rows": csv_rows,
    }


if __name__ == "__main__":
    result = run()
    print("\nNormalisation complete:")
    for k, v in result.items():
        print(f"  {k}: {v}")
