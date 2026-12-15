# Shows your scheduled Playwright jobs, whether they worked, and the latest log lines.
# Changes nothing. Run in Windows PowerShell as Administrator.

param([string]$InstallDir = "C:\playwright-jobs")

"=== Scheduled jobs ==="
$tasks = Get-ScheduledTask -TaskName "Playwright - *" -ErrorAction SilentlyContinue
if (-not $tasks) {
    "No scheduled jobs yet. Create one with 3-schedule-job.ps1."
} else {
    $tasks | ForEach-Object {
        $info = $_ | Get-ScheduledTaskInfo
        [pscustomobject]@{
            Task      = $_.TaskName
            State     = $_.State
            RunsAs    = $_.Principal.UserId
            LastRun   = $info.LastRunTime
            Result    = switch ($info.LastTaskResult) { 0 { "OK" } 1 { "Problem found (see log)" } 267011 { "Not run yet" } default { "Error $($info.LastTaskResult)" } }
            NextRun   = $info.NextRunTime
        }
    } | Format-Table -AutoSize
}

"=== Latest log lines ==="
$logs = Get-ChildItem (Join-Path $InstallDir "logs") -Filter *.log -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending
$logs | Group-Object { $_.Name -replace '-\d{8}\.log$', '' } | ForEach-Object {
    $latest = $_.Group | Select-Object -First 1
    "--- $($latest.Name) ---"
    Get-Content $latest.FullName -Tail 12
    ""
}

"=== Latest screenshots (saved when a check fails) ==="
Get-ChildItem (Join-Path $InstallDir "output") -Filter *.png -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 5 Name, LastWriteTime | Format-Table -AutoSize

"=== Versions ==="
$venvPy = Join-Path $InstallDir ".venv\Scripts\python.exe"
if (Test-Path $venvPy) { & $venvPy -m playwright --version } else { "Playwright not installed. Run 1-install.ps1." }
