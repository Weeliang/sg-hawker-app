"""
Probe SFA search API by submitting a search and capturing XHR calls.
Also reads the HTML to find form inputs and API patterns.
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
        page = await browser.new_page(user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")

        api_calls = []

        async def on_response(response):
            url = response.url
            ct = response.headers.get("content-type", "")
            if "sfa.gov.sg/api" in url:
                try:
                    body = await response.text()
                    api_calls.append({"url": url, "status": response.status, "body": body[:2000]})
                    print(f"\n[API] {url}")
                    print(body[:800])
                except Exception as e:
                    api_calls.append({"url": url, "error": str(e)})

        page.on("response", on_response)

        await page.goto(SFA_URL, wait_until="networkidle", timeout=30000)
        await asyncio.sleep(2)

        # Inspect all form inputs
        inputs = await page.query_selector_all("input, select")
        print("\n=== FORM INPUTS ===")
        for el in inputs:
            tag = await el.evaluate("el => el.tagName")
            name = await el.get_attribute("name") or ""
            id_ = await el.get_attribute("id") or ""
            placeholder = await el.get_attribute("placeholder") or ""
            cls = await el.get_attribute("class") or ""
            if name or id_ or placeholder:
                print(f"  <{tag}> name={name!r} id={id_!r} placeholder={placeholder!r} class={cls[:40]!r}")

        # Check HTML for API URL patterns
        html = await page.content()
        api_patterns = re.findall(r"(/api/TrackRecord/\w+[^\"']*)", html)
        api_patterns += re.findall(r"(https://[^\"']*sfa[^\"']*api[^\"']*)", html)
        print("\n=== API PATTERNS IN HTML ===")
        for pat in sorted(set(api_patterns)):
            print(f"  {pat}")

        # Look for JS with search function
        scripts = re.findall(r"(TrackRecord\.\w+|searchTrack|getEstablishment|SearchRecord)[^;]{0,200}", html)
        print("\n=== JS SEARCH PATTERNS ===")
        for s in scripts[:10]:
            print(f"  {s[:120]}")

        # Try to type in the name search field and submit
        name_input = await page.query_selector("input[name*='name'], input[id*='name'], input[placeholder*='name'], input[placeholder*='Name']")
        if not name_input:
            # Try by index — first visible text input
            all_inputs = await page.query_selector_all("input[type=text]")
            if len(all_inputs) > 1:
                name_input = all_inputs[1]  # skip global search

        if name_input:
            await name_input.fill("Adam Road")
            await asyncio.sleep(1)
            # Press Enter or find submit button
            submit = await page.query_selector("button[type=submit], input[type=submit], .btn-search, button.search")
            if submit:
                await submit.click()
            else:
                await name_input.press("Enter")
            await asyncio.sleep(3)
            print("\n=== AFTER SEARCH SUBMISSION ===")
            # Save results HTML
            results_html = await page.content()
            (CACHE / "sfa_search_results.html").write_text(results_html, encoding="utf-8")
            print(f"Saved results HTML to cache/sfa_search_results.html")
        else:
            print("\nCould not find name input field")

        # Print all API calls captured during search
        print(f"\n=== ALL SFA API CALLS ({len(api_calls)}) ===")
        for call in api_calls:
            print(f"  {call['url']}")

        await browser.close()

asyncio.run(probe())
