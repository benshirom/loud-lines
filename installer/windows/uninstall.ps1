# Removes Loud Lines for the current Windows user (Phase 5 step 10): quits the running pane, turns off
# "start with Windows", deletes the Start menu shortcut, the uninstall entry and the app folder.
# Keeps the pane's saved place (%LOCALAPPDATA%\LoudLines) and the signed-in session, so a reinstall feels the same.
# Run from Windows "Installed apps", or by evals/win_installer_check.ps1.
$ErrorActionPreference = 'Stop'

$name = 'Loud Lines'
$target = Join-Path $env:LOCALAPPDATA 'Programs\Loud Lines'
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\LoudLines'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Loud Lines.lnk'

Add-Type -Namespace LL -Name Win -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
'@
$window = [LL.Win]::FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', $name)
if ($window -ne [IntPtr]::Zero) {
  [void][LL.Win]::PostMessage($window, 0x0111, [IntPtr]0x4C06, [IntPtr]::Zero)  # tray menu Quit
  for ($i = 0; $i -lt 40 -and (Get-Process loudlines -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 250 }
}

Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name LoudLines -ErrorAction SilentlyContinue
Remove-Item $shortcut -ErrorAction SilentlyContinue
Remove-Item -Recurse -Force $uninstallKey -ErrorAction SilentlyContinue
# This script lives in the folder it deletes: PowerShell has read it already, so removing the folder is safe.
if (Test-Path $target) { Remove-Item -Recurse -Force $target }
"UNINSTALLED"
