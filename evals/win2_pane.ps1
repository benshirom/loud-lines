# Eval WIN-2 (Phase 5 step 9): the real pane code (windows/runner/desktop_pane.cpp) after "Show desktop" (Win+D).
# Builds the S4 test screen on the current runner with LL_TEST_HOOKS, which presses Win+D and clicks the pane
# center with the real mouse. Pass (spike S4 rule): desktop and pinned modes stay visible and take the click in
# every round. Control: a plain window with a title bar (evals/lib/win_control_window.ps1) must be minimized by
# Win+D in every round, which shows the presses really happened. Since step 7 the pane has no title bar, and Windows 11
# does not hide such a window in normal mode either, so normal mode is reported but is no longer the control.
# Do not use the PC while it runs (about 90 s). The saved pane settings are put back afterwards.
# Usage: powershell -File evals/win2_pane.ps1 [-Rounds 5]
param([int]$Rounds = 5)
$ErrorActionPreference = 'Stop'
$env:PUB_CACHE = 'C:\dev\pub-cache'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-5'
$resultFile = 'C:\dev\tools\ll-win2-result.txt'  # not TEMP: the Windows user folder has a Hebrew name
New-Item -ItemType Directory -Force $out | Out-Null
$settings = Join-Path $env:LOCALAPPDATA 'LoudLines\pane.txt'
$savedSettings = if (Test-Path $settings) { Get-Content -Raw $settings } else { $null }
if (Get-Process loudlines -ErrorAction SilentlyContinue) { throw 'close Loud Lines first' }

Push-Location (Join-Path $repo 'apps\client')
try {
  # Test hooks only in this build (CMakeLists.txt checks the variable); never ship this exe.
  $env:LL_TEST_HOOKS = '1'
  & C:\dev\flutter\bin\flutter.bat build windows --profile -t lib/spikes/s4_pane/s4_main.dart --dart-define=S4_AUTORUN=true "--dart-define=S4_OUT=$resultFile" "--dart-define=S4_ROUNDS=$Rounds"
  if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
  Remove-Item Env:\LL_TEST_HOOKS
  Remove-Item $resultFile -ErrorAction SilentlyContinue
  $controlFile = 'C:\dev\tools\ll-win2-control.txt'
  Remove-Item $controlFile -ErrorAction SilentlyContinue
  $control = Start-Process powershell -PassThru -ArgumentList @("-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", (Join-Path $PSScriptRoot "lib\win_control_window.ps1"), "-Out", $controlFile)
  Start-Sleep -Seconds 3
  $exe = (Resolve-Path 'build\windows\x64\runner\Profile\loudlines.exe').Path
  $proc = Start-Process $exe -PassThru
  if (-not $proc.WaitForExit(300000)) { $proc.Kill(); throw 'No result within 300 s.' }
  Start-Sleep -Seconds 1
  $controlMinimized = [int](Get-Content $controlFile -ErrorAction SilentlyContinue)
} finally {
  Remove-Item Env:\LL_TEST_HOOKS -ErrorAction SilentlyContinue
  Get-Process loudlines -ErrorAction SilentlyContinue | Stop-Process -Force
  if ($control) { Stop-Process -Id $control.Id -Force -ErrorAction SilentlyContinue }
  if ($null -ne $savedSettings) { Set-Content -NoNewline -Path $settings -Value $savedSettings }
  Pop-Location
}
if (-not (Test-Path $resultFile)) { throw 'App exited without a result file.' }
$json = ((Get-Content $resultFile -Raw).Trim() -split 'S4RESULT ', 2)[1]
$r = ($json | ConvertFrom-Json).results
$checks = [ordered]@{
  'desktop: visible after Win+D every round' = ($r.desktop.visibleAfterShowDesktop -eq $Rounds)
  'desktop: click works every round'         = ($r.desktop.clickWorked -eq $Rounds)
  'pinned: visible after Win+D every round'  = ($r.pinned.visibleAfterShowDesktop -eq $Rounds)
  'pinned: click works every round'          = ($r.pinned.clickWorked -eq $Rounds)
  'control window minimized by every Win+D round' = ($controlMinimized -ge 3 * $Rounds)
}
$failed = @($checks.GetEnumerator() | Where-Object { -not $_.Value } | ForEach-Object { $_.Key })
$file = Join-Path $out ("win2-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
[ordered]@{ rounds = $Rounds; controlMinimized = $controlMinimized; normalModeVisible = $r.normal.visibleAfterShowDesktop; checks = $checks; failed = $failed; s4 = ($json | ConvertFrom-Json) } | ConvertTo-Json -Depth 6 | Set-Content -Encoding utf8 $file
$checks | Format-Table -AutoSize | Out-String | Write-Output
if ($failed.Count -eq 0) { "WIN-2 PASS ($file)" } else { "WIN-2 FAIL: $($failed -join '; ')"; exit 1 }
