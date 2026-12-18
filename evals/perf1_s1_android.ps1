# Eval PERF-1 (spike S1): builds the S1 drawing spike in profile mode, runs its
# benchmark on a connected Android device, and saves the S1RESULT line.
# Run from the terminal panel (Gradle fails inside the agent sandbox). Usage: evals\perf1_s1_android.ps1 [-Serial X] [-Runs N]
param(
  [string]$Serial = '',
  [int]$Strokes = 2000,
  [int]$Runs = 1
)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'; $env:GRADLE_USER_HOME = 'C:\dev\gradle'
$env:ANDROID_HOME = 'C:\dev\android-sdk'; $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$adb = 'C:\dev\android-sdk\platform-tools\adb.exe'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-1'
New-Item -ItemType Directory -Force $out | Out-Null

# Pick the first real device (not an emulator) when no serial is given.
if (-not $Serial) {
  $Serial = (& $adb devices | Select-String '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value } |
    Where-Object { $_ -notlike 'emulator-*' } | Select-Object -First 1)
}
if (-not $Serial) { throw 'No Android device found.' }
"Device: $Serial"

# A locked or sleeping screen draws no frames, so the run would hang. Stop early.
& $adb -s $Serial shell input keyevent KEYCODE_WAKEUP
Start-Sleep 1
if ((& $adb -s $Serial shell dumpsys window) -match 'isKeyguardShowing=true') {
  throw 'The phone is locked. Unlock it, keep the screen on, and run again.'
}

Set-Location (Join-Path $repo 'apps\client')
flutter build apk --profile -t lib/spikes/s1_drawing/s1_main.dart --dart-define=S1_AUTORUN=true --dart-define=S1_STROKES=$Strokes
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }

& $adb -s $Serial install -r build\app\outputs\flutter-apk\app-profile.apk

for ($run = 1; $run -le $Runs; $run++) {
  "Run $run of $Runs"
  & $adb -s $Serial logcat -c
  & $adb -s $Serial shell am force-stop com.benshirom.loudlines
  & $adb -s $Serial shell am start -n com.benshirom.loudlines/.MainActivity

  # The benchmark takes about 30 s. Wait up to 120 s for the result line.
  $line = $null
  for ($i = 0; $i -lt 60 -and -not $line; $i++) {
    Start-Sleep 2
    $line = & $adb -s $Serial logcat -d -s flutter | Select-String 'S1RESULT|S1FAIL' | Select-Object -Last 1
  }
  if ($line -and $line.ToString() -match 'S1FAIL') { throw "Benchmark failed: $line" }
  if (-not $line) { throw 'No S1RESULT within 120 s.' }
  $json = ($line.ToString() -split 'S1RESULT ', 2)[1]
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $json | Out-File -Encoding utf8 (Join-Path $out "s1-android-$stamp.json")
  & $adb -s $Serial shell screencap -p /sdcard/s1.png
  & $adb -s $Serial pull /sdcard/s1.png (Join-Path $out "s1-android-$stamp.png") | Out-Null
  "S1RESULT $json"
}
"PERF1 DONE"
