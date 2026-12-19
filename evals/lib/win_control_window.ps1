# A plain Windows window with a title bar, used as the control in evals/win2_pane.ps1: it counts how many times it
# was minimized (Win+D hides it), so the eval knows the Win+D presses really happened. Half a second after each
# hide it shows itself again without taking focus, so the next press is counted too.
# Writes the count to -Out every half second. Closed by the eval.
param([Parameter(Mandatory)][string]$Out)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -Namespace LL -Name Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);'
$form = New-Object System.Windows.Forms.Form
$form.Text = 'LL WIN-2 control'
$form.Width = 320; $form.Height = 200
$form.StartPosition = 'Manual'; $form.Left = 40; $form.Top = 40
$script:minimized = 0
$script:wasMin = $false
$script:minTicks = 0
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 100
$timer.Add_Tick({
  $isMin = $form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized
  if ($isMin -and -not $script:wasMin) { $script:minimized++ }
  $script:wasMin = $isMin
  if ($isMin) { $script:minTicks++ } else { $script:minTicks = 0 }
  if ($script:minTicks -ge 5) { [void][LL.Win]::ShowWindow($form.Handle, 4); $script:minTicks = 0 }  # SW_SHOWNOACTIVATE
  Set-Content -Path $Out -Value $script:minimized
})
$timer.Start()
[void]$form.ShowDialog()
