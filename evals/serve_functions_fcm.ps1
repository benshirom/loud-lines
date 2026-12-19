# Serves the Edge Functions on the local stack with the REAL Firebase key, so pushes reach real phones
# (Phase 5 phone checks). The key is read from C:\dev\secrets\firebase-admin.json and never printed; its env file
# lives in the temp folder only until the function runtime has read it.
# Run from the terminal panel; stop with Ctrl+C. Usage: evals\serve_functions_fcm.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$supabase = 'C:\dev\tools\supabase\supabase.exe'
$account = Get-Content 'C:\dev\secrets\firebase-admin.json' -Raw | ConvertFrom-Json | ConvertTo-Json -Compress -Depth 5
$envFile = Join-Path ([IO.Path]::GetTempPath()) ("ll-fcm-" + [guid]::NewGuid().ToString('N') + '.env')
try {
  Set-Content -Path $envFile -Encoding ascii -Value @(
    "FCM_SERVICE_ACCOUNT=$account",
    # Signed image URLs on the address the phone reaches through adb reverse.
    'PUBLIC_SUPABASE_URL=http://127.0.0.1:54321'
  )
  $serve = Start-Process -FilePath $supabase -ArgumentList @('functions', 'serve', '--workdir', $repo, '--env-file', $envFile) -NoNewWindow -PassThru
  Start-Sleep -Seconds 20
  Remove-Item $envFile -ErrorAction SilentlyContinue
  'FUNCTIONS SERVING WITH REAL FCM (Ctrl+C to stop)'
  $serve.WaitForExit()
} finally {
  Remove-Item $envFile -ErrorAction SilentlyContinue
}
