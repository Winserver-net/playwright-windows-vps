# Runs one Playwright job and writes its output to a daily log file.
# 1-install.ps1 copies this script to C:\playwright-jobs\run-job.ps1, and the
# scheduled tasks call that copy. You can also run it by hand:
#
#   & C:\playwright-jobs\run-job.ps1 -Job check_site
#
# -Job is the name of a .py file in C:\playwright-jobs\jobs (without .py).
# Logs and screenshots older than -KeepDays are deleted automatically.

param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[A-Za-z0-9_-]+$')][string]$Job,
    [string]$InstallDir = "C:\playwright-jobs",
    [int]$KeepDays = 14
)

$venvPy = Join-Path $InstallDir ".venv\Scripts\python.exe"
$script = Join-Path $InstallDir "jobs\$Job.py"
$logDir = Join-Path $InstallDir "logs"
$log    = Join-Path $logDir ("{0}-{1}.log" -f $Job, (Get-Date -Format "yyyyMMdd"))

if (-not (Test-Path $script)) { throw "Job not found: $script" }

# Set these here too, so the job works even if the scheduled task started
# before the machine-wide setting was added.
$env:PLAYWRIGHT_BROWSERS_PATH = Join-Path $InstallDir "browsers"
$env:PYTHONIOENCODING = "utf-8"

Add-Content $log ("===== {0}  start {1} =====" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Job) -Encoding UTF8

Push-Location (Join-Path $InstallDir "jobs")
try {
    $output = & $venvPy -u $script 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}

if ($output) { Add-Content $log $output -Encoding UTF8 }
Add-Content $log ("===== {0}  end (exit code {1}) =====" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $code) -Encoding UTF8
$output

# Housekeeping
$cutoff = (Get-Date).AddDays(-$KeepDays)
foreach ($dir in $logDir, (Join-Path $InstallDir "output")) {
    Get-ChildItem $dir -File -ErrorAction SilentlyContinue | Where-Object LastWriteTime -lt $cutoff | Remove-Item -Force -ErrorAction SilentlyContinue
}

exit $code
