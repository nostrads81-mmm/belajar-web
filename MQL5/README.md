# PROJECT GARUDA — Multi-Currency Forex Scalping EA (Alpha 1.1)

A professional-architecture Expert Advisor for MetaTrader 5, built around
**capital protection first, profit second**. It scans multiple currency
pairs, looks for frequent-but-modest scalping opportunities, and sizes
every trade from account risk rather than fixed lots.

> ⚠️ **Use a demo/practice account first.** This is Alpha software. Trading
> forex carries real financial risk — validate behavior extensively in the
> Strategy Tester and on a demo account before ever attaching it to a live,
> funded account.

## Design priorities

1. Capital Protection
2. Risk Management
3. Consistency
4. Profit

The EA never chases profit by increasing risk. **No Martingale. No
averaging down. No removing stop-loss. No revenge trading.**

## Architecture

```
MQL5/
  Experts/Garuda/Garuda.mq5        Entry point — Core Engine (OnInit/OnTick/OnTimer/OnTradeTransaction)
  Include/Garuda/
    Core/         Version/build identity + the Core Engine's finite state machine
    Config/       All tunable inputs, no hardcoded values
    Scanner/      Market Scanner — per-symbol EMA/RSI/ATR/spread snapshot + market mode
    Signal/       ISignalEngine contract + GARUDA Scalping (EMA/RSI) implementation + AI-ready interface
    Decision/     Decision Engine — spread/ATR/session/news/correlation/risk/AI gates
    Risk/         Risk Engine — position sizing, daily/weekly/monthly loss, drawdown, loss-streak pause
    Portfolio/    Portfolio Engine — correlation & currency exposure tracking
    Trade/        Trade Engine + TradeValidator — validated, retried, test-mode-aware order handling
    Statistics/   Statistics Engine — win rate, profit factor, expectancy, streaks, best/worst pair
    Logger/       Leveled logging (ERROR..TRACE) + CSV trade log with unique Trade IDs
    Utils/        Pip math, correlation helpers, session helpers, on-chart Dashboard
  Presets/        Conservative / Balanced / Aggressive .set configuration profiles
```

Only the Signal Engine is expected to change between future strategy
variants (GARUDA Trend, GARUDA Swing, GARUDA Gold, GARUDA News) — Core,
Risk, Portfolio, Logger and Statistics are shared. Strategies plug in
behind the `ISignalEngine` interface (`Signal/ISignalEngine.mqh`); Core
only ever holds a pointer to that base type
(`GarudaCreateSignalEngine()` in `Signal/SignalEngine.mqh` is the single
place that decides which concrete strategy is instantiated).

## Core Engine state machine

The Core Engine is an explicit finite state machine
(`Core/StateMachine.mqh`), so its current phase is always inspectable —
on the Dashboard and at `TRACE` log level:

`INITIALIZING → SCANNING → ANALYZING → (WAITING | OPENING) → MANAGING → ... → STOPPED`

`STOPPED` is entered automatically whenever the Risk Engine's daily/weekly/
monthly loss, drawdown, or loss-streak guards trip — new trades pause, but
`MANAGING` (break-even/trailing/partial close/SL/TP) keeps running on every
existing position regardless of state.

## Event-driven design

- **`OnTick()`** is intentionally cheap: it only calls
  `TradeEngine.ManageOpenPositions()`, which reads already-open positions'
  prices — no indicator recalculation, no signal scoring, no decision
  filters.
- **`OnTimer()`** (interval set by `Timer Interval`) runs the full, heavier
  scan → analyze → decide → open cycle.
- **`OnTradeTransaction()`** reacts only to this EA's own closed deals, to
  log the outcome and feed the Risk/Statistics engines.

## Fail-safe design

- Every trade is pre-validated by `Trade/TradeValidator.mqh`: trading
  permission, market open, spread sanity, volume/lot-step, broker stop
  level, free-margin headroom (with a configurable safety buffer), and
  existing exposure — all checked **before** anything is sent.
- Transient broker errors (requote, timeout, price-off, connection hiccup)
  are retried automatically (`Trade Retry Attempts` / `Trade Retry Delay`);
  non-retryable rejections fail immediately and are logged, never retried
  blindly.
- `Logger.CheckLastError()` / `Logger.Error()` capture unexpected faults
  instead of letting them pass silently — nothing in the codebase assumes
  a broker or terminal call always succeeds.

## Test Mode & log levels

- **`Test Mode`** (`Inp_TestMode`) simulates the full pipeline — scanning,
  scoring, filtering, position sizing, validation — but logs
  `[TEST MODE] would OPEN ...` instead of sending a real order. Useful for
  dry-running a config change safely, including on a live-connected chart.
- **`Log Level`** (`Inp_LogLevel`) selects `ERROR` / `WARNING` / `INFO` /
  `DEBUG` / `TRACE` verbosity; state transitions log at `TRACE`, decisions
  at `INFO`, and genuine faults always log at `ERROR` regardless of the
  configured level's filtering elsewhere.

## Configuration profiles

`MQL5/Presets/` ships three `.set` files you can load directly from the
EA's Inputs tab ("Load"): `Conservative.set`, `Balanced.set` (the
framework's defaults), and `Aggressive.set`. All three still obey the same
hard rules — they only widen or tighten the configurable limits, never
remove a guard.

## Account protection tiers

Independent, always-on gates in `Risk/RiskEngine.mqh`, any one of which
pauses new trades until it resets: **max daily loss**, **max weekly
loss**, **max monthly loss**, **max drawdown**, **max consecutive losses**
(pause with a cooldown), and **max active portfolio risk** — all computed
from live equity, not a snapshot taken once at start.

## Future-AI-ready, without any AI wired in yet

`Signal/AIInterface.mqh` defines `IAIProbabilityProvider`: a single method,
`GetProbability(symbol, direction) -> (available, probability)`. The
shipped `CNullAIProvider` always reports "unavailable", so behavior today
is unchanged. When a real model is ready, it implements this interface and
is created in `GarudaCreateAIProvider()` — no other file changes. Per the
design constraint, the AI only ever supplies a probability; the Decision
Engine remains the sole place a trade is approved or rejected
(`Inp_UseAIProbabilityFilter` / `Inp_MinAIProbability` gate it once wired
in).

## Installation

1. Copy the contents of `MQL5/Include/Garuda` into
   `<Terminal Data Folder>/MQL5/Include/Garuda`.
2. Copy `MQL5/Experts/Garuda/Garuda.mq5` into
   `<Terminal Data Folder>/MQL5/Experts/Garuda/Garuda.mq5`.
3. Open `Garuda.mq5` in MetaEditor and compile (F7).
4. Attach it to **one chart only** — the EA scans and manages every symbol
   configured in the `Symbols` input itself; it does not need one chart per pair.
5. Enable **Algo Trading**, and make sure every symbol in the `Symbols`
   input is visible in Market Watch.
6. For the News Filter to work, enable the built-in Economic Calendar in
   the terminal (Tools → Options → Server, or Toolbox → Calendar tab).

## Key configurable inputs (Config.mqh)

| Group | Parameter | Default |
|---|---|---|
| Money Management | Risk Per Trade | 0.25% of equity |
| Money Management | Max Active Portfolio Risk | 2% of equity |
| Money Management | Max Simultaneous Positions | 10 |
| Money Management | Max Positions Per Symbol | 2 |
| Money Management | Max Daily Loss | 3% of equity |
| Money Management | Max Drawdown | 8% |
| Money Management | Max Weekly Loss | 6% of equity |
| Money Management | Max Monthly Loss | 10% of equity |
| Money Management | Max Consecutive Losses (pause trigger) | 4 |
| Engine/Safety | Test Mode | off |
| Engine/Safety | Log Level | INFO |
| Engine/Safety | Trade Retry Attempts / Delay | 3 / 500 ms |
| Engine/Safety | Min Free Margin (post-trade buffer) | 150% of required |
| Entry/Exit | Take Profit / Stop Loss | 8 / 8 pips |
| Signal | EMA Fast/Slow | 5 / 13 |
| Signal | RSI Period | 14 |
| Decision | Max Spread | 2.5 pips |
| Decision | ATR Range | 3–40 pips |
| Session | London / New York hours | configurable, server time |
| News | Block window around high-impact news | 15 min before/after |

Every parameter above is an `input` — nothing is hardcoded, so all of it
is tunable from the EA's Inputs tab without touching code.

## How risk is actually controlled

- **Position sizing** is solved from `Risk Per Trade %` and the fixed
  stop-loss distance, using the symbol's real tick value — not a fixed lot.
- **Total active risk** is the sum of the real SL-based risk of every open
  GARUDA position (not just a position count), checked against
  `Max Active Portfolio Risk` before any new trade is allowed.
- **Correlation guard**: positions sharing a base or quote currency in the
  same direction are capped (`Max Same-Direction Group`), so 10 open
  positions can't quietly become one giant correlated USD bet.
- **Daily loss limit**, **max drawdown**, and a **consecutive-loss pause**
  all independently gate new trades — any one of them tripping stops the EA
  from opening further positions until it resets.

## Logging

Every decision (`BUY` / `SELL` / `WAIT` and the reason) is printed to the
Experts log. Every trade gets a unique ID (`GARUDA-YYYYMMDD-NNNNNN`) and is
appended to a daily CSV (`Garuda_TradeLog_YYYYMMDD.csv` in the terminal's
`MQL5/Files` folder) recording pair, direction, entry/exit, lot, risk%,
spread, ATR, signal score, and the reason for both entry and exit.

## Roadmap

This Alpha delivers Sprints 1–9 (Core, Scanner, Signal, Decision, Risk,
Portfolio, Trade, Logger, Dashboard, Statistics) end-to-end. Sprint 10
(dedicated backtesting/optimization tooling beyond the standard MT5
Strategy Tester) is left for a follow-up iteration — run it first in the
Strategy Tester (with real tick data) across several months and multiple
symbols before considering a demo, then live, account.
