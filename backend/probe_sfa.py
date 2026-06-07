"""
Probe the SFA track records page to understand its structure before building
the full scraper. Saves page HTML and checks for API calls/XHR in network log.
"""

import sys
import asyncio
import json
from pathlib import Path
from playwright.async_api import async_playwright

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

CACHE = Path("cache")
CACHE.mkdir(exist_ok=True)

SFA_URL = "https://www.sfa.gov.sg/tools-and-resources/track-records"

async def probe():
    async with async_playwright() as p:
        browser = await p.chromium.launch(headless=True)
        page = await browser.new_page()

        network_calls = []

        async def on_response(response):
            url = response.url
            if any(k in url for k in ["api", "json", "search", "query", "establishment", "grade"]):
                network_calls.append({
                    "url": url,
                    "status": response.status,
                    "content_type": response.headers.get("content-type", ""),
                })
                if "json" in response.headers.get("content-type", ""):
                    try:
                        body = await response.json()
                        print(f"\n[XHR JSON] {url}")
                        print(json.dumps(body, indent=2)[:1000])
                    except Exception:
                        pass

        page.on("response", on_response)

        print(f"Navigating to {SFA_URL} ...")
        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(3)

        # Save full HTML
        html = await page.content()
        (CACHE / "sfa_track_records.html").write_text(html, encoding="utf-8")
        print(f"Saved HTML ({len(html)} chars) to cache/sfa_track_records.html")

        # Print all XHR calls captured
        print(f"\nNetwork calls captured: {len(network_calls)}")
        for nc in network_calls[:20]:
            print(f"  {nc['status']} | {nc['url'][:120]}")

        # Check page title and key elements
        title = await page.title()
        print(f"\nPage title: {title}")

        # Look for search input, form, table
        for selector in [
            "input[type=text]", "input[type=search]", "select",
            "table", ".search", "form", "[class*='search']",
            "[placeholder*='postal']", "[placeholder*='name']",
        ]:
            els = await page.query_selector_all(selector)
            if els:
                print(f"  Found {len(els)} x '{selector}'")
                for el in els[:3]:
                    tag = await el.get_attribute("class") or await el.get_attribute("placeholder") or ""
                    print(f"    -> {tag[:80]}")

        await browser.close()

asyncio.run(probe())
