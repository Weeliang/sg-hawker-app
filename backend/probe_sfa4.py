"""
Read the SFA track-record.js to find GetTrackRecord parameters,
then call the API directly with a test postal code.
"""

import sys
import json
import re
import requests

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SESSION = requests.Session()
SESSION.headers.update({
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
    "Referer": "https://www.sfa.gov.sg/tools-and-resources/track-records",
    "Origin": "https://www.sfa.gov.sg",
    "X-Requested-With": "XMLHttpRequest",
})

# 1. Read the JS file to find GetTrackRecord call signature
print("=== Reading track-record.js ===")
js_url = "https://www.sfa.gov.sg/Mvc/Scripts/TrackRecord/track-record.js?v=0606202616&package=ResourceSFA"
r = SESSION.get(js_url, timeout=15)
js = r.text

# Find the GetTrackRecord call context
idx = js.find("GetTrackRecord")
if idx >= 0:
    snippet = js[max(0, idx-500):idx+1000]
    print(snippet)
else:
    print("GetTrackRecord not found in JS")
    # Print relevant sections
    for kw in ["ajax", "fetch", "post", "data:", "url:"]:
        for m in re.finditer(rf"{kw}[^;{{}}]{{0,200}}", js, re.IGNORECASE):
            print(f"  {m.group()[:150]}")

print("\n=== All JS function names ===")
fns = re.findall(r"function\s+(\w+)\s*\(", js)
for fn in sorted(set(fns)):
    print(f"  {fn}")
