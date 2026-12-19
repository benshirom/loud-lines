# Builds the debug app for Ben's phone against the LOCAL Supabase stack, installs it, and connects the phone's
# 127.0.0.1:54321 to this PC with "adb reverse" (Phase 5 widget checks; nothing on the hosted project changes).
# Run from the terminal panel (Gradle fails inside the agent sandbox). Usage: evals\phone_local.ps1 [-Serial X]
param([string]$Serial = '')
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'; $env:GRADLE_USER_HOME = 'C:\dev\gradle'
$env:ANDROID_HOME = 'C:\dev\android-sdk'; $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$adb = 'C:\dev\android-sdk\platform-tools\adb.exe'
$repo = Split-Path $PSScriptRoot -Parent

# The local stack's public key (a local demo key, not a secret).
$status = & 'C:\dev\tools\supabase\supabase.exe' status -o json --workdir $repo | ConvertFrom-Json
if ($status.API_URL -notmatch '^http://127\.0\.0\.1:54321') { throw "local stack not running at 54321: $($status.API_URL)" }

Set-Location (Join-Path $repo 'apps\client')
flutter build apk --debug `
  "--dart-define=LL_SUPABASE_URL=http://127.0.0.1:54321" `
  "--dart-define=LL_SUPABASE_KEY=$($status.PUBLISHABLE_KEY)"
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }

if (-not $Serial) {
  $Serial = (& $adb devices | Select-String '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value } |
    Where-Object { $_ -notlike 'emulator-*' } | Select-Object -First 1)
}
if (-not $Serial) { throw 'Built, but no phone is connected.' }
"Device: $Serial"
& $adb -s $Serial reverse tcp:54321 tcp:54321
& $adb -s $Serial install -r build\app\outputs\flutter-apk\app-debug.apk
& $adb -s $Serial shell am start -n com.benshirom.loudlines/.MainActivity
"PHONE LOCAL DONE"
