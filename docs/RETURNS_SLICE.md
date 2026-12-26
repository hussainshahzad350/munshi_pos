# Linked returns and refund obligations — 28 October 2026

Implemented by `PositiveStockWriter.returnLine` and `.refund`, with additive
`003_returns.sql`. Schema v3 preserves original v2 sales/COGS and v1 openings.
This is a tested database slice; authentication, complete return/exchange UI,
cash shifts and real-device qualification are still unfinished.

## Posting and valuation

A standalone return references an original sale line, quantity, saleable or
quarantine destination and required reason. The mandatory injected authority
callback is invoked in the transaction with actor/action/exact canonical effect;
production Manager approval tokens remain an M1 gate, with no permissive default.
The callback test denies a cashier. Nothing treats that stub as shipped auth.

Cumulative returned quantity is checked against the original sale. Credit and
restored stock cost use original allocated line net and COGS, calculating rounded
cumulative entitlement minus prior entitlement. Three pieces with original COGS
100 paisa restore 33, 34 and 33 paisa. Later purchases or product renames cannot
revalue the return. Returned defective goods enter quarantine, not saleable stock;
quarantine is held owned inventory pending an explicit loss/disposal decision.

Current running dues are reduced first; any excess creates a separate refund
obligation. Example bill 300 paisa, paid 240, return credit 100: dues fall 60 to
zero, and 40 becomes refund due. The return itself creates no money event.
A subsequent bill does not consume the 40 automatically. All document, return,
stock/cache, receivable, obligation, audit and request effects commit atomically.

Actual confirmed bank/wallet refund pays a selected obligation from a specific
account, reducing both recorded money and that obligation once. Receiving Off
does not prevent refunds. The account must have sufficient recorded funds; this
prototype does not infer overdraft permission. Partial refund residual is derived
from immutable payments. Same request/payload retries recover the original result;
a new request cannot exceed the remaining obligation. No new receivable reduction
or assumed physical refund is created by a retry or bookkeeping correction.

## Scope and integrity

Currently one original line per return command. Multi-line orchestration, linked
exchange, missing-bill reviewed valuation, negative-stock settlement returns,
closed-shift corrections, stock-loss treatment and cash refund remain unfinished.
Original sale lines currently have no discounts; their immutable `amount_paisa`
is the original net value. Future discounts must populate that net snapshot rather
than changing the return algorithm or using the current selling price.

SQL directly guards aggregate over-return/over-refund quantities/amounts, strict
types and immutable return/obligation/refund history. Reconciliation views compare
return allocations against stock/account/obligation effects and refund payment
against its canonical money event. Reconciliation runs before command commit.
Production backup/swap restore and complete role/approval enforcement remain gates.

## Verification and mapping

- SPEC LG-03/04/08, STOCK-01, MONEY-01, UNIT-01; decisions E-01/E-05.
- AC-LG-11 current-dues-first return, AC-P-07 authority boundary, AC-P-11 atomic
  posting/retry/immutable history and historical regressions 6/9/10.
- `returns_test.dart`: 68 actual Drift/SQLite assertions, including cumulative
  rounding, saleable/quarantine, original snapshot migration, Manager test callback,
  over-return/refund rejection, no advance application, failures before commit,
  lost return response/reopen and simultaneous duplicate refund requests.
- `returns_crash_test.dart`: 13 actual child-process termination/reopen/retry cases
  across return/refund write boundaries. Verifies no partial/doubled documents,
  stock, ledger, money or obligations and correct refund residual after retry.
- `test_upgrade.py`: v3 preservation and interrupted DDL tests in addition to v2;
  connection interruption is distinguished from the process posting crash tests.

All data is synthetic and temporary. E-04 expiry boundary remains pending. This
slice does not complete M0 or certify the whole shop-day database workflow.

The review also froze submitted cart lines before the first asynchronous boundary:
an edit to the caller's draft must never change committed effects after request
payload capture. `positive_stock_test.dart` contains the regression for this.
