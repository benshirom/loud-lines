# Phase 2 evidence: opens the Windows app in each demo state and language and saves a screenshot.
# Owns only launching, waiting and capturing the app window; the app itself is not changed.
# Used for docs/evidence/phase-2. Run after: flutter build windows --release
param(
  [string]$Exe = "$PSScriptRoot\..\apps\client\build\windows\x64\runner\Release\loudlines.exe",
  [string]$Out = "$PSScriptRoot\..\docs\evidence\phase-2"
)
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Win {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int ht, bool r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
"@
[Win]::SetProcessDPIAware() | Out-Null

# Each shot: demo state, language, window width, height, and seconds to wait.
# Drawing shots wait about 1 s, so the friend's line is caught while it arrives.
$shots = @(
  @('boardEmpty', 'he', 480, 900, 3), @('boardDrawing', 'en', 480, 900, 1),
  @('boardDrawing', 'he', 480, 900, 4), @('invite', 'he', 480, 900, 3),
  @('lineLab', 'en', 480, 900, 3), @('boardDrawing', 'he', 1280, 800, 4),
  @('boardDrawing', 'en', 360, 420, 4), @('boardDrawing', 'he', 260, 520, 4)
)
foreach ($s in $shots) {
  $p = Start-Process -FilePath $Exe -ArgumentList "--start=$($s[0])", "--lang=$($s[1])" -PassThru
  $h = [IntPtr]::Zero
  for ($i = 0; $i -lt 50 -and $h -eq [IntPtr]::Zero; $i++) {
    Start-Sleep -Milliseconds 200; $p.Refresh(); $h = $p.MainWindowHandle
  }
  [Win]::MoveWindow($h, 40, 40, $s[2], $s[3], $true) | Out-Null
  [Win]::SetForegroundWindow($h) | Out-Null
  Start-Sleep -Seconds $s[4]
  $r = New-Object Win+RECT; [Win]::GetWindowRect($h, [ref]$r) | Out-Null
  $bmp = New-Object System.Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($r.L, $r.T, 0, 0, $bmp.Size)
  $name = "win-$($s[0])-$($s[1])-$($s[2])x$($s[3]).png"
  $bmp.Save((Join-Path $Out $name)); $g.Dispose(); $bmp.Dispose()
  Stop-Process -Id $p.Id
  "saved $name"
}
