"""Shared helpers for the example jobs: settings, alerts, saved state and file names."""

import json
import re
import urllib.request
from datetime import datetime
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent      # e.g. C:\playwright-jobs
CONFIG_FILE = BASE_DIR / "config.json"
OUTPUT_DIR = BASE_DIR / "output"
STATE_DIR = BASE_DIR / "state"


def load_config():
    with open(CONFIG_FILE, encoding="utf-8") as f:
        return json.load(f)


def now_text():
    return datetime.now().strftime("%Y-%m-%d %H:%M:%S")


def safe_name(text):
    """Turn any text into a safe file name."""
    return re.sub(r"[^A-Za-z0-9_-]+", "-", text).strip("-")[:60] or "item"


def screenshot_path(name):
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    return OUTPUT_DIR / f"{safe_name(name)}-{stamp}.png"


def load_state(job):
    path = STATE_DIR / f"{job}.json"
    if path.exists():
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except ValueError:
            return {}
    return {}


def save_state(job, state):
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    (STATE_DIR / f"{job}.json").write_text(json.dumps(state, indent=2, ensure_ascii=False), encoding="utf-8")


def send_alert(config, message):
    """Send a message to Discord, Slack or Microsoft Teams. Does nothing if no webhook is set."""
    alerts = config.get("alerts", {})
    kind = (alerts.get("type") or "none").lower()
    url = alerts.get("webhook_url") or ""
    print(f"ALERT: {message}")
    if kind == "none" or not url:
        return

    if kind == "discord":
        payload = {"content": message[:1900]}
    elif kind == "slack":
        payload = {"text": message}
    elif kind == "teams":
        # Teams "Workflows" webhook format (Adaptive Card)
        payload = {
            "type": "message",
            "attachments": [{
                "contentType": "application/vnd.microsoft.card.adaptive",
                "content": {
                    "$schema": "http://adaptivecards.io/schemas/adaptive-card.json",
                    "type": "AdaptiveCard",
                    "version": "1.4",
                    "body": [{"type": "TextBlock", "text": message, "wrap": True}],
                },
            }],
        }
    else:
        print(f"Unknown alert type '{kind}'. Use discord, slack, teams or none.")
        return

    request = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "User-Agent": "playwright-windows-vps"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            response.read()
    except Exception as error:  # an alert failure must not stop the job
        print(f"Could not send alert: {error}")
