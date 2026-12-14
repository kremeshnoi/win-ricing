#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

$User     = "$env:USERDOMAIN\$env:USERNAME"
$AhkExe   = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
$AhkArg   = "$env:USERPROFILE\.glzr\glazewm\index.ahk"
$GlazeExe = 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe'
$EveVbs   = "$env:USERPROFILE\.glzr\glazewm\eve.vbs"
$ZenVbs   = "$env:USERPROFILE\.glzr\glazewm\zen.vbs"
$CommVbs  = "$env:USERPROFILE\.glzr\glazewm\comm.vbs"
$WatchdogVbs = "$env:USERPROFILE\.glzr\glazewm\watchdog.vbs"
$TaskPath = '\win-ricing\'
$RunKey   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

foreach ($p in $AhkExe, $AhkArg, $GlazeExe, $EveVbs, $ZenVbs, $CommVbs, $WatchdogVbs) {
    if (-not (Test-Path -LiteralPath $p)) { throw "not found: $p" }
}

$trigger   = New-ScheduledTaskTrigger -AtLogOn -User $User
$principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Highest
$settings  = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -MultipleInstances IgnoreNew `
    -StartWhenAvailable `
    -RestartCount 3 `
    -RestartInterval (New-TimeSpan -Minutes 1)

function Register-RicingTask {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Execute,
        [string]$Argument
    )
    $action = if ($Argument) {
        New-ScheduledTaskAction -Execute $Execute -Argument $Argument
    } else {
        New-ScheduledTaskAction -Execute $Execute
    }
    Unregister-ScheduledTask -TaskPath $TaskPath -TaskName $Name -Confirm:$false -ErrorAction SilentlyContinue
    Register-ScheduledTask -TaskPath $TaskPath -TaskName $Name `
        -Action $action -Trigger $trigger -Principal $principal -Settings $settings | Out-Null
    Write-Host "task registered: $TaskPath$Name (RunLevel=Highest)"
}

Register-RicingTask -Name 'autohotkey' -Execute $AhkExe -Argument $AhkArg

foreach ($stale in 'glazewm', 'games-watcher') {
    Unregister-ScheduledTask -TaskPath $TaskPath -TaskName $stale -Confirm:$false -ErrorAction SilentlyContinue
}

$lnk = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\no-start-menu.lnk"
if (Test-Path -LiteralPath $lnk) {
    Remove-Item -LiteralPath $lnk -Force
    Write-Host "removed startup shortcut: $lnk"
}

Set-ItemProperty -Path $RunKey -Name 'GlazeWM' -Value $GlazeExe -Type String
Write-Host "Run\GlazeWM = $GlazeExe"

foreach ($stale in 'GlazeWM Autotiling', 'GlazeWM Autolaunch') {
    Remove-ItemProperty -Path $RunKey -Name $stale -ErrorAction SilentlyContinue
}

$eveCmd = "wscript.exe `"$EveVbs`""
Set-ItemProperty -Path $RunKey -Name 'GlazeWM Eve' -Value $eveCmd -Type String
Write-Host "Run\GlazeWM Eve = $eveCmd"

$zenCmd = "wscript.exe `"$ZenVbs`""
Set-ItemProperty -Path $RunKey -Name 'GlazeWM Zen' -Value $zenCmd -Type String
Write-Host "Run\GlazeWM Zen = $zenCmd"

$commCmd = "wscript.exe `"$CommVbs`""
Set-ItemProperty -Path $RunKey -Name 'GlazeWM Comm' -Value $commCmd -Type String
Write-Host "Run\GlazeWM Comm = $commCmd"

$watchdogCmd = "wscript.exe `"$WatchdogVbs`""
Set-ItemProperty -Path $RunKey -Name 'GlazeWM Watchdog' -Value $watchdogCmd -Type String
Write-Host "Run\GlazeWM Watchdog = $watchdogCmd"

$policy = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\System'
if (-not (Test-Path -LiteralPath $policy)) { New-Item -Path $policy -Force | Out-Null }
Set-ItemProperty -Path $policy -Name 'DisableLockWorkstation' -Value 1 -Type DWord
Write-Host "DisableLockWorkstation = 1"

Get-Process -Name 'AutoHotkey64' -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 1
Start-ScheduledTask -TaskPath $TaskPath -TaskName 'autohotkey'

$wm = Get-Process -Name 'glazewm' -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike '*\cli\glazewm.exe' }
if (-not $wm) {
    Start-Process -FilePath 'explorer.exe' -ArgumentList $GlazeExe
}
Start-Sleep -Seconds 4

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*autotiling.ps1*' -or $_.CommandLine -like '*autolaunch.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*eve.ps1*' -or $_.CommandLine -like '*zen.ps1*' -or $_.CommandLine -like '*comm.ps1*' -or $_.CommandLine -like '*watchdog.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Process -FilePath 'explorer.exe' -ArgumentList $EveVbs
Start-Process -FilePath 'explorer.exe' -ArgumentList $ZenVbs
Start-Process -FilePath 'explorer.exe' -ArgumentList $CommVbs
Start-Process -FilePath 'explorer.exe' -ArgumentList $WatchdogVbs
Start-Sleep -Seconds 2

Write-Host ''
& "$PSScriptRoot\doctor.ps1"
