# Shows (and with -Push applies) the hosted auth email settings: Resend SMTP and the code-only templates
# (docs/setup/email-resend.md). Reads the key from C:\dev\secrets\resend-smtp-key.txt into RESEND_SMTP_KEY for this
# process only; never prints it. Without -Push nothing changes on the hosted project.
# Usage: powershell -File evals\email_smtp.ps1 [-Push]
param([switch]$Push)
$ErrorActionPreference = 'Stop'
$keyFile = 'C:\dev\secrets\resend-smtp-key.txt'
if (-not (Test-Path $keyFile)) { throw "No key yet: $keyFile (docs/setup/email-resend.md)" }
$env:RESEND_SMTP_KEY = (Get-Content -Raw $keyFile).Trim()
if (-not $env:RESEND_SMTP_KEY.StartsWith('re_')) { throw 'The file does not look like a Resend key (re_...).' }
$supabase = 'C:\dev\tools\supabase\supabase.exe'
$workdir = Join-Path $PSScriptRoot '..\supabase\hosted'
# The CLI writes progress to stderr; Windows PowerShell would treat that as an error.
$ErrorActionPreference = 'Continue'
try {
  if ($Push) {
    & $supabase config push --yes --workdir $workdir --remote=lryqzlblhmaixhgjjmyd 2>&1 | ForEach-Object { $_ -replace 're_[A-Za-z0-9_]+', 're_***' }
  } else {
    & $supabase config diff --workdir $workdir --remote=lryqzlblhmaixhgjjmyd 2>&1 | ForEach-Object { $_ -replace 're_[A-Za-z0-9_]+', 're_***' }
  }
} finally {
  Remove-Item Env:\RESEND_SMTP_KEY
}
