"""Checks that websites load correctly in a real browser.

For each site in config.json -> "check_site" -> "sites":
  - opens the page in headless Chromium
  - fails if the page doesn't load, returns an HTTP error, or the expected text is missing
  - saves a screenshot when a check fails
  - sends an alert only when a site goes down or comes back up (not every run)
"""

import sys
import time

from playwright.sync_api import sync_playwright

from common import load_config, load_state, now_text, save_state, screenshot_path, send_alert

JOB = "check_site"


def check(browser, site):
    """Returns (ok, detail)."""
    timeout_ms = int(site.get("timeout_seconds", 30)) * 1000
    context = browser.new_context()
    page = context.new_page()
    try:
        started = time.monotonic()
        response = page.goto(site["url"], wait_until="load", timeout=timeout_ms)
        seconds = time.monotonic() - started

        if response is None:
            return False, "no response"
        if response.status >= 400:
            page.screenshot(path=str(screenshot_path(site["name"])), full_page=True)
            return False, f"HTTP {response.status}"

        expected = site.get("expect_text")
        if expected and expected not in page.inner_text("body"):
            page.screenshot(path=str(screenshot_path(site["name"])), full_page=True)
            return False, f"expected text not found: '{expected}'"

        return True, f"HTTP {response.status}, loaded in {seconds:.1f} s"
    except Exception as error:
        try:
            page.screenshot(path=str(screenshot_path(site["name"])), full_page=True)
        except Exception:
            pass
        return False, str(error).splitlines()[0]
    finally:
        context.close()


def main():
    config = load_config()
    sites = config.get(JOB, {}).get("sites", [])
    if not sites:
        print("No sites in config.json -> check_site -> sites.")
        return 0

    state = load_state(JOB)
    failures = 0

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        for site in sites:
            name = site["name"]
            ok, detail = check(browser, site)
            print(f"{now_text()}  {'OK  ' if ok else 'FAIL'}  {name}  ({detail})")

            previous = state.get(name, "up")
            if not ok:
                failures += 1
                if previous != "down":
                    send_alert(config, f"DOWN: {name} ({site['url']}) - {detail}")
                state[name] = "down"
            else:
                if previous == "down":
                    send_alert(config, f"RECOVERED: {name} ({site['url']}) - {detail}")
                state[name] = "up"
        browser.close()

    save_state(JOB, state)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
