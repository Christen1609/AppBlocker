# Trade limit: done for the day after 4 trades

Status: approved by the owner 2026-11-27, including all 7 clarifying answers below.

## Why

Self-control while trading. The owner's rule is 4 trades a day at most. Once the 4th trade closes, cTrader should
tell them trading is done and then close, the same way the kill switch does.

## What it does

1. The cBot counts the trades closed today on the owner's single account.
2. When the 4th trade closes and no trades are open, an always-on-top window shows
   **"Follow the rules, trading for the day is done!"** with a 30-second countdown.
3. When the countdown reaches 0, the 12-hour kill switch turns on. cTrader closes and stays locked, exactly as if
   **Kill cTrader** had been pressed.

## Goals, non-goals, anti-goals

- Goal: the limit can't be missed by accident. A partial close, a cBot started late or a blocker restart mustn't
  reset the count.
- Non-goal: more than one account. The owner has one.
- Non-goal: blocking the 5th trade at the broker. This closes the app, it doesn't touch orders.
- Anti-goal: a stale count from yesterday locking cTrader today.

## Approaches

1. **cBot counts trades from cTrader's history, blocker acts on the count.** Picked. The count is accurate across
   partial closes, late starts and restarts. Costs a cBot rebuild and reinstall.
2. Blocker counts each time the open-trade report drops to 0. Rejected: two trades open at once count as one, and
   trades are missed while the blocker restarts.
3. The cBot closes cTrader itself. Ruled out: with `AccessRights.None` it can't write the kill switch file or show a
   window.

## How (decided with the owner)

- One account. Limit is 4 trades. The countdown starts when the 4th trade has closed.
- After the countdown, the existing 12-hour kill switch (`Set-KillSwitch`) is used, not a new lock.
- A trade counts on the day it closed, whatever closed it (stop-loss, take-profit or by hand).
- Applies every day, weekends included.
- The countdown can't be cancelled or closed. Killing the window doesn't stop the close.
- A trade opened during the countdown doesn't stop the close.
- If the lock ends on the same day and the count is still 4 or more, it locks again.
- The window shows the heading, "4 of 4 trades taken today" and "cTrader closes in 30..." ticking down, nothing else.

## How (my calls, open to change)

- **cBot report:** alongside `positions-<account>.txt`, the cBot writes `trades-<account>.txt` holding today's date and
  the count, e.g. `2026-11-27 4`. It writes on every trade close (`Positions.Closed`) and every 30 seconds.
- **What counts as a trade:** one position, counted once, closed today, from `History` (grouped by position ID, so a
  partial close and the final close count as one).
- **"Today":** the laptop's Adelaide date, midnight to midnight. The blocker ignores a file whose date isn't today.
- **Limit lives in `schedule.ps1`:** `$TradeLimit = 4`, next to the hours.
- **Applies every day,** including weekends when cTrader is open all day.
- **The blocker owns the deadline, not the window.** When the limit is hit, `block.ps1` notes a deadline 30 seconds
  out and starts `countdown.ps1` in its own process (like `rules.ps1`). At the deadline the blocker turns on the kill
  switch whether or not the window is still showing, so killing the window doesn't cancel it.
- **The window:** always on top, can't be closed, no button, opens without taking focus, ticks down from 30.
- **Kill beats everything:** if a new trade opens during the countdown, cTrader still closes (same as the kill switch).
- **Fires again after the lock ends** if it's still the same day and the count is still 4 or more, so it effectively
  means done for the day.
- **Logged** in `blocked.log`: `trade limit reached (4 trades), kill switch on until ...`.
- **Tests** in `tests\`, with fake report files and a fake app, like the existing ones.

## Constraints

- Windows PowerShell 5.1, no admin rights, existing Run key start-up.
- The count only updates while the cBot is running. If it's started later, it sees the day's history and the limit
  fires then.
- Never put account names or numbers in the repo.

## Left to the builder

- Exact countdown window layout.
- How the cBot converts history close times to the Adelaide date.
