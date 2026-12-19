# Builds LoudLinesSetup.exe (Phase 5 step 10): a release build of the Windows app against the hosted project,
# zipped with install.ps1 and uninstall.ps1 into one self-unpacking exe made by IExpress (part of Windows).
# Refuses to package a build with test hooks. Reads the public URL and publishable key from
# C:\dev\secrets\supabase-client.json (never printed). Output: installer\windows\out\LoudLinesSetup.exe (ignored by git).
# Usage: powershell -File installer\windows\build_installer.ps1
$ErrorActionPreference = 'Stop'
$env:PUB_CACHE = 'C:\dev\pub-cache'
Remove-Item Env:\LL_TEST_HOOKS -ErrorAction SilentlyContinue
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$out = Join-Path $PSScriptRoot 'out'
$stage = Join-Path $out 'stage'
$setup = Join-Path $out 'LoudLinesSetup.exe'

$keys = Get-Content 'C:\dev\secrets\supabase-client.json' -Raw | ConvertFrom-Json
Push-Location (Join-Path $repo 'apps\client')
try {
  & C:\dev\flutter\bin\flutter.bat build windows --release "--dart-define=LL_SUPABASE_URL=$($keys.SUPABASE_URL)" "--dart-define=LL_SUPABASE_KEY=$($keys.SUPABASE_PUBLISHABLE_KEY)"
  if ($LASTEXITCODE -ne 0) { throw "Build failed: $LASTEXITCODE" }
} finally { Pop-Location }
$release = Join-Path $repo 'apps\client\build\windows\x64\runner\Release'

# A test build presses Win+D and clicks the mouse on request: it must never reach anyone.
$bytes = [IO.File]::ReadAllBytes((Join-Path $release 'loudlines.exe'))
$text = [Text.Encoding]::ASCII.GetString($bytes)
if ($text.Contains('pressShowDesktop') -or $text.Contains('clickCenter')) { throw 'This build has test hooks (LL_TEST_HOOKS); not packaging it.' }

if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Force $stage | Out-Null
Compress-Archive -Path "$release\*" -DestinationPath (Join-Path $stage 'app.zip')
Copy-Item (Join-Path $PSScriptRoot 'install.ps1'), (Join-Path $PSScriptRoot 'uninstall.ps1') $stage

$sed = Join-Path $out 'setup.sed'
@"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=%InstallPrompt%
DisplayLicense=%DisplayLicense%
FinishMessage=%FinishMessage%
TargetName=%TargetName%
FriendlyName=%FriendlyName%
AppLaunched=%AppLaunched%
PostInstallCmd=%PostInstallCmd%
AdminQuietInstCmd=%AdminQuietInstCmd%
UserQuietInstCmd=%UserQuietInstCmd%
SourceFiles=SourceFiles
[Strings]
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$setup
FriendlyName=Loud Lines
AppLaunched=powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File install.ps1
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
FILE0="install.ps1"
FILE1="uninstall.ps1"
FILE2="app.zip"
[SourceFiles]
SourceFiles0=$stage\
[SourceFiles0]
%FILE0%=
%FILE1%=
%FILE2%=
"@ | Set-Content -Encoding ascii $sed
$p = Start-Process "$env:WINDIR\System32\iexpress.exe" -ArgumentList '/N', '/Q', $sed -PassThru -Wait
if (-not (Test-Path $setup)) { throw "IExpress made no setup file (exit $($p.ExitCode))" }
"SETUP BUILT $setup ($([int]((Get-Item $setup).Length / 1MB)) MB)"
