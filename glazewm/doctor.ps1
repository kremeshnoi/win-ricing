$ErrorActionPreference = 'Continue'

Add-Type -ErrorAction SilentlyContinue -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class RicingElev {
  [DllImport("advapi32.dll", SetLastError=true)]
  static extern bool OpenProcessToken(IntPtr h, uint acc, out IntPtr tok);
  [DllImport("advapi32.dll", SetLastError=true)]
  static extern bool GetTokenInformation(IntPtr tok, int cls, out uint info, uint len, out uint ret);
  public static string Of(IntPtr h) {
    IntPtr tok; uint elevation; uint ret;
    if (!OpenProcessToken(h, 0x0008, out tok)) return "denied";
    if (!GetTokenInformation(tok, 20, out elevation, 4, out ret)) return "unknown";
    return elevation != 0 ? "elevated" : "normal";
  }
}
"@

function Get-Elevation {
    param([string]$Name, [string]$ExcludePathLike)
    $procs = Get-Process -Name $Name -ErrorAction SilentlyContinue
    if ($ExcludePathLike) {
        $procs = $procs | Where-Object { $_.Path -notlike $ExcludePathLike }
    }
    if (-not $procs) { return 'not running' }
    ($procs | ForEach-Object {
        try { [RicingElev]::Of($_.Handle) } catch { 'elevated' }
    } | Sort-Object -Unique) -join ','
}

$rows = @()

$ahk   = Get-Elevation 'AutoHotkey64'
$glaze = Get-Elevation 'glazewm' -ExcludePathLike '*\cli\glazewm.exe'
$yasb  = Get-Elevation 'yasb'

$rows += [PSCustomObject]@{ Check = 'AutoHotkey'; Value = $ahk;   Ok = ($ahk -eq 'elevated') }
$rows += [PSCustomObject]@{ Check = 'GlazeWM';    Value = $glaze; Ok = ($glaze -eq 'normal') }
$rows += [PSCustomObject]@{ Check = 'YASB';       Value = $yasb;  Ok = ($yasb -ne 'not running') }

$task = Get-ScheduledTask -TaskPath '\win-ricing\' -TaskName 'autohotkey' -ErrorAction SilentlyContinue
$info = if ($task) { Get-ScheduledTaskInfo -TaskPath '\win-ricing\' -TaskName 'autohotkey' } else { $null }
$val  = if ($task) { "$($task.State), $($task.Principal.RunLevel), rc=0x{0:X}" -f $info.LastTaskResult } else { 'missing' }
$rows += [PSCustomObject]@{ Check = 'task autohotkey'; Value = $val; Ok = ($task -and $task.Principal.RunLevel -eq 'Highest' -and $info.LastTaskResult -in 0, 0x41301) }

$run = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).GlazeWM
$rows += [PSCustomObject]@{ Check = 'Run\GlazeWM'; Value = $(if ($run) { 'present' } else { 'absent' }); Ok = [bool]$run }

$runEve = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).'GlazeWM Eve'
$rows += [PSCustomObject]@{ Check = 'Run\GlazeWM Eve'; Value = $(if ($runEve) { 'present' } else { 'absent' }); Ok = [bool]$runEve }

$eveProc = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*eve.ps1*' }
$rows += [PSCustomObject]@{ Check = 'eve daemon'; Value = $(if ($eveProc) { "running, pid $($eveProc.ProcessId -join ',')" } else { 'not running' }); Ok = [bool]$eveProc }

$runZen = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).'GlazeWM Zen'
$rows += [PSCustomObject]@{ Check = 'Run\GlazeWM Zen'; Value = $(if ($runZen) { 'present' } else { 'absent' }); Ok = [bool]$runZen }

$zenProc = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*zen.ps1*' }
$rows += [PSCustomObject]@{ Check = 'zen daemon'; Value = $(if ($zenProc) { "running, pid $($zenProc.ProcessId -join ',')" } else { 'not running' }); Ok = [bool]$zenProc }

$runComm = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).'GlazeWM Comm'
$rows += [PSCustomObject]@{ Check = 'Run\GlazeWM Comm'; Value = $(if ($runComm) { 'present' } else { 'absent' }); Ok = [bool]$runComm }

$commProc = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*comm.ps1*' }
$rows += [PSCustomObject]@{ Check = 'comm daemon'; Value = $(if ($commProc) { "running, pid $($commProc.ProcessId -join ',')" } else { 'not running' }); Ok = [bool]$commProc }

$runWatchdog = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).'GlazeWM Watchdog'
$rows += [PSCustomObject]@{ Check = 'Run\GlazeWM Watchdog'; Value = $(if ($runWatchdog) { 'present' } else { 'absent' }); Ok = [bool]$runWatchdog }

$watchdogProc = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*watchdog.ps1*' }
$rows += [PSCustomObject]@{ Check = 'watchdog daemon'; Value = $(if ($watchdogProc) { "running, pid $($watchdogProc.ProcessId -join ',')" } else { 'not running' }); Ok = [bool]$watchdogProc }

$lnk = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\no-start-menu.lnk"
$rows += [PSCustomObject]@{ Check = 'old Startup shortcut'; Value = $(if (Test-Path -LiteralPath $lnk) { 'present' } else { 'absent' }); Ok = (-not (Test-Path -LiteralPath $lnk)) }

$lock = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System' -ErrorAction SilentlyContinue).DisableLockWorkstation
$rows += [PSCustomObject]@{ Check = 'DisableLockWorkstation'; Value = "$lock"; Ok = ($lock -eq 1) }

$ahkFile = "$env:USERPROFILE\.glzr\glazewm\index.ahk"
$rows += [PSCustomObject]@{ Check = 'index.ahk'; Value = $(if (Test-Path -LiteralPath $ahkFile) { 'deployed' } else { 'missing' }); Ok = (Test-Path -LiteralPath $ahkFile) }

$navOut = & wsl.exe -e /home/kremeshnoi/.local/bin/herdr-nav 2>&1
$navOk  = "$navOut" -match 'usage: herdr-nav'
$rows += [PSCustomObject]@{ Check = 'herdr-nav via wsl'; Value = $(if ($navOk) { 'reachable' } else { "$navOut" }); Ok = $navOk }

$sock = & wsl.exe -e test -S /home/kremeshnoi/.config/herdr/herdr.sock
$sockOk = ($LASTEXITCODE -eq 0)
$rows += [PSCustomObject]@{ Check = 'herdr.sock'; Value = $(if ($sockOk) { 'present' } else { 'absent (herdr not running)' }); Ok = $sockOk }

$rows | Format-Table Check, Value, @{ L = ''; E = { if ($_.Ok) { 'ok' } else { 'FAIL' } } } -AutoSize

if ($rows | Where-Object { -not $_.Ok }) { exit 1 }
