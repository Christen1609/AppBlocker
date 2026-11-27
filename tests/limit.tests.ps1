# End to end: the 4-trade limit. A test copy of block.ps1 with every day open, a 5-second countdown,
# a fake app and fake cBot reports.
. (Join-Path $PSScriptRoot 'helpers.ps1')
$dir = New-TestCopy
$appData = New-TestFolder
$reports = New-TestFolder
$state = Join-Path $appData 'AppBlocker'
$null = New-Item -ItemType Directory -Path $state
$killFile = Join-Path $state 'kill-until.txt'
Set-Content (Join-Path $state 'rules-read.txt') (Get-Date).ToString('yyyy-MM-dd')

$schedule = Join-Path $dir 'schedule.ps1'
(Get-Content $schedule -Raw) -replace '= (17\.5, 20|0, 0)', '= 0, 24' | Set-Content $schedule
$trades = Join-Path $dir 'trades.ps1'
(Get-Content $trades -Raw).Replace("Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'cAlgo\Data\cBots\AppBlockerPositions'", "'$reports'") | Set-Content $trades
$block = Join-Path $dir 'block.ps1'
$blockText = Get-Content $block -Raw
if (-not $blockText.Contains('$LimitCountdownSeconds = 30')) { throw 'block.ps1 has no $LimitCountdownSeconds = 30 to shorten' }
$blockText.Replace('$LimitCountdownSeconds = 30', '$LimitCountdownSeconds = 5') | Set-Content $block
# A 5-second startup window, so a stale report can be tested without waiting 3 minutes.
(Get-Content $trades -Raw).Replace('$StartupSeconds = 180', '$StartupSeconds = 5') | Set-Content $trades

$today = (Get-Date).ToString('yyyy-MM-dd')
$tradesFile = Join-Path $reports 'trades-1.txt'
$positionsFile = Join-Path $reports 'positions-1.txt'
function Get-Countdown {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*$dir\countdown.ps1*" }
}
function Stop-TestProcesses {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like "*$dir*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Stop-FakeApp
}

try {
    Stop-FakeApp
    Set-Content $positionsFile '0'
    Set-Content $tradesFile "$today 3"
    $null = Start-TestScript $dir 'block.ps1' $appData
    $null = Start-FakeApp $dir

    # 1. Under the limit: nothing happens.
    Start-Sleep -Seconds 6
    Assert ([bool](Get-FakeApp)) '3 trades: app stays open'
    Assert (-not (Test-Path $killFile)) '3 trades: no lock'

    # 2. Limit reached but a trade is still open: wait until flat.
    Set-Content $positionsFile '1'
    Set-Content $tradesFile "$today 4"
    Start-Sleep -Seconds 6
    Assert (-not (Get-Countdown)) '4 trades with one open: no countdown yet'
    Assert ([bool](Get-FakeApp)) '4 trades with one open: app stays open'

    # 2b. The cBot stopped with a trade open (its last report is stale): it can't tell if you're flat, so no countdown.
    (Get-Item $positionsFile).LastWriteTime = (Get-Date).AddMinutes(-5)
    Start-Sleep -Seconds 6
    Assert (-not (Get-Countdown)) '4 trades, cBot stopped with a trade open: no countdown'

    # 3. Flat: the countdown shows, and the app is still open during it.
    Set-Content $positionsFile '0'
    # Up to 15 s: the stale report above shows the 10-second "start the cBot" popup, which pauses the loop.
    Assert (Wait-Until { Get-Countdown } 15) '4 trades and flat: countdown window shows'
    Assert ([bool](Get-FakeApp)) 'app still open while the countdown runs'

    # 4. Killing the countdown window doesn't stop the close.
    Get-Countdown | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    Assert (Wait-Until { -not (Get-FakeApp) } 15) 'app closes when the countdown ends, even with the window killed'
    Assert (Wait-Until { Test-Path $killFile } 3) 'kill switch lock is saved'
    $until = [datetime]::Parse((Get-Content $killFile), [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToLocalTime()
    $hours = ($until - (Get-Date)).TotalHours
    Assert ($hours -gt 11.9 -and $hours -le 12) "lock is 12 hours ($until)"
    Assert ("$(Get-Content (Join-Path $dir 'blocked.log'))" -like '*trade limit reached (4 trades), kill switch on until*') 'limit is logged'

    # 5. Lock already on: a fresh blocker doesn't start another countdown.
    Stop-TestProcesses
    $null = Start-TestScript $dir 'block.ps1' $appData
    $null = Start-FakeApp $dir
    Start-Sleep -Seconds 6
    Assert (-not (Get-Countdown)) 'lock on: no countdown'
    Assert (-not (Get-FakeApp)) 'lock on: app closed by the kill switch'

    # 6. Yesterday's 4 trades don't count today.
    Remove-Item $killFile
    Set-Content $tradesFile "$((Get-Date).AddDays(-1).ToString('yyyy-MM-dd')) 4"
    $null = Start-FakeApp $dir
    Start-Sleep -Seconds 6
    Assert (-not (Get-Countdown)) "yesterday's trades: no countdown"
    Assert ([bool](Get-FakeApp)) "yesterday's trades: app stays open"
}
finally { Stop-TestProcesses }
Complete-Tests
