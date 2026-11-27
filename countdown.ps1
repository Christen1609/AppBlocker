# Shows "trading for the day is done" with a countdown, when today's trade limit is reached.
# block.ps1 starts this and keeps the real deadline itself: this window only shows it, so closing it changes nothing.
param([int]$Seconds = 30, [int]$Count = 4, [int]$Limit = 4)

$headingText = 'Follow the rules, trading for the day is done!'
$countText = "$Count of $Limit trades taken today"
$end = (Get-Date).AddSeconds($Seconds)
function Get-CloseText {
    $left = [int][Math]::Max(0, [Math]::Ceiling(($end - (Get-Date)).TotalSeconds))
    return "cTrader closes in $left..."
}

# Set once the countdown has finished, so only that can close the window.
$script:canClose = $false

try {
    $ErrorActionPreference = 'Stop'
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    # block.ps1 starts this hidden, and Windows applies that to the first window shown, so show it again.
    # 4 = show without taking focus. TopMost keeps it in view.
    Add-Type -Namespace AppBlocker -Name CountdownWindow -MemberDefinition '
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);'

    $form = New-Object System.Windows.Forms.Form -Property @{
        Text            = 'App Blocker'
        TopMost         = $true
        StartPosition   = 'CenterScreen'
        FormBorderStyle = 'FixedDialog'
        ControlBox      = $false
        AutoSize        = $true
        AutoSizeMode    = 'GrowAndShrink'
        Padding         = New-Object System.Windows.Forms.Padding(24)
        Font            = New-Object System.Drawing.Font('Segoe UI', 11)
    }
    $panel = New-Object System.Windows.Forms.FlowLayoutPanel -Property @{
        FlowDirection = 'TopDown'
        AutoSize      = $true
        AutoSizeMode  = 'GrowAndShrink'
    }
    $heading = New-Object System.Windows.Forms.Label -Property @{
        Text     = $headingText
        AutoSize = $true
        Font     = New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)
        Margin   = New-Object System.Windows.Forms.Padding(0, 0, 0, 12)
    }
    $countLabel = New-Object System.Windows.Forms.Label -Property @{
        Text     = $countText
        AutoSize = $true
        Margin   = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    }
    $closeLabel = New-Object System.Windows.Forms.Label -Property @{
        Text      = Get-CloseText
        AutoSize  = $true
        ForeColor = [System.Drawing.Color]::Firebrick
        Font      = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    }

    # The X, Alt+F4 and Task Manager's "End task" do nothing. Only the end of the countdown closes it.
    $form.Add_FormClosing({
        if ($_.CloseReason -in 'UserClosing', 'TaskManagerClosing' -and -not $script:canClose) { $_.Cancel = $true }
    })
    $timer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 250 }
    $timer.Add_Tick({
        $closeLabel.Text = Get-CloseText
        if ((Get-Date) -ge $end) {
            $timer.Stop()
            $script:canClose = $true
            $form.Close()
        }
    })
    $form.Add_Shown({ $null = [AppBlocker.CountdownWindow]::ShowWindow($form.Handle, 4) })

    $panel.Controls.AddRange(@($heading, $countLabel, $closeLabel))
    $form.Controls.Add($panel)
    $timer.Start()
    [void]$form.ShowDialog()
}
catch {
    # The window couldn't open. A plain popup says the same and closes itself when the time is up.
    $left = [int][Math]::Ceiling(($end - (Get-Date)).TotalSeconds)
    if ($left -ge 1) {
        $shell = New-Object -ComObject WScript.Shell
        # 48 = warning icon, 4096 = stay on top.
        $null = $shell.Popup("$headingText`n`n$countText`ncTrader closes in about $left seconds.", $left, 'App Blocker', 48 + 4096)
    }
}
