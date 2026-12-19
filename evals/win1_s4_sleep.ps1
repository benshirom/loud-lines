# Eval WIN-1, sleep part (spike S4): starts the pane in desktop mode, waits while Ben puts the PC to
# sleep and wakes it, then checks the pane is still on the desktop after Win+D and saves the pane's
# event log ("going to sleep", "woke up") to docs/evidence/phase-1/.
# Usage: evals\win1_s4_sleep.ps1   (from the terminal panel; Ben sleeps and wakes the PC by hand)
param([int]$WaitMinutes = 30)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-1'
$stateFile = 'C:\dev\tools\s4-state-sleep.json'

# Win+D from a script, the same keys a person presses.
Add-Type -Namespace LoudLines -Name Keys -MemberDefinition @'
[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, System.UIntPtr extra);
'@
function Send-ShowDesktop {
  [LoudLines.Keys]::keybd_event(0x5B, 0, 0, [UIntPtr]::Zero)
  [LoudLines.Keys]::keybd_event(0x44, 0, 0, [UIntPtr]::Zero)
  [LoudLines.Keys]::keybd_event(0x44, 0, 2, [UIntPtr]::Zero)
  [LoudLines.Keys]::keybd_event(0x5B, 0, 2, [UIntPtr]::Zero)
}
function Get-PaneState { Get-Content $stateFile -Raw | ConvertFrom-Json }

Set-Location (Join-Path $repo 'apps\client')
flutter build windows --profile -t lib/spikes/s4_pane/s4_main.dart --dart-define=S4_START_MODE=desktop "--dart-define=S4_STATE_FILE=$stateFile"
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
Remove-Item $stateFile -ErrorAction SilentlyContinue
$exe = (Get-ChildItem build\windows\x64\runner\Profile\*.exe | Select-Object -First 1).FullName
$proc = Start-Process $exe -PassThru
Start-Sleep 8

''
'The pane is on the desktop. Now: Start > Power > Sleep. Wait 30 seconds, wake the PC and sign in.'
"Waiting up to $WaitMinutes minutes for the pane to log a wake-up..."
$woke = $false
$deadline = (Get-Date).AddMinutes($WaitMinutes)
while (-not $woke -and (Get-Date) -lt $deadline) {
  Start-Sleep 5
  $state = Get-PaneState
  $woke = [bool]($state.events | Where-Object { $_ -match 'woke up' })
}
if (-not $woke) { $proc.Kill(); throw "No wake-up logged within $WaitMinutes minutes." }
Start-Sleep 10   # let the desktop settle after sign-in

Send-ShowDesktop; Start-Sleep 3
$after = Get-PaneState
Send-ShowDesktop; Start-Sleep 2
"after sleep, Win+D: visible=$($after.visible) mode=$($after.mode)"

$result = [ordered]@{
  sawSleep = [bool]($after.events | Where-Object { $_ -match 'going to sleep' })
  sawWake = $woke
  visibleAfterSleepAndWinD = $after.visible
  modeAfter = $after.mode
  events = $after.events
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$result | ConvertTo-Json -Depth 4 | Out-File -Encoding utf8 (Join-Path $out "s4-win1-sleep-$stamp.json")
$result | ConvertTo-Json -Depth 4
'The pane stays open: draw on it to check it still takes touches, then close it.'
"WIN1 SLEEP DONE"
