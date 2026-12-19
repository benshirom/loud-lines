# Evals PERF-1, PERF-3 and PERF-2 on a connected Android phone (decision 0014).
# PERF-1/3: builds the board benchmark (lib/perf/board_perf_main.dart) in profile mode and saves its
# PERFRESULT line. PERF-2: builds the app in profile mode and times 3 cold starts with "am start -W".
# Run from the terminal panel (Gradle fails inside the agent sandbox).
# Usage: evals\perf_board_android.ps1 [-Serial X] [-SkipBench] [-SkipStart]
param(
  [string]$Serial = '',
  [int]$Strokes = 2000,
  [switch]$SkipBench,
  [switch]$SkipStart
)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'; $env:GRADLE_USER_HOME = 'C:\dev\gradle'
$env:ANDROID_HOME = 'C:\dev\android-sdk'; $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$adb = 'C:\dev\android-sdk\platform-tools\adb.exe'
$app = 'com.benshirom.loudlines'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-4'
New-Item -ItemType Directory -Force $out | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

# Pick the first real device (not an emulator) when no serial is given.
if (-not $Serial) {
  $Serial = (& $adb devices | Select-String '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value } |
    Where-Object { $_ -notlike 'emulator-*' } | Select-Object -First 1)
}
if (-not $Serial) { throw 'No Android device found.' }
"Device: $Serial"

# A locked or sleeping screen draws no frames, so the run would hang. Stop early.
function Assert-Awake {
  & $adb -s $Serial shell input keyevent KEYCODE_WAKEUP
  Start-Sleep 1
  if ((& $adb -s $Serial shell dumpsys window) -match 'isKeyguardShowing=true') {
    throw 'The phone is locked. Unlock it, keep the screen on, and run again.'
  }
}

Set-Location (Join-Path $repo 'apps\client')

if (-not $SkipBench) {
  Assert-Awake
  flutter build apk --profile -t lib/perf/board_perf_main.dart --dart-define=PERF_STROKES=$Strokes
  if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
  & $adb -s $Serial install -r build\app\outputs\flutter-apk\app-profile.apk
  & $adb -s $Serial logcat -c
  & $adb -s $Serial shell am force-stop $app
  & $adb -s $Serial shell am start -n "$app/.MainActivity"
  # The run takes about 30 s. Wait up to 150 s for the result line.
  $line = $null
  for ($i = 0; $i -lt 75 -and -not $line; $i++) {
    Start-Sleep 2
    $line = & $adb -s $Serial logcat -d -s flutter | Select-String 'PERFRESULT|PERFFAIL' | Select-Object -Last 1
  }
  if (-not $line) { throw 'No PERFRESULT within 150 s.' }
  if ($line.ToString() -match 'PERFFAIL') { throw "Benchmark failed: $line" }
  # The app prints the result in numbered PERFPART lines (Android cuts long log lines).
  $parts = & $adb -s $Serial logcat -d -s flutter | Select-String 'PERFPART (\d+)/(\d+) (.*)$' |
    ForEach-Object { $_.Matches[0] } | Sort-Object { [int]$_.Groups[1].Value }
  $whole = -join ($parts | ForEach-Object { $_.Groups[3].Value })
  $json = ($whole -split 'PERFRESULT ', 2)[1]
  $null = $json | ConvertFrom-Json   # stops here if the parts did not join into valid JSON
  $json | Out-File -Encoding utf8 (Join-Path $out "perf-board-android-$stamp.json")
  & $adb -s $Serial shell screencap -p /sdcard/perf.png
  & $adb -s $Serial pull /sdcard/perf.png (Join-Path $out "perf-board-android-$stamp.png") | Out-Null
  "PERFRESULT $json"
}

if (-not $SkipStart) {
  Assert-Awake
  # The app as people get it (demo mode: no server settings in this build).
  flutter build apk --profile
  if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
  & $adb -s $Serial install -r build\app\outputs\flutter-apk\app-profile.apk
  # One warm-up start, so the first measured start is not the first start after install.
  & $adb -s $Serial shell am force-stop $app
  & $adb -s $Serial shell am start -W -n "$app/.MainActivity" | Out-Null
  Start-Sleep 3
  $times = @()
  for ($run = 1; $run -le 3; $run++) {
    & $adb -s $Serial shell am force-stop $app
    Start-Sleep 3
    # FlutterActivity holds the first Android draw until Flutter's first frame, so TotalTime is
    # the time from launch to the first painted board.
    $report = (& $adb -s $Serial shell am start -W -n "$app/.MainActivity") -join ' '
    if ($report -notmatch 'LaunchState:\s*COLD') { throw "Not a cold start: $report" }
    if ($report -notmatch 'TotalTime:\s*(\d+)') { throw "No TotalTime in: $report" }
    $total = $Matches[1]
    "Cold start $run : $total ms"
    $times += [int]$total
    Start-Sleep 3
  }
  $sorted = $times | Sort-Object
  $result = [ordered]@{ coldStartMs = $times; medianMs = $sorted[1]; passesPerf2 = ($sorted[1] -lt 2500) }
  $text = $result | ConvertTo-Json -Compress
  $text | Out-File -Encoding utf8 (Join-Path $out "perf2-android-$stamp.json")
  "PERF2 $text"
}
"PERF BOARD DONE"
