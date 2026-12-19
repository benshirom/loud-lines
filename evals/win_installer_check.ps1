# Eval WIN-SETUP (Phase 5 step 10): installs LoudLinesSetup.exe for this Windows user, installs it again over the
# running app (an update), then uninstalls it the way Windows "Installed apps" does, checking each result.
# Leaves Loud Lines uninstalled; keeps the pane's saved place. Run from the terminal panel (not inside an app
# sandbox), with no Loud Lines running. Build first: installer\windows\build_installer.ps1
# Usage: powershell -File evals/win_installer_check.ps1
param([string]$Setup = "$PSScriptRoot\..\installer\windows\out\LoudLinesSetup.exe")
$ErrorActionPreference = 'Stop'
Add-Type -Namespace LL -Name W -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
'@

$target = Join-Path $env:LOCALAPPDATA 'Programs\Loud Lines'
$exe = Join-Path $target 'loudlines.exe'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Loud Lines.lnk'
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\LoudLines'
$settings = Join-Path $env:LOCALAPPDATA 'LoudLines\pane.txt'
$checks = [ordered]@{}

function Wait-Pane {
  for ($i = 0; $i -lt 60; $i++) {
    if ([LL.W]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Loud Lines') -ne [IntPtr]::Zero) { return $true }
    Start-Sleep -Milliseconds 500
  }
  return $false
}
function Run-Setup {
  $p = Start-Process (Resolve-Path $Setup).Path -PassThru
  return $p.WaitForExit(180000) -and $p.ExitCode -eq 0
}

if (Get-Process loudlines -ErrorAction SilentlyContinue) { throw 'close Loud Lines first' }
if (Test-Path $target) { throw "Loud Lines is already installed at $target; uninstall it first" }

$checks['setup finishes (exit 0)'] = Run-Setup
$checks['app files in the user folder'] = Test-Path $exe
$link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
$checks['Start menu shortcut to the app'] = (Test-Path $shortcut) -and ($link.TargetPath -eq $exe)
$entry = Get-ItemProperty $key -ErrorAction SilentlyContinue
$checks['listed in Installed apps'] = ($entry.DisplayName -eq 'Loud Lines') -and ($entry.UninstallString -like '*uninstall.ps1*')
$checks['app starts after install'] = Wait-Pane
Start-Sleep -Seconds 3
$settingsBefore = if (Test-Path $settings) { Get-Content -Raw $settings } else { $null }

$checks['update over the running app finishes'] = Run-Setup
$checks['app runs again after the update'] = Wait-Pane
Start-Sleep -Seconds 2
$checks['one app after the update'] = (@(Get-Process loudlines -ErrorAction SilentlyContinue).Count -eq 1)

$p = Start-Process cmd.exe -ArgumentList '/c', $entry.UninstallString -PassThru -WindowStyle Hidden
$checks['uninstall finishes'] = $p.WaitForExit(120000)
Start-Sleep -Seconds 1
$checks['app stopped'] = -not (Get-Process loudlines -ErrorAction SilentlyContinue)
$checks['app folder removed'] = -not (Test-Path $target)
$checks['shortcut removed'] = -not (Test-Path $shortcut)
$checks['Installed apps entry removed'] = -not (Test-Path $key)
$checks['start with Windows off'] = $null -eq (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name LoudLines -ErrorAction SilentlyContinue)
$checks['saved place kept'] = ($null -eq $settingsBefore) -or (Test-Path $settings)

$failed = @($checks.GetEnumerator() | Where-Object { -not $_.Value } | ForEach-Object { $_.Key })
$out = Join-Path $PSScriptRoot '..\docs\evidence\phase-5'
New-Item -ItemType Directory -Force $out | Out-Null
$file = Join-Path $out ("win-setup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
[ordered]@{ setupMB = [math]::Round((Get-Item $Setup).Length / 1MB, 1); checks = $checks; failed = $failed } | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 $file
$checks | Format-Table -AutoSize | Out-String | Write-Output
if ($failed.Count -eq 0) { "WIN-SETUP PASS ($file)" } else { "WIN-SETUP FAIL: $($failed -join '; ')"; exit 1 }
