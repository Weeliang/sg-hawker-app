"""
Phase 3 — Data Quality Report
Analyses hawker.db and prints a summary of data completeness.
Run: python data_quality_report.py
"""

import sys
import sqlite3
from pathlib import Path

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

DB_PATH = Path(__file__).parent / "hawker.db"


def pct(n: int, total: int) -> str:
    return f"{n/total*100:.1f}%" if total else "N/A"


def run():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row

    print("=" * 60)
    print("  SG Hawker API -- Data Quality Report")
    print("=" * 60)

    # ── Hawker Centres ────────────────────────────────────────────
    total_hc = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
    with_lat  = conn.execute("SELECT COUNT(*) FROM hawker_centres WHERE lat IS NOT NULL").fetchone()[0]
    with_postal = conn.execute("SELECT COUNT(*) FROM hawker_centres WHERE postal_code IS NOT NULL").fetchone()[0]
    with_type = conn.execute("SELECT COUNT(*) FROM hawker_centres WHERE type_of_centre IS NOT NULL").fetchone()[0]
    with_stalls = conn.execute("SELECT COUNT(*) FROM hawker_centres WHERE total_stalls IS NOT NULL AND total_stalls > 0").fetchone()[0]

    print(f"\n[Hawker Centres]  total: {total_hc}")
    print(f"  With lat/lng:      {with_lat}  ({pct(with_lat, total_hc)})")
    print(f"  With postal code:  {with_postal}  ({pct(with_postal, total_hc)})")
    print(f"  With type:         {with_type}  ({pct(with_type, total_hc)})")
    print(f"  With stall count:  {with_stalls}  ({pct(with_stalls, total_hc)})")

    type_rows = conn.execute(
        "SELECT type_of_centre, COUNT(*) as n FROM hawker_centres GROUP BY type_of_centre ORDER BY n DESC"
    ).fetchall()
    print("  By type:")
    for row in type_rows:
        print(f"    {row[0] or 'NULL':20s} {row[1]}")

    # ── Food Establishments ───────────────────────────────────────
    total_fe = conn.execute("SELECT COUNT(*) FROM food_establishments").fetchone()[0]
    with_name  = conn.execute("SELECT COUNT(*) FROM food_establishments WHERE name IS NOT NULL AND name != '' AND name != 'NA'").fetchone()[0]
    with_grade = conn.execute("SELECT COUNT(*) FROM food_establishments WHERE safe_grade IS NOT NULL AND safe_grade != ''").fetchone()[0]
    with_unit  = conn.execute("SELECT COUNT(*) FROM food_establishments WHERE unit_no IS NOT NULL").fetchone()[0]
    with_centre= conn.execute("SELECT COUNT(*) FROM food_establishments WHERE hawker_centre_id IS NOT NULL").fetchone()[0]
    with_lic   = conn.execute("SELECT COUNT(*) FROM food_establishments WHERE licensee_name IS NOT NULL AND licensee_name != ''").fetchone()[0]

    print(f"\n[Food Establishments]  total: {total_fe}")
    print(f"  With stall name:     {with_name}  ({pct(with_name, total_fe)})")
    print(f"  With SAFE grade:     {with_grade}  ({pct(with_grade, total_fe)})")
    print(f"  With unit no:        {with_unit}  ({pct(with_unit, total_fe)})")
    print(f"  With centre FK:      {with_centre}  ({pct(with_centre, total_fe)})")
    print(f"  With licensee name:  {with_lic}  ({pct(with_lic, total_fe)})")

    grade_rows = conn.execute(
        "SELECT safe_grade, COUNT(*) as n FROM food_establishments GROUP BY safe_grade ORDER BY n DESC"
    ).fetchall()
    print("  SAFE grade distribution:")
    for row in grade_rows:
        bar = "#" * (row[1] // 100)
        print(f"    {row[0] or 'NULL':18s} {row[1]:5d}  {pct(row[1], total_fe):6s}  {bar}")

    # ── Coverage ──────────────────────────────────────────────────
    centres_with_stalls = conn.execute(
        "SELECT COUNT(DISTINCT hawker_centre_id) FROM food_establishments WHERE hawker_centre_id IS NOT NULL"
    ).fetchone()[0]
    avg_stalls_per_centre = conn.execute(
        "SELECT AVG(cnt) FROM (SELECT COUNT(*) as cnt FROM food_establishments WHERE hawker_centre_id IS NOT NULL GROUP BY hawker_centre_id)"
    ).fetchone()[0]

    print(f"\n[Coverage]")
    print(f"  Centres with stall data: {centres_with_stalls}/{total_hc}")
    print(f"  Avg stalls per centre:   {avg_stalls_per_centre:.1f}" if avg_stalls_per_centre else "  Avg stalls per centre: N/A")

    # Top 10 centres by stall count
    top = conn.execute("""
        SELECT hc.name, COUNT(fe.id) as n
        FROM food_establishments fe
        JOIN hawker_centres hc ON fe.hawker_centre_id = hc.id
        GROUP BY hc.id ORDER BY n DESC LIMIT 10
    """).fetchall()
    print("\n  Top 10 centres by stall count:")
    for row in top:
        print(f"    {row[0][:45]:45s} {row[1]}")

    # ── Missing data ──────────────────────────────────────────────
    print(f"\n[Critical Gaps Remaining]")
    print(f"  cuisine_type:   100% missing (requires Phase 4 enrichment)")
    print(f"  opening_hours:  100% missing (requires Phase 4 enrichment)")
    print(f"  lat/lng (stall): 100% missing (centre-level only, Phase 4)")
    na_names = total_fe - with_name
    print(f"  stall name 'NA': {na_names} records ({pct(na_names, total_fe)}) — use licensee name as fallback")

    # Cache stats
    cache_files = list(Path("cache").glob("sfa_*.json"))
    print(f"\n[Cache]  {len(cache_files)} raw JSON files in /cache/")

    print("\n" + "=" * 60)
    conn.close()


if __name__ == "__main__":
    run()
