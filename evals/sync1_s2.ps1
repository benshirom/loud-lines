# Evals SYNC-1 and COST-1 (spike S2): one device draws, the other watches, over Supabase Realtime.
# Builds both apps with one fresh channel, starts the drawer, then the watcher 15 s later,
# and saves both result lines to docs/evidence/phase-1/. Run from the terminal panel.
# Usage: evals\sync1_s2.ps1 [-Serial X] [-Direction WindowsDraws|PhoneDraws] [-DrawSeconds 60] [-Record]
param(
  [string]$Serial = 'R5CY52PQS0A',
  [ValidateSet('WindowsDraws', 'PhoneDraws')][string]$Direction = 'WindowsDraws',
  [int]$DrawSeconds = 60,
  # Also record the phone screen (up to 170 s) into docs/evidence/phase-1/.
  [switch]$Record
)
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'; $env:GRADLE_USER_HOME = 'C:\dev\gradle'
$env:ANDROID_HOME = 'C:\dev\android-sdk'; $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$adb = 'C:\dev\android-sdk\platform-tools\adb.exe'
$keys = 'C:\dev\secrets\supabase-client.json'   # public client key only; file is outside the repo
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'docs\evidence\phase-1'
$winOut = 'C:\dev\tools\s2-windows-result.txt'
New-Item -ItemType Directory -Force $out | Out-Null
if (-not (Test-Path $keys)) { throw "Missing $keys" }

& $adb -s $Serial shell input keyevent KEYCODE_WAKEUP
if ((& $adb -s $Serial shell dumpsys window) -match 'isKeyguardShowing=true') {
  throw 'The phone is locked. Unlock it, keep the screen on, and run again.'
}

$channel = 's2-' + [guid]::NewGuid().ToString('N').Substring(0, 10)
$winRole = if ($Direction -eq 'WindowsDraws') { 'drawer' } else { 'watcher' }
$phoneRole = if ($Direction -eq 'WindowsDraws') { 'watcher' } else { 'drawer' }
"Channel $channel | Windows: $winRole | Phone ($Serial): $phoneRole"

Set-Location (Join-Path $repo 'apps\client')
$common = @('-t', 'lib/spikes/s2_sync/s2_main.dart', "--dart-define-from-file=$keys",
  "--dart-define=S2_CHANNEL=$channel", "--dart-define=S2_DRAW_SECONDS=$DrawSeconds")
flutter build windows --profile @common "--dart-define=S2_ROLE=$winRole" "--dart-define=S2_OUT=$winOut"
if ($LASTEXITCODE -ne 0) { throw "Windows build failed: $LASTEXITCODE" }
flutter build apk --profile @common "--dart-define=S2_ROLE=$phoneRole"
if ($LASTEXITCODE -ne 0) { throw "Android build failed: $LASTEXITCODE" }
& $adb -s $Serial install -r build\app\outputs\flutter-apk\app-profile.apk
& $adb -s $Serial logcat -c
& $adb -s $Serial shell am force-stop com.benshirom.loudlines
Remove-Item $winOut -ErrorAction SilentlyContinue
$exe = (Get-ChildItem build\windows\x64\runner\Profile\*.exe | Select-Object -First 1).FullName

function Start-Phone {
  & $adb -s $Serial shell am start -n com.benshirom.loudlines/.MainActivity | Out-Null
  if ($Record) {
    # screenrecord runs on the phone and stops by itself at the time limit.
    $script:recorder = Start-Process $adb -PassThru -WindowStyle Hidden `
      -ArgumentList @('-s', $Serial, 'shell', 'screenrecord', '--time-limit', '170', '/sdcard/s2.mp4')
  }
}

# Drawer first, so it can draw alone (COST-1) before the watcher joins.
if ($winRole -eq 'drawer') { $proc = Start-Process $exe -PassThru; Start-Sleep 15; Start-Phone }
else { Start-Phone; Start-Sleep 15; $proc = Start-Process $exe -PassThru }

# Wait for both lines: the drawer ends after about DrawSeconds + 30 s, the watcher after 150 s.
$phoneLine = $null
for ($i = 0; $i -lt 120; $i++) {
  Start-Sleep 2
  if (-not $phoneLine) {
    $phoneLine = & $adb -s $Serial logcat -d -s flutter | Select-String 'S2RESULT|S2WATCH|S2FAIL' | Select-Object -Last 1
  }
  if ($phoneLine -and $proc.HasExited) { break }
}
if (-not $proc.HasExited) { $proc.Kill() }
$winLine = if (Test-Path $winOut) { Get-Content $winOut -Raw } else { $null }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$phoneText = if ($phoneLine) { ($phoneLine.ToString() -split 'I flutter\s*:\s*', 2)[-1] } else { 'NO PHONE RESULT' }
$winText = if ($winLine) { $winLine.Trim() } else { 'NO WINDOWS RESULT' }
"windows: $winText`nphone: $phoneText" | Out-File -Encoding utf8 (Join-Path $out "s2-$Direction-$stamp.txt")
"WINDOWS $winText"
"PHONE   $phoneText"
if ($Record) {
  if (-not $recorder.HasExited) { $recorder.WaitForExit(200000) | Out-Null }
  Start-Sleep 2
  & $adb -s $Serial pull /sdcard/s2.mp4 (Join-Path $out "s2-$Direction-$stamp.mp4") | Out-Null
  "recording: s2-$Direction-$stamp.mp4"
}
"SYNC1 DONE"
