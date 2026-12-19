# Eval WIN-TRAY (Phase 5 step 8): the real Windows app's tray icon and menu, checked from outside with Win32 calls.
# Checks: the tray icon exists; closing hides the pane and the app keeps running; the menu's Show and a second start
# bring it back; on top / desktop modes; "start with Windows" is off by default and toggles the Run value; Quit ends it.
# Menu commands are sent as WM_COMMAND with the ids from windows/runner/tray_icon.h.
# Usage: powershell -File evals/win_tray_check.ps1 [-Exe path]   (build first: flutter build windows --debug)
param([string]$Exe = "$PSScriptRoot\..\apps\client\build\windows\x64\runner\Debug\loudlines.exe")

$ErrorActionPreference = 'Stop'
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class T {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll", EntryPoint="GetWindowLongW")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr GetProp(IntPtr h, string name);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [StructLayout(LayoutKind.Sequential)] public struct NOTIFYICONIDENTIFIER { public uint cbSize; public IntPtr hWnd; public uint uID; public Guid guidItem; }
  [DllImport("shell32.dll")] public static extern int Shell_NotifyIconGetRect(ref NOTIFYICONIDENTIFIER id, out RECT r);
  public static bool HasTrayIcon(IntPtr h) {
    var id = new NOTIFYICONIDENTIFIER(); id.cbSize = (uint)Marshal.SizeOf(id); id.hWnd = h; id.uID = 1;
    RECT r; if (Shell_NotifyIconGetRect(ref id, out r) == 0) return true;
    // Windows 11 hides new icons behind the arrow and gives no place for them: ask the app whether Windows took it.
    return GetProp(h, "LoudLines.TrayIcon") == (IntPtr)1;
  }
}
"@

$cmd = @{ show = 0x4C01; desktop = 0x4C02; pinned = 0x4C03; normal = 0x4C04; startWithWindows = 0x4C05; quit = 0x4C06 }
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$exe = (Resolve-Path $Exe).Path
$checks = [ordered]@{}

function Find-Pane {
  for ($i = 0; $i -lt 60; $i++) {
    $h = [T]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Loud Lines')
    if ($h -ne [IntPtr]::Zero) { return $h }
    Start-Sleep -Milliseconds 500
  }
  throw 'pane window not found'
}
function Send-Command($h, $id) { [void][T]::PostMessage($h, 0x0111, [IntPtr]$id, [IntPtr]::Zero); Start-Sleep -Milliseconds 800 }
function Get-RunValue { (Get-ItemProperty -Path $runKey -Name LoudLines -ErrorAction SilentlyContinue).LoudLines }
function Test-Running { [bool](Get-Process loudlines -ErrorAction SilentlyContinue) }

if (Test-Running) { throw 'close Loud Lines first' }
# The pane saves its mode; put the saved settings back afterwards.
$settings = Join-Path $env:LOCALAPPDATA 'LoudLines\pane.txt'
$savedSettings = if (Test-Path $settings) { Get-Content -Raw $settings } else { $null }
$runBefore = Get-RunValue

try {
  Start-Process $exe | Out-Null
  $h = Find-Pane
  Start-Sleep -Seconds 3   # first frame and saved mode applied

  $checks['tray icon present'] = [T]::HasTrayIcon($h)
  $listed = @(Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' -ErrorAction SilentlyContinue |
    Where-Object { (Get-ItemProperty $_.PSPath).ExecutablePath -eq $exe })
  $checks['Windows lists the tray icon (NotifyIconSettings)'] = ($listed.Count -ge 1)

  [void][T]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)  # WM_CLOSE: the close button, Alt+F4
  Start-Sleep -Seconds 1
  $checks['close hides the pane'] = -not [T]::IsWindowVisible($h)
  $checks['close keeps the app running (tray)'] = (Test-Running) -and [T]::HasTrayIcon($h)

  Send-Command $h $cmd.show
  $checks['menu Show brings it back'] = [T]::IsWindowVisible($h)

  [void][T]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
  Start-Sleep -Seconds 1
  $second = Start-Process $exe -PassThru
  $checks['second start exits'] = $second.WaitForExit(10000)
  Start-Sleep -Milliseconds 800
  $checks['second start shows the hidden pane'] = [T]::IsWindowVisible($h)

  Send-Command $h $cmd.pinned
  $checks['menu On top sets topmost'] = (([T]::GetWindowLong($h, -20) -band 0x8) -ne 0)
  Send-Command $h $cmd.desktop
  $checks['menu Desktop clears topmost'] = (([T]::GetWindowLong($h, -20) -band 0x8) -eq 0) -and [T]::IsWindowVisible($h)

  $checks['start with Windows off by default'] = ($null -eq $runBefore)
  Send-Command $h $cmd.startWithWindows
  $checks['menu turns start with Windows on'] = ((Get-RunValue) -eq ('"' + $exe + '"'))
  Send-Command $h $cmd.startWithWindows
  $checks['menu turns start with Windows off'] = ($null -eq (Get-RunValue))

  Send-Command $h $cmd.quit
  for ($i = 0; $i -lt 40 -and (Test-Running); $i++) { Start-Sleep -Milliseconds 250 }
  $checks['menu Quit ends the app'] = -not (Test-Running)
} finally {
  Get-Process loudlines -ErrorAction SilentlyContinue | Stop-Process -Force
  if ($null -eq $runBefore) { Remove-ItemProperty -Path $runKey -Name LoudLines -ErrorAction SilentlyContinue }
  if ($null -ne $savedSettings) { Set-Content -NoNewline -Path $settings -Value $savedSettings }
}

$failed = @($checks.GetEnumerator() | Where-Object { $_.Value -is [bool] -and -not $_.Value } | ForEach-Object { $_.Key })
$out = Join-Path $PSScriptRoot '..\docs\evidence\phase-5'
New-Item -ItemType Directory -Force $out | Out-Null
$file = Join-Path $out ("win-tray-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
[ordered]@{ checks = $checks; failed = $failed } | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 $file
$checks | Format-Table -AutoSize | Out-String | Write-Output
if ($failed.Count -eq 0) { "WIN-TRAY PASS ($file)" } else { "WIN-TRAY FAIL: $($failed -join '; ')"; exit 1 }
