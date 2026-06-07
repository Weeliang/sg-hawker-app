"""
Find SFA search API endpoint by intercepting XHR after form submission via postal code.
"""

import sys
import asyncio
import json
import re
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
        ctx = await browser.new_context(user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120")
        page = await ctx.new_page()

        api_calls = []

        async def on_request(request):
            if "sfa.gov.sg/api" in request.url:
                body = None
                try:
                    body = request.post_data
                except Exception:
                    pass
                api_calls.append({
                    "method": request.method,
                    "url": request.url,
                    "body": body,
                    "headers": dict(request.headers),
                })
                print(f"\n[REQ] {request.method} {request.url}")
                if body:
                    print(f"  body: {body[:500]}")

        async def on_response(response):
            if "sfa.gov.sg/api" in response.url:
                try:
                    body = await response.text()
                    print(f"\n[RESP {response.status}] {response.url}")
                    print(body[:1000])
                except Exception:
                    pass

        page.on("request", on_request)
        page.on("response", on_response)

        print("Loading SFA track records page...")
        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(2)

        # Also check the JS bundle for API calls
        print("\n=== Scanning JS files for API endpoints ===")
        js_files = await page.evaluate("""
            () => Array.from(document.querySelectorAll('script[src]')).map(s => s.src)
        """)
        import requests as req_lib
        for js_url in js_files:
            if "sfa.gov.sg" in js_url:
                try:
                    r = req_lib.get(js_url, timeout=10)
                    content = r.text
                    apis = re.findall(r"['\"]\/api\/TrackRecord\/\w+[^'\"]*['\"]", content)
                    fetch_calls = re.findall(r"fetch\s*\(['\"]([^'\"]+)['\"]", content)
                    ajax_calls = re.findall(r"url\s*:\s*['\"]([^'\"]*api[^'\"]*)['\"]", content)
                    if apis or fetch_calls or ajax_calls:
                        print(f"\n  JS: {js_url}")
                        for a in set(apis + fetch_calls + ajax_calls):
                            print(f"    {a}")
                except Exception as e:
                    print(f"  Could not fetch {js_url}: {e}")

        # Type postal code 289876 (Adam Road Food Centre) and search
        postal_input = await page.query_selector("#postCode")
        if postal_input:
            print("\n=== Searching by postal code 289876 ===")
            await postal_input.fill("289876")
            await asyncio.sleep(1)
            # Look for search button near the form
            search_btn = await page.query_selector("button.btn-danger, button[onclick*='search'], button[onclick*='Search'], .search-btn")
            if not search_btn:
                # Try finding button by text
                btns = await page.query_selector_all("button")
                for btn in btns:
                    text = await btn.inner_text()
                    if "search" in text.lower():
                        search_btn = btn
                        break
            if search_btn:
                btn_text = await search_btn.inner_text()
                print(f"  Clicking search button: '{btn_text}'")
                await search_btn.click()
            else:
                await postal_input.press("Enter")
            await page.wait_for_load_state("networkidle", timeout=15000)
            await asyncio.sleep(3)

            results_html = await page.content()
            (CACHE / "sfa_postal_search.html").write_text(results_html, encoding="utf-8")

            # Extract table rows from results
            rows = await page.query_selector_all("table tbody tr")
            print(f"\n  Table rows found: {len(rows)}")
            for row in rows[:5]:
                cells = await row.query_selector_all("td")
                cell_texts = [await c.inner_text() for c in cells]
                print(f"  {cell_texts}")
        else:
            print("\nCould not find postal code input")

        print(f"\n=== Total SFA API calls captured: {len(api_calls)} ===")
        for c in api_calls:
            print(f"  {c['method']} {c['url']}")
            if c.get('body'):
                print(f"    {c['body'][:200]}")

        await browser.close()

asyncio.run(probe())
