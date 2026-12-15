"""Watches part of a web page (a price, a status, a heading) and alerts when it changes.

For each page in config.json -> "watch_page" -> "pages":
  - reads the text of the first element matching "selector" (a CSS selector)
  - alerts when the text is different from the last run
  - optional "alert_below": also alerts when the number in the text drops below this value
    (useful for prices)
"""

import re
import sys

from playwright.sync_api import sync_playwright

from common import load_config, load_state, now_text, save_state, screenshot_path, send_alert

JOB = "watch_page"


def to_number(text):
    """Finds the first number in text like '¥12,800' or '$1,299.99'. Returns None if there isn't one."""
    match = re.search(r"\d[\d,]*(?:\.\d+)?", text)
    if not match:
        return None
    return float(match.group(0).replace(",", ""))


def read_text(browser, item):
    timeout_ms = int(item.get("timeout_seconds", 30)) * 1000
    context = browser.new_context()
    page = context.new_page()
    try:
        page.goto(item["url"], wait_until="load", timeout=timeout_ms)
        element = page.locator(item["selector"]).first
        return element.inner_text(timeout=timeout_ms).strip()
    except Exception:
        try:
            page.screenshot(path=str(screenshot_path(item["name"])), full_page=True)
        except Exception:
            pass
        raise
    finally:
        context.close()


def main():
    config = load_config()
    pages = config.get(JOB, {}).get("pages", [])
    if not pages:
        print("No pages in config.json -> watch_page -> pages.")
        return 0

    state = load_state(JOB)
    errors = 0

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=True)
        for item in pages:
            name = item["name"]
            try:
                text = read_text(browser, item)
            except Exception as error:
                errors += 1
                print(f"{now_text()}  ERROR  {name}  ({str(error).splitlines()[0]})")
                continue

            print(f"{now_text()}  {name}: {text}")
            previous = state.get(name)

            if previous is not None and text != previous:
                send_alert(config, f"CHANGED: {name}\nBefore: {previous}\nNow: {text}\n{item['url']}")

            limit = item.get("alert_below")
            value = to_number(text)
            if limit is not None and value is not None and value < float(limit):
                previous_value = to_number(previous) if previous else None
                if previous_value is None or previous_value >= float(limit):
                    send_alert(config, f"BELOW {limit}: {name} is now {text}\n{item['url']}")

            state[name] = text
        browser.close()

    save_state(JOB, state)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
