# Eval PERF-1 (spike S1) on Windows: builds the S1 drawing spike in profile mode,
# runs its benchmark on this PC, and saves the S1RESULT line to docs/evidence/phase-1/.
# Usage: evals\perf1_s1_windows.ps1 [-Runs N]. Do not touch the window while it runs.
param(
  [int]$Strokes = 2000,
  [int]$Runs = 1
)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-1'
New-Item -ItemType Directory -Force $out | Out-Null
$resultFile = 'C:\dev\tools\s1-windows-result.txt'

Set-Location (Join-Path $repo 'apps\client')
flutter build windows --profile -t lib/spikes/s1_drawing/s1_main.dart --dart-define=S1_AUTORUN=true --dart-define=S1_STROKES=$Strokes --dart-define=S1_OUT=$resultFile
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
$exe = Get-ChildItem build\windows\x64\runner\Profile\*.exe | Select-Object -First 1

for ($run = 1; $run -le $Runs; $run++) {
  "Run $run of $Runs"
  Remove-Item $resultFile -ErrorAction SilentlyContinue
  # The app writes the result file and exits by itself; stop it after 120 s otherwise.
  $proc = Start-Process $exe.FullName -PassThru
  if (-not $proc.WaitForExit(120000)) { $proc.Kill(); throw 'No result within 120 s.' }
  if (-not (Test-Path $resultFile)) { throw 'App exited without a result file.' }
  $line = Get-Content $resultFile -Raw
  if ($line -match '^S1FAIL') { throw "Benchmark failed: $line" }
  $json = ($line -split 'S1RESULT ', 2)[1]
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $json | Out-File -Encoding utf8 (Join-Path $out "s1-windows-$stamp.json")
  "S1RESULT $json"
}
"PERF1 WINDOWS DONE"
