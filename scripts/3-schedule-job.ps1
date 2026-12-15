# Runs a Playwright job automatically on a schedule, even when nobody is signed in.
# Run in Windows PowerShell as Administrator.
#
#   .\3-schedule-job.ps1 -Job check_site -EveryMinutes 15
#   .\3-schedule-job.ps1 -Job watch_page -DailyAt 09:00
#   .\3-schedule-job.ps1 -Job check_site -Remove
#
# By default the job runs as a separate, limited Windows user ("pwrunner") that
# this script creates. A browser visits outside websites, so it shouldn't run
# with full control of the server. -AsSystem runs it as SYSTEM instead (simpler,
# but less safe).

param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[A-Za-z0-9_-]+$')][string]$Job,
    [int]$EveryMinutes = 0,
    [ValidatePattern('^(\d{1,2}:\d{2})?$')][string]$DailyAt = "",
    [switch]$AsSystem,
    [switch]$Remove,
    [string]$InstallDir = "C:\playwright-jobs",
    [string]$RunnerUser = "pwrunner"
)

$ErrorActionPreference = "Stop"
$TaskName = "Playwright - $Job"

if ($Remove) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    "Task '$TaskName' removed."
    return
}

$runner = Join-Path $InstallDir "run-job.ps1"
if (-not (Test-Path (Join-Path $InstallDir "jobs\$Job.py"))) { throw "Job not found: $InstallDir\jobs\$Job.py" }
if (-not (Test-Path $runner)) { throw "run-job.ps1 not found. Run 1-install.ps1 first." }

# --- When to run ---------------------------------------------------------------
if ($DailyAt) {
    $at = [datetime]::ParseExact($DailyAt.PadLeft(5, '0'), "HH:mm", [Globalization.CultureInfo]::InvariantCulture)
    $trigger = New-ScheduledTaskTrigger -Daily -At $at
    $when = "every day at $DailyAt"
} else {
    if ($EveryMinutes -eq 0) { $EveryMinutes = 60 }
    if ($EveryMinutes -lt 5) { throw "Use -EveryMinutes 5 or more. Checking websites more often can get you blocked." }
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $EveryMinutes)
    $when = "every $EveryMinutes minutes"
}

$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$runner`" -Job $Job -InstallDir `"$InstallDir`""
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -MultipleInstances IgnoreNew -StartWhenAvailable

# --- Who runs it ---------------------------------------------------------------
if ($AsSystem) {
    $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null
    $who = "SYSTEM"
} else {
    # New random password every time (nobody needs to know it; only Task Scheduler uses it)
    $chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789!#%+=?@'
    $bytes = New-Object byte[] 28
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $plain = "Aa1!" + (-join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] }))
    $secure = ConvertTo-SecureString $plain -AsPlainText -Force

    if (Get-LocalUser -Name $RunnerUser -ErrorAction SilentlyContinue) {
        Set-LocalUser -Name $RunnerUser -Password $secure
    } else {
        New-LocalUser -Name $RunnerUser -Password $secure -PasswordNeverExpires -UserMayNotChangePassword `
            -AccountNeverExpires -Description "Runs Playwright scheduled jobs" | Out-Null
    }
    try { Add-LocalGroupMember -SID "S-1-5-32-545" -Member $RunnerUser -ErrorAction Stop } catch { }   # already a member

    # Other jobs already running as this user need the new password too
    Get-ScheduledTask -TaskName "Playwright - *" -ErrorAction SilentlyContinue |
        Where-Object { $_.TaskName -ne $TaskName -and $_.Principal.UserId -match "(^|\\)$([regex]::Escape($RunnerUser))$" } |
        ForEach-Object { Set-ScheduledTask -TaskName $_.TaskName -User "$env:COMPUTERNAME\$RunnerUser" -Password $plain | Out-Null }

    # The runner can write logs, screenshots and state, and read config.json - nothing else
    foreach ($sub in "logs", "output", "state") {
        & icacls (Join-Path $InstallDir $sub) /grant "${RunnerUser}:(OI)(CI)M" | Out-Null
    }
    & icacls (Join-Path $InstallDir "config.json") /grant "${RunnerUser}:R" | Out-Null

    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings `
        -User "$env:COMPUTERNAME\$RunnerUser" -Password $plain -RunLevel Limited -Force | Out-Null
    $plain = $null
    $who = $RunnerUser
}

"Task '$TaskName' created: runs $when as $who."
"Run it now to test:   Start-ScheduledTask -TaskName '$TaskName'"
"Then check results:   .\4-check.ps1"
