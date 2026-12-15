# Playwright on a Windows VPS: Scheduled Browser Automation

PowerShell scripts to **run Playwright browser automation on a schedule on a Windows VPS or Windows Server**: install Python, Playwright and Chromium, run jobs every few minutes or once a day with Task Scheduler (even when nobody is signed in), keep logs and screenshots, and send alerts to Discord, Slack or Microsoft Teams.

Includes two ready-to-use jobs: a **website check** (does the page load and show the right text?) and a **page watcher** (alert when a price, status or heading changes).

Full step-by-step guide: **[How to Run Playwright on a Schedule on a Windows VPS](ARTICLE-URL)**

## What's in this repository

| File | What it does | Changes your server? |
|---|---|---|
| `scripts/1-install.ps1` | Installs Python (from python.org, signature checked), Playwright and Chromium into `C:\playwright-jobs`, then runs a test | Yes |
| `scripts/2-run-job.ps1` | Runs one job and writes a daily log. Copied to `C:\playwright-jobs\run-job.ps1` | Logs only |
| `scripts/3-schedule-job.ps1` | Runs a job every N minutes or daily, as a limited Windows user (`-Remove` to stop) | Yes |
| `scripts/4-check.ps1` | Shows your scheduled jobs, last results, log lines and screenshots | No |
| `scripts/5-update.ps1` | Updates Playwright and Chromium together | Yes |
| `jobs/check_site.py` | Checks websites load and contain the expected text. Alerts when a site goes down or recovers | – |
| `jobs/watch_page.py` | Watches part of a page (CSS selector). Alerts when it changes or a number drops below a limit | – |
| `jobs/config.json` | Your sites, pages and alert settings | – |

## Requirements

- Windows Server 2019, 2022 or 2025 (Playwright's minimum for Windows Server is 2019)
- **Windows PowerShell as Administrator**
- About 1 GB of free disk space for Python, Playwright and Chromium
- 2 GB of memory is enough for a few jobs; use 4 GB or more for many jobs or heavy pages

## Quick start

Click **Code → Download ZIP** and extract it. Open **PowerShell as Administrator** in the `scripts` folder:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

# 1. Install Python, Playwright and Chromium (5-10 minutes)
.\1-install.ps1

# 2. Edit your sites and alerts
notepad C:\playwright-jobs\config.json

# 3. Run a job by hand to test it
& C:\playwright-jobs\run-job.ps1 -Job check_site

# 4. Schedule it
.\3-schedule-job.ps1 -Job check_site -EveryMinutes 15
.\3-schedule-job.ps1 -Job watch_page -DailyAt 09:00

# 5. Check the results any time
.\4-check.ps1
```

## config.json

```json
{
  "alerts": { "type": "discord", "webhook_url": "https://discord.com/api/webhooks/..." },
  "check_site": {
    "sites": [
      { "name": "My shop", "url": "https://example.com", "expect_text": "Add to cart", "timeout_seconds": 30 }
    ]
  },
  "watch_page": {
    "pages": [
      { "name": "Product price", "url": "https://example.com/product", "selector": ".price", "alert_below": 10000 }
    ]
  }
}
```

- **alerts.type**: `discord`, `slack`, `teams` (Teams **Workflows** webhook) or `none`
- **expect_text**: text that must appear on the page. Leave it out to only check that the page loads
- **selector**: a CSS selector. In Chrome or Edge, right-click the element → **Inspect** → right-click the highlighted code → **Copy → Copy selector**
- **alert_below**: optional. Alerts when the first number in the text drops below this value (e.g. a price)

## Add your own job

Put a new `.py` file in `C:\playwright-jobs\jobs` (for example `daily_report.py`), then:

```powershell
& C:\playwright-jobs\run-job.ps1 -Job daily_report
.\3-schedule-job.ps1 -Job daily_report -DailyAt 07:30
```

Use `common.py` for alerts, screenshots and saving state between runs. Generate a starting script by recording your clicks:

```powershell
$env:PLAYWRIGHT_BROWSERS_PATH = "C:\playwright-jobs\browsers"
C:\playwright-jobs\.venv\Scripts\python.exe -m playwright codegen https://example.com
```

## How it runs

- Everything lives in `C:\playwright-jobs`: `.venv` (Python + Playwright), `browsers` (Chromium), `jobs`, `logs`, `output` (screenshots), `state`
- Scheduled jobs run as **pwrunner**, a limited local user created by `3-schedule-job.ps1` with a random password. It can only write logs, screenshots and state. Use `-AsSystem` to run as SYSTEM instead (simpler, but a browser then runs with full control of the server)
- Only Administrators can change scripts in `C:\playwright-jobs`. `config.json` is readable only by Administrators, SYSTEM and pwrunner
- Logs and screenshots older than 14 days are deleted automatically

## Troubleshooting

| Problem | Fix |
|---|---|
| "Running scripts is disabled on this system" | Run `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force` in the same window |
| `Executable doesn't exist at ...ms-playwright...` | The browser path wasn't found. Run jobs through `run-job.ps1` (it sets `PLAYWRIGHT_BROWSERS_PATH`), or run `1-install.ps1` again |
| Task result `0x80070569` / logon failure | The pwrunner account lacks "Log on as a batch job". Run `3-schedule-job.ps1` again, or grant the right in **Local Security Policy → User Rights Assignment** |
| Job works by hand but not on schedule | Check the log in `C:\playwright-jobs\logs`. Usually the job writes outside `logs`, `output` or `state`, which pwrunner can't do |
| `Timeout 30000ms exceeded` | The page is slow or blocked the request. Increase `timeout_seconds`, or check the site in a normal browser |
| A site blocks or shows a CAPTCHA | Check less often, and check the site's terms. Don't try to get around blocks |

## Use responsibly

Only automate sites you own or are allowed to access. Respect each site's terms of use and `robots.txt`, keep intervals reasonable (15 minutes or more for most checks), and never store passwords in job files. Use environment variables or Windows Credential Manager instead.

## License

[MIT](LICENSE). Provided as-is, without warranty. Test on a non-production server first.

---

Maintained by [Winserver](https://www.winserver.net/), Windows VPS hosting in Osaka, Japan. More scripts: [github.com/Winserver-net](https://github.com/Winserver-net)
