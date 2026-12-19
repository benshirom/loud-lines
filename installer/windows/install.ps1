# Installs Loud Lines for the current Windows user only (no admin rights): app files, a Start menu shortcut and an
# entry in Windows "Installed apps" with an uninstaller (Phase 5 step 10). Run by LoudLinesSetup.exe (IExpress)
# from its unpack folder, next to app.zip and uninstall.ps1. Owns the install folder and the uninstall entry.
param([string]$Source = $PSScriptRoot, [switch]$NoStart)
$ErrorActionPreference = 'Stop'

$name = 'Loud Lines'
$target = Join-Path $env:LOCALAPPDATA 'Programs\Loud Lines'
$exe = Join-Path $target 'loudlines.exe'
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\LoudLines'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Loud Lines.lnk'

# A running pane would lock its files: ask it to quit through its tray menu command (tray_icon.h kQuit).
Add-Type -Namespace LL -Name Win -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
'@
$window = [LL.Win]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', $name)
if ($window -ne [IntPtr]::Zero) {
  [void][LL.Win]::PostMessage($window, 0x0111, [IntPtr]0x4C06, [IntPtr]::Zero)
  for ($i = 0; $i -lt 40 -and (Get-Process loudlines -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 250 }
}

# Unpack next to the old version, then swap, so a failed unpack leaves the old app working.
$staging = "$target.new"
if (Test-Path $staging) { Remove-Item -Recurse -Force $staging }
Expand-Archive -Path (Join-Path $Source 'app.zip') -DestinationPath $staging
Copy-Item (Join-Path $Source 'uninstall.ps1') $staging
# Rename the old version first: if a file is still locked this fails before anything is deleted.
$old = "$target.old"
if (Test-Path $old) { Remove-Item -Recurse -Force $old }
if (Test-Path $target) { Move-Item $target $old }
Move-Item $staging $target
if (Test-Path $old) { Remove-Item -Recurse -Force $old -ErrorAction SilentlyContinue }

$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut($shortcut)
$link.TargetPath = $exe
$link.WorkingDirectory = $target
$link.IconLocation = "$exe,0"
$link.Save()

$version = (Get-Item $exe).VersionInfo.ProductVersion
$sizeKb = [int]((Get-ChildItem -Recurse -File $target | Measure-Object Length -Sum).Sum / 1KB)
New-Item -Path $uninstallKey -Force | Out-Null
$values = @{
  DisplayName = $name; DisplayVersion = "$version"; Publisher = $name; DisplayIcon = "$exe,0"
  InstallLocation = $target
  UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$target\uninstall.ps1`""
}
foreach ($k in $values.Keys) { New-ItemProperty -Path $uninstallKey -Name $k -Value $values[$k] -PropertyType String -Force | Out-Null }
foreach ($k in 'NoModify', 'NoRepair') { New-ItemProperty -Path $uninstallKey -Name $k -Value 1 -PropertyType DWord -Force | Out-Null }
New-ItemProperty -Path $uninstallKey -Name EstimatedSize -Value $sizeKb -PropertyType DWord -Force | Out-Null

if (-not $NoStart) { Start-Process $exe }
"INSTALLED $target"
