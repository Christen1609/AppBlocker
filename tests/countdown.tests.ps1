# The trade limit countdown window: stays up, can't be closed, closes itself when the time runs out.
. (Join-Path $PSScriptRoot 'helpers.ps1')
$dir = New-TestCopy
$script = Join-Path $dir 'countdown.ps1'
$window = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$script`"", '-Seconds', '6', '-Count', '4', '-Limit', '4'
try {
    Start-Sleep -Seconds 2
    Assert (-not $window.HasExited) 'countdown window is still up after 2 seconds'

    $window.Refresh()
    Assert (-not $window.HasExited -and $window.MainWindowHandle -ne [IntPtr]::Zero) 'countdown window is visible'
    Assert ($window.MainWindowTitle -eq 'App Blocker') "window title is 'App Blocker' ($($window.MainWindowTitle))"
    if (-not $window.HasExited) { $null = $window.CloseMainWindow() }
    Start-Sleep -Seconds 1
    Assert (-not $window.HasExited) 'the X / Alt+F4 does not close it'

    Assert (Wait-Until { $window.HasExited } 10) 'it closes itself when the countdown ends'
}
finally { if (-not $window.HasExited) { $window | Stop-Process -Force } }
Complete-Tests
