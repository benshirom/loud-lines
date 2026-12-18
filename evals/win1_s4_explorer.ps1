# Eval WIN-1, Explorer part (spike S4): starts the pane in desktop mode, restarts Explorer,
# and checks the pane is still on the desktop after Win+D. Saves the result to docs/evidence/phase-1/.
# Restarting Explorer closes open File Explorer windows and hides the taskbar for a few seconds.
# Usage: evals\win1_s4_explorer.ps1
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-1'
$stateFile = 'C:\dev\tools\s4-state.json'

# Win+D from a script, the same keys a person presses.
Add-Type -Namespace LoudLines -Name Keys -MemberDefinition @'
[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, System.UIntPtr extra);
'@
function Send-ShowDesktop {
  [LoudLines.Keys]::keybd_event(0x5B, 0, 0, [UIntPtr]::Zero)      # left Windows key down
  [LoudLines.Keys]::keybd_event(0x44, 0, 0, [UIntPtr]::Zero)      # D down
  [LoudLines.Keys]::keybd_event(0x44, 0, 2, [UIntPtr]::Zero)      # D up
  [LoudLines.Keys]::keybd_event(0x5B, 0, 2, [UIntPtr]::Zero)      # Windows key up
}
function Get-PaneState { Start-Sleep 3; Get-Content $stateFile -Raw | ConvertFrom-Json }
function Test-AfterShowDesktop {
  Send-ShowDesktop; Start-Sleep 2
  $state = Get-PaneState
  Send-ShowDesktop; Start-Sleep 2
  return $state
}

Set-Location (Join-Path $repo 'apps\client')
flutter build windows --profile -t lib/spikes/s4_pane/s4_main.dart --dart-define=S4_START_MODE=desktop "--dart-define=S4_STATE_FILE=$stateFile"
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
Remove-Item $stateFile -ErrorAction SilentlyContinue
$exe = (Get-ChildItem build\windows\x64\runner\Profile\*.exe | Select-Object -First 1).FullName
$proc = Start-Process $exe -PassThru
Start-Sleep 8

$before = Test-AfterShowDesktop
"before restart: visible=$($before.visible) mode=$($before.mode)"

Stop-Process -Name explorer -Force
# Windows usually starts Explorer again by itself; start it if it did not.
for ($i = 0; $i -lt 15 -and -not (Get-Process explorer -ErrorAction SilentlyContinue); $i++) { Start-Sleep 1 }
if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
Start-Sleep 10

$after = Test-AfterShowDesktop
"after restart:  visible=$($after.visible) mode=$($after.mode)"
$proc.Kill()

$result = [ordered]@{
  visibleBefore = $before.visible
  visibleAfterExplorerRestart = $after.visible
  sawExplorerRestart = [bool]($after.events | Where-Object { $_ -match 'explorer restarted' })
  events = $after.events
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$result | ConvertTo-Json -Depth 4 | Out-File -Encoding utf8 (Join-Path $out "s4-win1-explorer-$stamp.json")
$result | ConvertTo-Json -Depth 4
"WIN1 EXPLORER DONE"
