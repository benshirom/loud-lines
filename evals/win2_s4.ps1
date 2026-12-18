# Eval WIN-2 (spike S4): builds the pane spike, runs its automatic Win+D test on this PC,
# and saves the S4RESULT line to docs/evidence/phase-1/. The test presses Win+D many times
# and clicks the pane, so do not use the PC while it runs (about 90 s).
# Usage: evals\win2_s4.ps1 [-Rounds 5]
param([int]$Rounds = 5)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-1'
$resultFile = 'C:\dev\tools\s4-result.txt'
New-Item -ItemType Directory -Force $out | Out-Null

Set-Location (Join-Path $repo 'apps\client')
flutter build windows --profile -t lib/spikes/s4_pane/s4_main.dart --dart-define=S4_AUTORUN=true "--dart-define=S4_OUT=$resultFile" "--dart-define=S4_ROUNDS=$Rounds"
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
Remove-Item $resultFile -ErrorAction SilentlyContinue
$exe = (Get-ChildItem build\windows\x64\runner\Profile\*.exe | Select-Object -First 1).FullName
$proc = Start-Process $exe -PassThru
if (-not $proc.WaitForExit(300000)) { $proc.Kill(); throw 'No result within 300 s.' }
if (-not (Test-Path $resultFile)) { throw 'App exited without a result file.' }
$line = (Get-Content $resultFile -Raw).Trim()
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
($line -split 'S4RESULT ', 2)[1] | Out-File -Encoding utf8 (Join-Path $out "s4-win2-$stamp.json")
$line
"WIN2 DONE"
