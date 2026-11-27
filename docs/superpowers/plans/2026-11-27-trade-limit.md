# Trade Limit Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:ambani-sdd (recommended) or superpowers:ambani-ep to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** After the 4th trade of the day closes, show a 30-second "trading for the day is done" countdown, then turn on the 12-hour kill switch.

**Architecture:** The cBot writes `trades-<account>.txt` (`yyyy-MM-dd N`) next to its positions report. `trades.ps1` reads it, `block.ps1` decides when the limit is hit, owns a 30-second deadline, starts `countdown.ps1` (display only) and calls `Set-KillSwitch` when the deadline passes.

**Tech Stack:** Windows PowerShell 5.1, WinForms, C# cBot on .NET 6 (cTrader.Automate).

**Spec:** `docs/superpowers/specs/2026-11-27-trade-limit-design.md`

## Global Constraints

- Limit: `$TradeLimit = 4`, in `schedule.ps1`. Countdown: 30 seconds. Lock: existing `Set-KillSwitch` (12 hours).
- Window heading, exactly: `Follow the rules, trading for the day is done!`. Lines: `4 of 4 trades taken today`, `cTrader closes in N...`.
- Applies every day. A trade counts on the day it closed, whatever closed it.
- Never put account names or numbers in the repo (tests use `trades-1.txt`).
- No admin rights. After editing `.ps1` files the blocker needs uninstall + install.

## Review Focus

1. Yesterday's file (`2026-11-26 4`) on 27 Nov must not trigger. Test in Task 1.
2. A half-written or garbled file (`2026-11-27`, `abc`, empty) must count as 0, not lock. Test in Task 1.
3. Trades still open when the count reaches 4 (partial position left): no countdown until flat. Test in Task 3.
4. Killing the countdown window must not stop the lock. Test in Task 3.
5. Kill switch already on: no countdown starts. Test in Task 3.

---

### Task 1: Read today's trade count

**Files:**
- Modify: `schedule.ps1` (add `$TradeLimit = 4` after `$Blocked`)
- Modify: `trades.ps1`
- Test: `tests/trades.tests.ps1`

**Interfaces:**
- Produces: `Get-TradesToday([datetime]$Time) -> int` (highest count among `trades-*.txt` in `$ReportDir` whose date is `$Time`'s `yyyy-MM-dd`; 0 otherwise), `Test-TradeLimitHit([datetime]$Time) -> bool` (`Get-TradesToday -ge $TradeLimit`).

- [ ] **Step 1: Write the failing tests** in `tests/trades.tests.ps1`: dot-source helpers, `schedule.ps1` and `trades.ps1`, set `$ReportDir` to a `New-TestFolder`, `$t = [datetime]'2026-11-27 10:00'`. Assert:
  - no file -> `Get-TradesToday $t` is 0
  - `2026-11-27 3` -> 3, `Test-TradeLimitHit $t` false
  - `2026-11-27 4` -> 4, hit true; `2026-11-27 5` -> hit true
  - `2026-11-26 4` -> 0 (yesterday)
  - `2026-11-27`, `abc`, empty file -> 0
- [ ] **Step 2: Run** `powershell -ExecutionPolicy Bypass -File .\tests\trades.tests.ps1`. Expected: FAIL (functions not defined).
- [ ] **Step 3: Implement** both functions; parse with `-split '\s+'`, `[int]::TryParse`.
- [ ] **Step 4: Run** again. Expected: all pass.
- [ ] **Step 5: Commit** `Add trade count reader and the 4-trade limit`.

### Task 2: Countdown window

**Files:**
- Create: `countdown.ps1` (params `[int]$Seconds = 30`, `[int]$Count = 4`, `[int]$Limit = 4`)
- Test: `tests/countdown.tests.ps1`

**Interfaces:**
- Produces: `countdown.ps1 -Seconds N -Count C -Limit L`. Shows the window for N seconds then exits by itself. Display only, saves nothing.

- [ ] **Step 1: Write the failing test**: start `countdown.ps1 -Seconds 4` from a `New-TestCopy` (hidden, like `block.ps1` starts it). Assert it is still running after 1 second; `CloseMainWindow()` on it doesn't end it (still running 1 second later); it exits by itself within 10 seconds.
- [ ] **Step 2: Run** it. Expected: FAIL (script missing).
- [ ] **Step 3: Implement** like `rules.ps1`: TopMost, `ControlBox = $false`, `FormClosing` cancels `UserClosing` unless `$script:canClose`, `ShowWindow(handle, 4)` on Shown, 250 ms timer updating `cTrader closes in N...` and closing at 0. If the form can't open, fall back to `WScript.Shell.Popup` with the same text and a `$Seconds` timeout.
- [ ] **Step 4: Run** it. Expected: pass. Take one screenshot to check the layout.
- [ ] **Step 5: Commit** `Add the trade limit countdown window`.

### Task 3: Blocker enforces the limit

**Files:**
- Modify: `block.ps1`, `uninstall.ps1` (also stop `*AppBlocker\countdown.ps1*`)
- Test: `tests/limit.tests.ps1`

**Interfaces:**
- Consumes: `Test-TradeLimitHit`, `Get-TradesToday`, `Test-TradesOpen`, `Test-KillOn`, `Set-KillSwitch`, `countdown.ps1`.

Behaviour in each loop, after `$apps` is read:
- Start: if `-not $killOn`, no deadline set, `$apps` running, `Test-TradeLimitHit $now` and `-not (Test-TradesOpen $apps)` -> `$limitDeadline = $now.AddSeconds(30)`, start `countdown.ps1` hidden with `-Seconds 30 -Count <n> -Limit $TradeLimit`.
- Finish: if a deadline is set and `$now -ge $limitDeadline` -> `Set-KillSwitch $now`, log `trade limit reached (<n> trades), kill switch on until <s>`, clear the deadline, recompute `$killOn` so the existing kill path closes the apps in this same loop. If `Set-KillSwitch` returns `$null`, close the apps anyway and log `trade limit reached, lock couldn't be saved`.
- Once set, the deadline runs out regardless of the window, new trades or the hours.

- [ ] **Step 1: Write the failing tests** (copy the setup of `tests/block.tests.ps1`: test copy, every day open, fake reports, rules already read). Assert:
  - `trades-1.txt` = `<today> 3`, positions 0: app stays open after 6 s, no lock file
  - `<today> 4` but `positions-1.txt` = `1`: no countdown window and app open after 6 s
  - positions `0`: countdown window process appears within 6 s; app still open at that point
  - kill that window: app still closes within 40 s, lock file ~12 h out, log has `trade limit reached (4 trades)`
  - new blocker with the lock already on and `<today> 4`: no countdown window starts
  - `<yesterday> 4`: app stays open, no countdown
- [ ] **Step 2: Run** it. Expected: FAIL.
- [ ] **Step 3: Implement** the behaviour above in `block.ps1`; update `uninstall.ps1`.
- [ ] **Step 4: Run** `.\tests\run.ps1`. Expected: `ALL PASSED`.
- [ ] **Step 5: Commit** `Close cTrader for 12 hours after 4 trades`.

### Task 4: cBot writes today's trade count

**Files:**
- Modify: `cBot/AppBlockerPositions.cs`, rebuild `AppBlockerPositions.algo`

- [ ] **Step 1: Implement**: `[Robot(AccessRights = AccessRights.None, TimeZone = TimeZones.CenAustraliaStandardTime)]` so `Server.Time` and `History` times are Adelaide time. `Report()` also writes `trades-{Account.Number}.txt` = `$"{Server.Time:yyyy-MM-dd} {count}"` where count = distinct `PositionId` in `History` with `ClosingTime.Date == Server.Time.Date`. Subscribe `Positions.Closed += _ => Report();` in `OnStart`. Same `try`/`catch (IOException)`.
- [ ] **Step 2: Build** per CLAUDE.md (temp folder, `dotnet build -c Release`). Expected: 0 errors. Copy the `.algo` back; delete the stray copy in `Documents\cAlgo\Sources\Robots`.
- [ ] **Step 3: Commit** `cBot: report trades closed today`.

### Task 5: Docs

- [ ] Update `CLAUDE.md` (rules, files table, current state, next steps: reinstall cBot, real-trade check, known limits: only counts while the cBot runs) and `README.md`. Commit `Document the trade limit`.
