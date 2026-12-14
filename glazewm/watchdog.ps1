$ErrorActionPreference = 'SilentlyContinue'
$logPath = 'C:\Users\Alex\.glzr\glazewm\watchdog.log'
$cliPath = 'C:\Program Files\glzr.io\GlazeWM\cli\glazewm.exe'
$glazeExe = 'C:\Program Files\glzr.io\GlazeWM\glazewm.exe'
$probeMode = 'watchdog'
$probeKey = 0x87
$checkInterval = 20
$strikesBeforeRestart = 2
$graceAfterRestart = 30
$cliTimeout = 5000

$mutex = New-Object System.Threading.Mutex($false, 'GlazeWmWatchdog')
if (-not $mutex.WaitOne(0)) { exit }

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class GlazeWatchdog {
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
  [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
  [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
  [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
  [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr token, int cls, out uint info, uint length, out uint returned);

  public static void Tap(byte vk) {
    keybd_event(vk, 0, 0, UIntPtr.Zero);
    keybd_event(vk, 0, 2, UIntPtr.Zero);
  }

  public static bool ModifiersDown() {
    foreach (int vk in new[] { 0x10, 0x11, 0x12, 0x5B, 0x5C })
      if ((GetAsyncKeyState(vk) & 0x8000) != 0) return true;
    return false;
  }

  public static bool ForegroundIsProbeable() {
    IntPtr hwnd = GetForegroundWindow();
    if (hwnd == IntPtr.Zero) return false;
    uint pid;
    GetWindowThreadProcessId(hwnd, out pid);
    if (pid == 0) return false;
    IntPtr process = OpenProcess(0x1000, false, pid);
    if (process == IntPtr.Zero) return false;
    try {
      IntPtr token;
      if (!OpenProcessToken(process, 0x0008, out token)) return false;
      try {
        uint elevated, returned;
        if (!GetTokenInformation(token, 20, out elevated, 4, out returned)) return false;
        return elevated == 0;
      } finally { CloseHandle(token); }
    } finally { CloseHandle(process); }
  }
}
"@

function Write-Log($message) {
    $file = Get-Item -Path $logPath -ErrorAction SilentlyContinue
    if ($file -and $file.Length -gt 200KB) { Clear-Content -Path $logPath }
    Add-Content -Path $logPath -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + ' ' + $message)
}

function Invoke-Cli([string]$arguments) {
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $cliPath
    $info.Arguments = $arguments
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $process = [System.Diagnostics.Process]::Start($info)
    if (-not $process) { return $null }
    $output = $process.StandardOutput.ReadToEndAsync()
    if (-not $process.WaitForExit($cliTimeout)) {
        $process.Kill()
        return $null
    }
    try { $output.Result | ConvertFrom-Json } catch { $null }
}

function Get-WmProcess {
    Get-Process -Name 'glazewm' -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -notlike '*\cli\glazewm.exe' } |
        Select-Object -First 1
}

function Test-Paused {
    $response = Invoke-Cli 'query paused'
    if (-not $response) { return $null }
    ($response.data -eq $true) -or ($response.data.paused -eq $true)
}

function Test-ProbeActive {
    $response = Invoke-Cli 'query binding-modes'
    if (-not $response) { return $null }
    @($response.data.bindingModes | Where-Object { $_.name -eq $probeMode }).Count -gt 0
}

function Clear-Probe {
    Invoke-Cli "command wm-disable-binding-mode --name $probeMode" | Out-Null
}

function Test-Hook {
    if ([GlazeWatchdog]::ModifiersDown()) { return $null }
    if (-not [GlazeWatchdog]::ForegroundIsProbeable()) { return $null }
    $paused = Test-Paused
    if ($paused -ne $false) { return $null }
    $active = Test-ProbeActive
    if ($null -eq $active) { return $null }
    if ($active) { Clear-Probe }

    [GlazeWatchdog]::Tap($probeKey)
    for ($attempt = 0; $attempt -lt 10; $attempt++) {
        Start-Sleep -Milliseconds 150
        if (Test-ProbeActive) {
            Clear-Probe
            return $true
        }
    }
    $false
}

function Restart-Wm($wm) {
    Write-Log "keyboard hook of pid $($wm.Id) is gone, restarting GlazeWM"
    Invoke-Cli 'command wm-exit' | Out-Null
    if (-not $wm.WaitForExit(5000)) {
        Write-Log "pid $($wm.Id) ignored wm-exit, killing it"
        Stop-Process -Id $wm.Id -Force
        $wm.WaitForExit(5000) | Out-Null
    }
    Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$glazeExe`""
}

Write-Log 'started'
$strikes = 0
$quietUntil = Get-Date

while ($true) {
    Start-Sleep -Seconds $checkInterval
    if ((Get-Date) -lt $quietUntil) { continue }
    $wm = Get-WmProcess
    if (-not $wm) { $strikes = 0; continue }

    $result = Test-Hook
    if ($null -eq $result) { continue }
    if ($result) { $strikes = 0; continue }

    $strikes++
    if ($strikes -lt $strikesBeforeRestart) { continue }
    Restart-Wm $wm
    $strikes = 0
    $quietUntil = (Get-Date).AddSeconds($graceAfterRestart)
}
