"""
Call SFA API using jQuery $.get directly on page (all required params).
Also check if there's a required search button JS function call.
"""

import sys
import asyncio
import json
from playwright.async_api import async_playwright

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SFA_URL = "https://www.sfa.gov.sg/tools-and-resources/track-records"

async def test():
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page(user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")

        print("Loading page...")
        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(2)

        # Check if jQuery is loaded
        jq = await page.evaluate("typeof jQuery !== 'undefined'")
        print(f"jQuery available: {jq}")

        # Try calling via jQuery $.get which mirrors exactly how the page does it
        for postal in ["289876", "069111", "380117"]:
            result = await page.evaluate(f"""
                () => new Promise((resolve, reject) => {{
                    $.get('/api/TrackRecord/GetTrackRecord', {{
                        postalCode: '{postal}',
                        establishmentAddress: '',
                        licenceNumber: '',
                        businessName: '',
                        licenseeName: '',
                        typeOfFoodBussiness: '',
                        isShowLicenceSuspended: false,
                        grades: ''
                    }}, function(result) {{
                        resolve(result);
                    }}).fail(function(err) {{
                        resolve({{error: err.status, responseText: err.responseText}});
                    }});
                }})
            """)
            if "error" in result:
                print(f"\nPostal {postal} -> Error {result['error']}: {result.get('responseText','')[:200]}")
            else:
                records = result.get("data", [])
                print(f"\nPostal {postal} -> {len(records)} records")
                if records:
                    print(f"  Fields: {list(records[0].keys())}")
                    for rec in records[:3]:
                        print(f"  {json.dumps(rec, ensure_ascii=False)[:400]}")

        await browser.close()

asyncio.run(test())
