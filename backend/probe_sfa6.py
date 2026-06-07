"""
Call SFA GetTrackRecord API from within Playwright page context (uses session cookies).
"""

import sys
import asyncio
import json
from playwright.async_api import async_playwright

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

SFA_URL = "https://www.sfa.gov.sg/tools-and-resources/track-records"

async def test_api():
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page(user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")

        print("Loading page to establish session...")
        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(2)

        # Get cookies from page
        cookies = await page.context.cookies()
        print(f"Cookies set: {[c['name'] for c in cookies]}")

        # Call the API from within the page (jQuery $.get is available)
        for postal in ["289876", "069111", "380117"]:
            result = await page.evaluate(f"""
                async () => {{
                    const resp = await fetch('/api/TrackRecord/GetTrackRecord?postalCode={postal}&isShowLicenceSuspended=false&grades=', {{
                        method: 'GET',
                        headers: {{
                            'X-Requested-With': 'XMLHttpRequest',
                            'Accept': 'application/json, text/javascript, */*; q=0.01',
                        }},
                        credentials: 'same-origin',
                    }});
                    const data = await resp.json();
                    return {{ status: resp.status, data: data }};
                }}
            """)
            status = result.get("status")
            data = result.get("data", {})
            records = data.get("data", []) if isinstance(data, dict) else []
            print(f"\nPostal {postal} -> HTTP {status}, records: {len(records)}")
            if records:
                print(f"  Fields: {list(records[0].keys())}")
                for rec in records[:2]:
                    print(f"  {json.dumps(rec, ensure_ascii=False)[:400]}")

        await browser.close()

asyncio.run(test_api())
