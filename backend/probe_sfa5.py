"""
Test SFA GetTrackRecord API directly with postal codes from hawker.db.
"""

import sys
import json
import requests

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SESSION = requests.Session()
SESSION.headers.update({
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
    "Referer": "https://www.sfa.gov.sg/tools-and-resources/track-records",
    "X-Requested-With": "XMLHttpRequest",
    "Accept": "application/json, text/javascript, */*; q=0.01",
})

for postal in ["289876", "069111", "380117", "560628"]:
    r = SESSION.get(
        "https://www.sfa.gov.sg/api/TrackRecord/GetTrackRecord",
        params={
            "postalCode": postal,
            "isShowLicenceSuspended": "false",
            "grades": "",
        },
        timeout=20,
    )
    print(f"\nPostal {postal} -> HTTP {r.status_code}")
    if r.ok:
        data = r.json()
        records = data.get("data", [])
        print(f"  Records: {len(records)}")
        if records:
            # Show all fields from first record
            print(f"  Fields: {list(records[0].keys())}")
            for rec in records[:3]:
                print(f"  {json.dumps(rec, ensure_ascii=False)[:300]}")
    else:
        print(f"  Error: {r.text[:200]}")
