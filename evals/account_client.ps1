# Runs the app's AccountService tests (apps/client/test_local) against the local Supabase stack.
# Reads the local URLs and public key from `supabase status`, so nothing is stored in the repo.
# Usage: pwsh evals/account_client.ps1   (needs: supabase start --workdir .)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$cli = if ($env:SUPABASE_CLI) { $env:SUPABASE_CLI } else { 'C:\dev\tools\supabase\supabase.exe' }
$status = & $cli status -o json --workdir $repo | ConvertFrom-Json
if (-not $status.API_URL.StartsWith('http://127.0.0.1')) { throw "local stack only, got $($status.API_URL)" }
$env:LL_SUPABASE_URL = $status.API_URL
$env:LL_SUPABASE_KEY = $status.PUBLISHABLE_KEY
$env:LL_MAILPIT_URL = $status.MAILPIT_URL
Push-Location (Join-Path $repo 'apps/client')
try { flutter test test_local; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } } finally { Pop-Location }
