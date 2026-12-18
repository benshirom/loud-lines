# Runs the end-to-end sign-in test (apps/client/integration_test) on the Windows desktop build,
# against the local Supabase stack. Reads the local URLs and public key from `supabase status`.
# Usage: pwsh evals/sign_in_app.ps1   (needs: supabase start --workdir .)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$cli = if ($env:SUPABASE_CLI) { $env:SUPABASE_CLI } else { 'C:\dev\tools\supabase\supabase.exe' }
$status = & $cli status -o json --workdir $repo | ConvertFrom-Json
if (-not $status.API_URL.StartsWith('http://127.0.0.1')) { throw "local stack only, got $($status.API_URL)" }
Push-Location (Join-Path $repo 'apps/client')
try {
  flutter test integration_test/sign_in_test.dart -d windows `
    "--dart-define=LL_SUPABASE_URL=$($status.API_URL)" `
    "--dart-define=LL_SUPABASE_KEY=$($status.PUBLISHABLE_KEY)" `
    "--dart-define=LL_MAILPIT_URL=$($status.MAILPIT_URL)"
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally { Pop-Location }
