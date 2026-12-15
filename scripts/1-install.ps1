# Installs Python, Playwright and Chromium for scheduled browser automation.
# Everything goes into one folder (C:\playwright-jobs by default):
#   .venv\     Python virtual environment with Playwright
#   browsers\  Chromium (shared, so scheduled tasks can find it)
#   jobs\      your automation scripts + the examples
#   logs\  output\  state\
# Run in Windows PowerShell as Administrator, from the "scripts" folder.
#
#   .\1-install.ps1
#   .\1-install.ps1 -PythonSeries 3.14 -InstallDir D:\playwright-jobs

param(
    [string]$PythonSeries = "3.13",
    [string]$InstallDir   = "C:\playwright-jobs"
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { throw "Please run this in PowerShell as Administrator." }

# --- 1. Python (all users, from python.org) -----------------------------------
$pyFolder = Join-Path $env:ProgramFiles ("Python" + ($PythonSeries -replace '\.', ''))
$pyExe = Join-Path $pyFolder "python.exe"

if (Test-Path $pyExe) {
    "Python found: $(& $pyExe --version)"
} else {
    "Finding the latest Python $PythonSeries release..."
    $index = Invoke-WebRequest "https://www.python.org/ftp/python/" -UseBasicParsing
    $pattern = 'href="' + [regex]::Escape($PythonSeries) + '\.(\d+)/"'
    $patches = [regex]::Matches($index.Content, $pattern) | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Descending -Unique

    $url = $null
    foreach ($p in $patches) {
        $version = "$PythonSeries.$p"
        $candidate = "https://www.python.org/ftp/python/$version/python-$version-amd64.exe"
        try {
            Invoke-WebRequest $candidate -Method Head -UseBasicParsing | Out-Null
            $url = $candidate
            break
        } catch { }   # folder exists but no Windows installer (yet): try the previous release
    }
    if (-not $url) { throw "Couldn't find a Windows installer for Python $PythonSeries on python.org." }

    $installer = Join-Path $env:TEMP (Split-Path $url -Leaf)
    "Downloading $(Split-Path $url -Leaf)..."
    Invoke-WebRequest $url -OutFile $installer -UseBasicParsing

    # Only run the installer if it's signed by the Python Software Foundation
    $sig = Get-AuthenticodeSignature $installer
    if ($sig.Status -ne "Valid" -or $sig.SignerCertificate.Subject -notmatch "Python Software Foundation") {
        Remove-Item $installer -Force
        throw "The Python installer's signature couldn't be verified. Not installing."
    }

    "Installing Python for all users (about a minute)..."
    $proc = Start-Process $installer -ArgumentList "/quiet InstallAllUsers=1 PrependPath=1 Include_test=0" -Wait -PassThru
    Remove-Item $installer -Force
    if ($proc.ExitCode -ne 0 -or -not (Test-Path $pyExe)) { throw "Python installation failed (exit code $($proc.ExitCode))." }
    "Installed: $(& $pyExe --version)"
}

# --- 2. Folders, with safe permissions -----------------------------------------
New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
foreach ($sub in "jobs", "logs", "output", "state", "browsers") {
    New-Item -ItemType Directory -Path (Join-Path $InstallDir $sub) -Force | Out-Null
}
# Administrators and SYSTEM: full control. Other users: read only.
# (By default, any user can change new folders under C:\ - not safe for scripts that run on a schedule.)
& icacls $InstallDir /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX" | Out-Null

# Example jobs (never overwrites your config.json)
$repoJobs = Join-Path (Split-Path $PSScriptRoot -Parent) "jobs"
Copy-Item (Join-Path $repoJobs "*.py") (Join-Path $InstallDir "jobs") -Force
$config = Join-Path $InstallDir "config.json"
if (-not (Test-Path $config)) {
    Copy-Item (Join-Path $repoJobs "config.json") $config
    # config.json may hold a webhook URL: only Administrators and SYSTEM can read it
    & icacls $config /inheritance:r /grant:r "*S-1-5-32-544:F" "*S-1-5-18:F" | Out-Null
}
Copy-Item (Join-Path $PSScriptRoot "2-run-job.ps1") (Join-Path $InstallDir "run-job.ps1") -Force

# --- 3. Playwright in a virtual environment ----------------------------------
$browsers = Join-Path $InstallDir "browsers"
[Environment]::SetEnvironmentVariable("PLAYWRIGHT_BROWSERS_PATH", $browsers, "Machine")
$env:PLAYWRIGHT_BROWSERS_PATH = $browsers

$venvPy = Join-Path $InstallDir ".venv\Scripts\python.exe"
if (-not (Test-Path $venvPy)) {
    "Creating the virtual environment..."
    & $pyExe -m venv (Join-Path $InstallDir ".venv")
    if ($LASTEXITCODE -ne 0) { throw "Couldn't create the virtual environment." }
}

"Installing Playwright..."
& $venvPy -m pip install --upgrade pip --quiet
& $venvPy -m pip install --upgrade playwright --quiet
if ($LASTEXITCODE -ne 0) { throw "pip install playwright failed." }

"Downloading Chromium for Playwright (a few minutes)..."
& $venvPy -m playwright install chromium
if ($LASTEXITCODE -ne 0) { throw "Chromium download failed." }

# --- 4. Quick test --------------------------------------------------------------
"Testing: opening https://example.com in headless Chromium..."
$test = Join-Path $env:TEMP "playwright-test.py"
@'
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    browser = p.chromium.launch(headless=True)
    page = browser.new_page()
    page.goto("https://example.com")
    print("Page title:", page.title())
    browser.close()
'@ | Set-Content $test -Encoding ASCII
& $venvPy $test
$ok = ($LASTEXITCODE -eq 0)
Remove-Item $test -Force
if (-not $ok) { throw "The test failed. See the error above." }

""
"Done. Playwright $(& $venvPy -m playwright --version) is ready in $InstallDir"
"Next: edit $config, then run a job by hand:"
"    & '$InstallDir\run-job.ps1' -Job check_site"
