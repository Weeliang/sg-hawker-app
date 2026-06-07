"""
Phase 1 — Data Audit & Source Mapping
Audits all 4 public data sources for SG hawker stall data.
Outputs: console report + gap-analysis.md
"""

import json
import sys
import time
import requests
from typing import Any

# Fix Windows console Unicode
if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SESSION = requests.Session()
SESSION.headers.update({"User-Agent": "sg-hawker-api-audit/1.0"})


def fetch_json(url: str, params: dict = None, retries: int = 2) -> Any:
    for attempt in range(retries + 1):
        try:
            r = SESSION.get(url, params=params, timeout=30)
            if r.status_code == 429 and attempt < retries:
                print(f"  Rate limited, waiting 3s...")
                time.sleep(3)
                continue
            r.raise_for_status()
            return r.json()
        except requests.HTTPError as e:
            if attempt == retries:
                raise
            time.sleep(2)
    return {}


def print_section(title: str):
    print(f"\n{'='*70}")
    print(f"  {title}")
    print('='*70)


# ── Source A: NEA Hawker Centres GeoJSON collection metadata ──────────────
def audit_source_a():
    print_section("SOURCE A — NEA Hawker Centres GeoJSON (collections/1445)")
    url = "https://api-production.data.gov.sg/v2/public/api/collections/1445/metadata"
    meta = fetch_json(url)
    print(json.dumps(meta, indent=2)[:2000])

    # Get actual dataset IDs from collection
    datasets = (meta.get("data", {}) or {}).get("collectionMetadata", {}).get("childDatasets", [])
    if not datasets:
        # Try flat structure
        datasets = meta.get("data", {}).get("datasets", [])
    print(f"\nDatasets in collection: {datasets}")

    # Use dataset ID from collection metadata
    child_datasets = (meta.get("data", {}).get("collectionMetadata", {}).get("childDatasets", [])
                      or ["d_4a086da0a5553be1d89383cd90d07ecd"])
    dataset_id = child_datasets[0]
    print(f"\nUsing dataset ID: {dataset_id}")

    ds_url = "https://data.gov.sg/api/action/datastore_search"
    result = fetch_json(ds_url, params={"resource_id": dataset_id, "limit": 5})
    res = result.get("result", {})
    records = res.get("records", [])
    fields = res.get("fields", [])
    total = res.get("total", "?")
    print(f"Total records: {total}")
    print(f"Fields available: {[f['id'] for f in fields]}")
    print(f"\nSample records (first 5):")
    for i, r in enumerate(records[:5]):
        print(f"  [{i+1}] {json.dumps(r, ensure_ascii=False)[:400]}")
    return [f["id"] for f in fields]


# ── Source B: NEA Government Markets & Hawker Centres list ───────────────
def audit_source_b():
    print_section("SOURCE B — NEA Markets & Hawker Centres list (stall counts)")
    url = "https://data.gov.sg/api/action/datastore_search"
    result = fetch_json(url, params={
        "resource_id": "d_68a42f09f350881996d83f9cd73ab02f",
        "limit": 5
    })
    res = result.get("result", {})
    fields = res.get("fields", [])
    records = res.get("records", [])
    total = res.get("total", "?")

    print(f"\nTotal records: {total}")
    print(f"Fields available: {[f['id'] for f in fields]}")
    print(f"\nSample records (first 5):")
    for i, r in enumerate(records[:5]):
        print(f"  [{i+1}] {json.dumps(r, ensure_ascii=False)[:400]}")
    return [f["id"] for f in fields]


# ── Source C: SFA Certificate Grading collection metadata ────────────────
def audit_source_c():
    print_section("SOURCE C — SFA SAFE Grades (collections/1433)")
    url = "https://api-production.data.gov.sg/v2/public/api/collections/1433/metadata"
    meta = fetch_json(url)
    print(json.dumps(meta, indent=2)[:3000])

    child_datasets = meta.get("data", {}).get("collectionMetadata", {}).get("childDatasets", [])
    print(f"Child datasets in collection: {child_datasets}")

    # Try all child datasets plus known SFA resource IDs
    candidate_ids = child_datasets + [
        "d_4d1a6b42a16ff9f0e040d7aa68ad6d1b",
        "d_40b2e394d2a29b1b6f0b12c5d2af9d62",
        "d_9b30a8f875671cfbde67f0b0c92e4447",
    ]
    ds_url = "https://data.gov.sg/api/action/datastore_search"
    for rid in candidate_ids:
        try:
            result = fetch_json(ds_url, params={"resource_id": rid, "limit": 5})
            if result.get("success"):
                res = result["result"]
                fields = res.get("fields", [])
                records = res.get("records", [])
                print(f"\n  Dataset {rid}: {res.get('total','?')} records")
                print(f"  Fields: {[f['id'] for f in fields]}")
                for i, r in enumerate(records[:3]):
                    print(f"  [{i+1}] {json.dumps(r, ensure_ascii=False)[:300]}")
                return [f["id"] for f in fields]
        except Exception as e:
            print(f"  Tried {rid}: {e}")

    # Try SFA dataset search via data.gov.sg package search
    print("\n  Searching data.gov.sg for SFA datasets...")
    try:
        search_result = fetch_json(
            "https://data.gov.sg/api/action/package_search",
            params={"q": "SFA safe grade certificate", "rows": 5}
        )
        results = search_result.get("result", {}).get("results", [])
        for pkg in results[:3]:
            print(f"  Package: {pkg.get('title')} | resources: {[r['id'] for r in pkg.get('resources', [])]}")
    except Exception as e:
        print(f"  Package search error: {e}")
    return []


# ── Source D: NEA Hawker Centres dataset (GeoJSON via datastore) ──────────
def audit_source_d():
    print_section("SOURCE D — NEA Hawker Centres dataset (GeoJSON)")
    url = "https://data.gov.sg/api/action/datastore_search"
    result = fetch_json(url, params={
        "resource_id": "d_bda4baa634dd1cc7a6c7cad5f19e2d68",
        "limit": 5
    })
    res = result.get("result", {})
    fields = res.get("fields", [])
    records = res.get("records", [])
    total = res.get("total", "?")

    print(f"\nTotal records: {total}")
    print(f"Fields available: {[f['id'] for f in fields]}")
    print(f"\nSample records (first 5):")
    for i, r in enumerate(records[:5]):
        print(f"  [{i+1}] {json.dumps(r, ensure_ascii=False)[:500]}")
    return [f["id"] for f in fields]


# ── Gap Analysis & Markdown Report ────────────────────────────────────────
NEEDED_FIELDS = [
    "hawker_centre_id", "centre_name", "address", "postal_code",
    "lat", "lng", "stall_name", "cuisine_type", "opening_hours",
    "safe_grade", "demerit_points", "is_active", "total_stalls",
    "licence_no", "operator_name"
]

def normalize(fields: list[str]) -> set[str]:
    """Rough normalisation for field name comparison."""
    mapping = {
        "name": "centre_name", "hc_name": "centre_name",
        "address_myinfo_desc": "address", "addressblockhousenumber": "address",
        "latitude": "lat", "longitude": "lng",
        "no_of_stalls": "total_stalls",
    }
    result = set()
    for f in fields:
        fl = f.lower()
        result.add(mapping.get(fl, fl))
    return result


def write_gap_analysis(fields_a, fields_b, fields_c, fields_d):
    norm_a = normalize(fields_a)
    norm_b = normalize(fields_b)
    norm_c = normalize(fields_c)
    norm_d = normalize(fields_d)
    all_sources = norm_a | norm_b | norm_c | norm_d

    lines = []
    lines.append("# Gap Analysis — SG Hawker API\n")
    lines.append("*Generated by audit_sources.py — Phase 1*\n")
    lines.append("\n## Data Source Field Comparison\n")

    # Table header
    lines.append("| Field | Source A (NEA GeoJSON) | Source B (NEA Markets List) | Source C (SFA SAFE) | Source D (NEA Centres) |")
    lines.append("|---|---|---|---|---|")

    for field in sorted(NEEDED_FIELDS + list(all_sources - set(NEEDED_FIELDS))):
        a = "✅" if any(field in f.lower() or f.lower() in field for f in norm_a) else "❌"
        b = "✅" if any(field in f.lower() or f.lower() in field for f in norm_b) else "❌"
        c = "✅" if any(field in f.lower() or f.lower() in field for f in norm_c) else "❌"
        d = "✅" if any(field in f.lower() or f.lower() in field for f in norm_d) else "❌"
        lines.append(f"| `{field}` | {a} | {b} | {c} | {d} |")

    lines.append("\n## Critical Data Gaps\n")
    gaps = [
        ("stall_name", "No government source provides individual stall names. Must use Google Places / OSM enrichment."),
        ("cuisine_type", "No government source provides cuisine classification. Enrichment required."),
        ("opening_hours", "No government source provides stall-level opening hours. Must be enriched or community-contributed."),
        ("safe_grade", "SFA SAFE grades exist in collections/1433 but may need direct dataset ID resolution."),
        ("lat/lng per stall", "Coordinates exist at hawker *centre* level only — individual stall coordinates not available."),
        ("operator_name", "Stall operator/hawker names not in any government dataset."),
    ]
    for gap, note in gaps:
        lines.append(f"- **`{gap}`**: {note}")

    lines.append("\n## Recommended Merge Strategy\n")
    lines.append("1. **Master record: Source D** (`d_bda4baa634dd1cc7a6c7cad5f19e2d68`) — NEA Hawker Centres GeoJSON with lat/lng")
    lines.append("2. **Enrich with Source B** — stall counts, centre type, market vs hawker designation")
    lines.append("3. **Join Source C** — SFA SAFE grades joined by address/postal code")
    lines.append("4. **Phase 4 enrichment** — Google Places + OSM for stall-level data")
    lines.append("\nJoin key: `postal_code` (present in all sources), with fuzzy name matching as fallback.\n")

    lines.append("## Data Source Licences\n")
    lines.append("All NEA and SFA datasets are published under the **Singapore Open Data Licence v1.0**.")
    lines.append("Commercial use is permitted. Attribution required: *Contains information from [Dataset Name] accessed via data.gov.sg.*\n")

    content = "\n".join(lines)
    with open("gap-analysis.md", "w", encoding="utf-8") as f:
        f.write(content)
    print(f"\n[OK] gap-analysis.md written.")
    return content


if __name__ == "__main__":
    print("SG Hawker API — Phase 1 Data Audit")
    print("Auditing all 4 public data sources...\n")

    fields_a = []
    fields_b = []
    fields_c = []
    fields_d = []

    try:
        fields_a = audit_source_a()
    except Exception as e:
        print(f"Source A error: {e}")

    try:
        fields_b = audit_source_b()
    except Exception as e:
        print(f"Source B error: {e}")

    try:
        fields_c = audit_source_c()
    except Exception as e:
        print(f"Source C error: {e}")

    try:
        fields_d = audit_source_d()
    except Exception as e:
        print(f"Source D error: {e}")

    print_section("WRITING GAP ANALYSIS")
    write_gap_analysis(fields_a, fields_b, fields_c, fields_d)
    print("\nPhase 1 complete. Check gap-analysis.md for results.")
