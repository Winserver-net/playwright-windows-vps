# Updates Playwright and its Chromium build to the latest version.
# Playwright and its browser must always match, so both are updated together.
# Run in Windows PowerShell as Administrator. Do this about once a month.

param([string]$InstallDir = "C:\playwright-jobs")

$ErrorActionPreference = "Stop"
$venvPy = Join-Path $InstallDir ".venv\Scripts\python.exe"
if (-not (Test-Path $venvPy)) { throw "Playwright not installed. Run 1-install.ps1 first." }

$env:PLAYWRIGHT_BROWSERS_PATH = Join-Path $InstallDir "browsers"

"Before: $(& $venvPy -m playwright --version)"
& $venvPy -m pip install --upgrade playwright --quiet
if ($LASTEXITCODE -ne 0) { throw "pip upgrade failed." }
& $venvPy -m playwright install chromium
if ($LASTEXITCODE -ne 0) { throw "Chromium download failed." }
"After:  $(& $venvPy -m playwright --version)"

# Refresh the example jobs and runner from this repository (your config.json is kept)
$repoJobs = Join-Path (Split-Path $PSScriptRoot -Parent) "jobs"
if (Test-Path $repoJobs) {
    Copy-Item (Join-Path $repoJobs "common.py") (Join-Path $InstallDir "jobs") -Force
}
Copy-Item (Join-Path $PSScriptRoot "2-run-job.ps1") (Join-Path $InstallDir "run-job.ps1") -Force

""
"Done. Playwright removes browser versions that are no longer used automatically."
"Run a job by hand to check everything still works:  & '$InstallDir\run-job.ps1' -Job check_site"
