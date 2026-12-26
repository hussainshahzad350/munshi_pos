# Reviewed saved prices and immutable history

2 November 2026. STOCK-01, MONEY-01, UNIT-01; partial AC-P-01/02/07/10/11 and
historical-price snapshot coverage. E-14 approves active Admin/Manager positive
saved-price changes with an explicit unit and reason. Cashiers can read the
current price for selling, but cannot change it or browse management history.
Zero/free saved prices are disabled; bill-only overrides remain separate.

Canonical `012_saved_prices.sql` adds empty append-only price history and a
derived current-price view. Nothing is inferred from old sales, names, templates
or receipts. An unpriced product stays Not set. No price cache can diverge from
the latest immutable revision. Every row snapshots product name/base unit,
previous request/rate/unit, new rate/unit/conversion, actor, reason and entered
UTC time. First price has no fabricated old rate. Prices apply immediately after
commit; scheduled/backdated prices are not exposed.

Rates are integer paisa per explicitly selected `pc`, `g`, `kg`, `ml` or `L`.
Only the product's measurement dimension is permitted. Kg/L retain their entered
rate and exact 1,000 base-unit conversion. For example Rs265/kg × 500 g =
Rs132.50; converting the rate to rounded paisa/g first would be wrong. The core
`SavedPriceRate` uses BigInt intermediates, supported integer quantities and
half-up final amount rounding. Supported range/precision and positive-price
validation are repeated at data/SQL boundaries. SQL STRICT rejects fractional
paisa; zero/range/conversion checks and immutable chain/used-base-unit guards
are independently tested. Whole monetary amounts omit `.00` in the Windows UI.

The reviewed command contains expected price revision, exact rate/unit/reason
and stable random request key. One durable actor-scoped pending price review
freezes the actual product identity and previous price row. Current actor,
product name/base unit, previous row and revision are rechecked in the save
transaction. Changing a price away and back still invalidates an older review.
Price row, request and audit commit together, with canonical reconciliation and
deferred FK linkage. No-op rate/unit changes are rejected. Saved request retry
acknowledges its original result without applying an older price over later
changes. Saved outcomes survive restart until explicit acknowledgement; cancelling
an unposted review deletes no evidence and cannot undo an already saved price.

The Windows per-product Saved price action supplies exact old/new review, required
unit/reason, explicit confirmation, saved outcome and history. Old and new units
have separate history columns. Inputs preserve in-progress decimals and theme
changes. Lock clears emitted price state. A stale review is retained for explicit
cancellation/new review, rather than silently updating its old-price context.
Management history currently loads the product's retained rows; realistic long
history performance and richer filters/detail remain release work. Long reasons
wrap within a bounded cell and have a full-text tooltip. Audit timestamps are
explicitly labelled UTC.

Saved prices create no money/party/stock event, change no inventory valuation,
and rewrite no historical sale rate/amount/COGS. The existing low-level sale
writer still takes an explicit confirmed bill rate; this slice does not pretend
to supply the unfinished billing UI, held-cart revalidation or below-cost/override
approval flows. Actual database tests create a real named sale and verify that
price edits leave its complete financial rows unchanged. A separate explicit
bill-only rate test confirms the saved price/history does not change.

Schema v11→v12 uses the existing safety-backed exact-preservation startup
upgrade. Existing stock and barcode records survive interrupted preparation and
retry. Actual v12 backup/restore recovers the selected price revision/history and
saved pending result. Selected old-schema live restore conversion and corrupt
shop-facing repair remain unavailable. Synthetic low-level restore fixtures use
explicit test authority; Windows restore permissions remain protected separately.

Tests distinguish exact arithmetic, actual SQLite/Argon2id, process exits, real
Windows repository restart and UI doubles/renders. Six abrupt exits cover durable
stage, inserted history, request, audit, before commit and after commit. Commands
and actual results are in STATUS slice 34. No full historical suite, hardware,
installer, physical power loss, deployment or real-data migration is certified.
