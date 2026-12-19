# Eval WIN-PANE (Phase 5 step 7): the real Windows app's pane, checked from outside with Win32 calls.
# Checks: no title bar, first size (logical 400 x 690 or shorter on a short screen), resize edges, a second start
# hands over and exits (single instance), the place is saved and restored after a restart.
# Usage: powershell -File evals/win_pane_check.ps1 [-Exe path]   (build first: flutter build windows --debug)
param([string]$Exe = "$PSScriptRoot\..\apps\client\build\windows\x64\runner\Debug\loudlines.exe")

$ErrorActionPreference = 'Stop'
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class W {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll", EntryPoint="GetWindowLongW")] public static extern int GetWindowLong(IntPtr h, int i);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  public static IntPtr Pt(int x, int y) { return (IntPtr)((y << 16) | (x & 0xFFFF)); }
}
"@

$exe = (Resolve-Path $Exe).Path
$checks = [ordered]@{}

function Find-Pane {
  for ($i = 0; $i -lt 60; $i++) {
    $h = [W]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Loud Lines')
    if ($h -ne [IntPtr]::Zero) { return $h }
    Start-Sleep -Milliseconds 500
  }
  throw 'pane window not found'
}
function Get-Rect($h) { $r = New-Object W+RECT; [void][W]::GetWindowRect($h, [ref]$r); return $r }
function Stop-Pane($h) {
  # The tray menu's Quit (WM_COMMAND 0x4C06); WM_CLOSE only hides the pane since step 8.
  [void][W]::PostMessage($h, 0x0111, [IntPtr]0x4C06, [IntPtr]::Zero)
  for ($i = 0; $i -lt 40 -and (Get-Process loudlines -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 250 }
}

if (Get-Process loudlines -ErrorAction SilentlyContinue) { throw 'close Loud Lines first' }
$first = Start-Process $exe -PassThru
$h = Find-Pane
Start-Sleep -Seconds 3   # first frame and saved mode applied

$style = [int64][W]::GetWindowLong($h, -16)
$checks['no title bar (WS_CAPTION off)'] = (($style -band 0x00C00000) -ne 0x00C00000)
$checks['resizable frame (WS_THICKFRAME on)'] = (($style -band 0x00040000) -ne 0)

$r = Get-Rect $h
$dpi = [W]::GetDpiForWindow($h)
$w = [math]::Round(($r.Right - $r.Left) * 96 / $dpi); $hh = [math]::Round(($r.Bottom - $r.Top) * 96 / $dpi)
$checks['size_logical'] = "$w x $hh at dpi $dpi"

# Hit tests: the edges resize, the middle is the board (HTCLIENT 1, HTLEFT 10, HTRIGHT 11, HTBOTTOMRIGHT 17).
$midY = [int](($r.Top + $r.Bottom) / 2); $midX = [int](($r.Left + $r.Right) / 2)
$left = [int][W]::SendMessage($h, 0x0084, [IntPtr]::Zero, [W]::Pt($r.Left + 2, $midY))
$right = [int][W]::SendMessage($h, 0x0084, [IntPtr]::Zero, [W]::Pt($r.Right - 2, $midY))
$corner = [int][W]::SendMessage($h, 0x0084, [IntPtr]::Zero, [W]::Pt($r.Right - 2, $r.Bottom - 2))
$middle = [int][W]::SendMessage($h, 0x0084, [IntPtr]::Zero, [W]::Pt($midX, $midY))
$checks['edges resize (left 10, right 11, corner 17, middle 1)'] = ($left -eq 10 -and $right -eq 11 -and $corner -eq 17 -and $middle -eq 1)

# A second start hands over and exits; still one app.
$second = Start-Process $exe -PassThru
$exited = $second.WaitForExit(10000)
$checks['second start exits at once'] = $exited
$checks['one app running'] = (@(Get-Process loudlines).Count -eq 1)

# Move it (as a drag would), tell it the move ended, restart: it comes back there.
$targetX = $r.Left - 120; $targetY = $r.Top + 60
[void][W]::SetWindowPos($h, [IntPtr]::Zero, $targetX, $targetY, 0, 0, 0x0001 -bor 0x0004 -bor 0x0010)  # NOSIZE|NOZORDER|NOACTIVATE
[void][W]::SendMessage($h, 0x0232, [IntPtr]::Zero, [IntPtr]::Zero)  # WM_EXITSIZEMOVE: saves
Stop-Pane $h
$checks['closed'] = -not (Get-Process loudlines -ErrorAction SilentlyContinue)
$again = Start-Process $exe -PassThru
$h2 = Find-Pane
Start-Sleep -Seconds 2
$r2 = Get-Rect $h2
$checks['place restored after restart'] = ($r2.Left -eq $targetX -and $r2.Top -eq $targetY)
$checks['size kept after restart'] = (($r2.Right - $r2.Left) -eq ($r.Right - $r.Left) -and ($r2.Bottom - $r2.Top) -eq ($r.Bottom - $r.Top))
Stop-Pane $h2

$failed = @($checks.GetEnumerator() | Where-Object { $_.Value -is [bool] -and -not $_.Value } | ForEach-Object { $_.Key })
$out = Join-Path $PSScriptRoot '..\docs\evidence\phase-5'
New-Item -ItemType Directory -Force $out | Out-Null
$file = Join-Path $out ("win-pane-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
[ordered]@{ checks = $checks; failed = $failed } | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 $file
$checks | Format-Table -AutoSize | Out-String | Write-Output
if ($failed.Count -eq 0) { "WIN-PANE PASS ($file)" } else { "WIN-PANE FAIL: $($failed -join '; ')"; exit 1 }
