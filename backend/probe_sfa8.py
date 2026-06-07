"""
Check GetTrackRecordDetail for demerit points and suspension history.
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

        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(2)

        # Get a licence number from Adam Road
        records = await page.evaluate("""
            () => new Promise((resolve) => {
                $.get('/api/TrackRecord/GetTrackRecord', {
                    postalCode: '289876',
                    establishmentAddress: '',
                    licenceNumber: '',
                    businessName: '',
                    licenseeName: '',
                    typeOfFoodBussiness: '',
                    isShowLicenceSuspended: false,
                    grades: ''
                }, resolve).fail(() => resolve({data:[]}));
            })
        """)
        lic_nos = [r["licenceNumber"] for r in (records.get("data") or [])[:5]]
        print(f"Licence numbers: {lic_nos}")

        # Fetch detail for first 3
        for lic in lic_nos:
            detail = await page.evaluate(f"""
                () => new Promise((resolve) => {{
                    $.get('/api/TrackRecord/GetTrackRecordDetail?licRefNo={lic}', resolve)
                     .fail((e) => resolve({{error: e.status}}));
                }})
            """)
            print(f"\nDetail for {lic}:")
            print(json.dumps(detail, indent=2, ensure_ascii=False)[:800])

        await browser.close()

asyncio.run(test())
