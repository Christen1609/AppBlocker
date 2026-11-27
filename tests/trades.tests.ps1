# Reading the cBot's "trades closed today" report, and the 4-trade limit.
. (Join-Path $PSScriptRoot 'helpers.ps1')
. (Join-Path $PSScriptRoot '..\schedule.ps1')
. (Join-Path $PSScriptRoot '..\trades.ps1')
$ReportDir = New-TestFolder
$file = Join-Path $ReportDir 'trades-1.txt'
$t = [datetime]'2026-11-27 10:00'

Assert ((Get-TradesToday $t) -eq 0) 'no report: 0 trades'
Assert ($TradeLimit -eq 4) 'limit is 4 trades'

Set-Content $file '2026-11-27 3'
Assert ((Get-TradesToday $t) -eq 3) '3 trades today read as 3'
Assert (-not (Test-TradeLimitHit $t)) '3 trades: limit not hit'

Set-Content $file '2026-11-27 4'
Assert ((Get-TradesToday $t) -eq 4) '4 trades today read as 4'
Assert (Test-TradeLimitHit $t) '4 trades: limit hit'

Set-Content $file '2026-11-27 5'
Assert (Test-TradeLimitHit $t) '5 trades: limit hit'

Set-Content $file '2026-11-26 4'
Assert ((Get-TradesToday $t) -eq 0) "yesterday's report counts as 0"
Assert (-not (Test-TradeLimitHit $t)) "yesterday's 4 trades don't hit today's limit"

foreach ($bad in '2026-11-27', 'abc', '2026-11-27 x') {
    Set-Content $file $bad
    Assert ((Get-TradesToday $t) -eq 0) "garbled report '$bad' counts as 0"
}
Set-Content $file ''
Assert ((Get-TradesToday $t) -eq 0) 'empty report counts as 0'
Complete-Tests
