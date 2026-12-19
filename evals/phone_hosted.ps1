# Builds the app for Ben's phone against the hosted project, with Google sign-in, and installs it.
# Reads the public URL and publishable key from C:\dev\secrets\supabase-client.json (never printed).
# Run from the terminal panel (Gradle fails inside the agent sandbox). Usage: evals\phone_hosted.ps1 [-Serial X]
param([string]$Serial = '')
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'; $env:GRADLE_USER_HOME = 'C:\dev\gradle'
$env:ANDROID_HOME = 'C:\dev\android-sdk'; $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$adb = 'C:\dev\android-sdk\platform-tools\adb.exe'
$repo = Split-Path $PSScriptRoot -Parent
# The Google web client id is an id, not a secret (docs/setup/google-sign-in.md).
$googleWeb = '944033704149-6epmu24r12l7vugb0ahg4at585oabp22.apps.googleusercontent.com'
$keys = Get-Content 'C:\dev\secrets\supabase-client.json' -Raw | ConvertFrom-Json

Set-Location (Join-Path $repo 'apps\client')
flutter build apk --profile `
  "--dart-define=LL_SUPABASE_URL=$($keys.SUPABASE_URL)" `
  "--dart-define=LL_SUPABASE_KEY=$($keys.SUPABASE_PUBLISHABLE_KEY)" `
  "--dart-define=LL_GOOGLE_WEB_CLIENT_ID=$googleWeb"
if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }

# Install on the first real phone (not an emulator) when no serial is given.
if (-not $Serial) {
  $Serial = (& $adb devices | Select-String '^(\S+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value } |
    Where-Object { $_ -notlike 'emulator-*' } | Select-Object -First 1)
}
if (-not $Serial) { throw 'Built, but no phone is connected. Connect it and run again.' }
"Device: $Serial"
& $adb -s $Serial install -r build\app\outputs\flutter-apk\app-profile.apk
& $adb -s $Serial shell am start -n com.benshirom.loudlines/.MainActivity
"PHONE HOSTED DONE"
