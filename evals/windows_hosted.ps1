# Runs the Windows app against the hosted project (profile mode), for Ben's hand checks such as
# shared drawing with his phone. Reads the public URL and publishable key from
# C:\dev\secrets\supabase-client.json (never printed). Run from the terminal panel.
# Usage: evals\windows_hosted.ps1
$ErrorActionPreference = 'Stop'
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$env:PUB_CACHE = 'C:\dev\pub-cache'
$repo = Split-Path $PSScriptRoot -Parent
$keys = Get-Content 'C:\dev\secrets\supabase-client.json' -Raw | ConvertFrom-Json
Set-Location (Join-Path $repo 'apps\client')
flutter run -d windows --profile `
  "--dart-define=LL_SUPABASE_URL=$($keys.SUPABASE_URL)" `
  "--dart-define=LL_SUPABASE_KEY=$($keys.SUPABASE_PUBLISHABLE_KEY)"
