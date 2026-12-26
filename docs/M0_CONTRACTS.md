# M0 implementation contracts — 28 October 2026

## Scope and source mapping

This is a partial M0 foundation, not a completed POS. SQL lives in
`packages/pos_data/sql/001_foundation.sql`; the historical PDF DDL is not used.
Python runs direct SQL tests only; the product remains Dart/Flutter with Drift.

The subsequent ordinary-stock receipt/sale prototype and additive schema v2 are
documented in [POSITIVE_STOCK_SLICE.md](POSITIVE_STOCK_SLICE.md). Its actual Drift
tests now cover persisted valuation/charge/payment snapshots and 21 process-crash
boundaries across three commands. The subsequent v4 slice now executes the full
shop-day fixture as actual database commands; see
[CASH_SHOP_DAY_SLICE.md](CASH_SHOP_DAY_SLICE.md) for scope and actual evidence.

- MONEY-01 / UNIT-01 → `pos_core/exact.dart`: integer paisa and integer pc/g/ml;
  kg/L input supports three decimals; pc/g/ml supports integers only. Reject
  unsupported precision, scientific notation, grouping and oversized input.
  Formatting omits `.00`, preserves two nonzero paisa digits, groups thousands.
- E-01 / audit regression 6 → BigInt intermediates, half-up away from zero on
  signed ties, largest remainder by input line order. Eligible nonnegative line
  values are allocation weights and capacities; discount cannot exceed their sum.
- STOCK-01 / AC-P-02 → `removalCost`: quantity and total inventory value remain
  authoritative; proportional half-up removal; final quantity drains all value.
- E-05 / LG-04 → `cumulativeShare`: each partial return is rounded cumulative
  entitlement minus previously rounded entitlement. Persist returned quantity and
  original allocated net/COGS; final return exhausts the original. A correction
  negates saved original allocations rather than revaluing from today's average.
  Exchange replacement is a separate sale with its own COGS. Wrong-customer
  reattribution has no new money event. These latter workflows are contracts,
  not yet implemented or certified.
- LG-01 / AC-LG-01 → customer opening document plus one party opening entry;
  SQL forbids opening money/stock effects and negative customer opening. Supplier
  signed opening is distinct. Opening-only party balance includes the opening.
- ACCOUNT-01 / CASH-02 / AC-P-05 → account opening table is keyed by account;
  expected balance adds that source once plus money events. Shift counts will be
  observations, never opening events. Shift workflow is not implemented yet.
- LG-08 / AC-P-11 / historical regressions 1–5 → STRICT integer fields with ranges,
  immutable document/ledger/money/stock/request/audit rows, unique source roles,
  and union-key stock reconciliation including absent/orphan cache rows.

Max persisted amount is ±1,000,000,000,000 paisa (Rs10 billion), max base quantity
±1,000,000,000. Commands must bound aggregate balances too; database SUM across
arbitrarily many direct-SQL rows is not an unlimited BigInt reporting engine.
Negative stock is unavailable in this positive-stock foundation. Precision limits
are engineering contracts, not changes to the approved measurement scope.

## Transaction ownership and recovery

`pos_core/posting.dart` defines the single posting owner, logical request identity,
approval interface and fault boundaries. The writer must validate live authority,
source state and balances in the transaction; write document, entries, stock,
money, audit, approval consumption, numbering and durable request result together.
Exact canonical payload comparison is sufficient to reject reused IDs with altered
payloads; hashes may be added for indexing but must not replace equality checks.
Printing happens after commit. Durable UI request persistence is M1 work.

Direct-SQL rollback tests interrupt each foundational insert sequence; they do not
alone prove application recovery. Dart/Drift opening repository tests now prove
same-payload retry, changed-payload rejection, reopen after lost response and eight
simultaneous retries of an already committed request. Six real child-process exits
exercise the opening's document/ledger/audit/request/before-commit/after-commit
boundaries and reopen/retry. New concurrent first submissions, other financial
commands and multi-writer contention remain untested.
Approvals will bind actor/action/object/version/effect, expire, and be consumed
transactionally. Defining an interface does not satisfy authentication or replay
acceptance. No PIN/auth implementation exists in this slice.

## Schema/version/restore

SQLite >=3.37 is required for STRICT. Version 1 fresh schema enables foreign keys,
WAL, FULL sync, and a 5-second busy timeout. Configure every new connection;
connection-specific PRAGMAs are not presumed persistent. Product tables cover the
foundation only: sales snapshots, lots, claims, shifts, role grants and refunds
will be added by tested migrations before those commands exist. Direct SQL is
an integrity boundary, not a replacement for domain policy checks.

Each future migration must start from a saved previous-version fixture, take a
consistent backup, migrate transactionally, run integrity/FK/reconciliation checks,
and preserve historical timestamps and values. No legacy shop data migration is
authorised. Never edit released schema v1 in place after release; none is released.

Restore plan: SQLite backup API snapshot → manifest/schema/checksum validation in
temporary candidate → integrity/FK/ledger/cache reconciliation → safety backup →
close writer/readers → recoverable file swap with durable phase marker → reopen
and verify → retain old DB on any failure. Fault-inject validation, safety-copy,
close, each rename and reopen. Current Python test proves consistent snapshot and
reopen with opening balance. This initial plan is now implemented for the current
v7 prototype in `RECOVERY_SLICE.md`, including actual process interruption and
application-owner startup tests. Production auth, old-version restore, external
drive/power-loss qualification and Flutter wiring remain M1/release work.

## Pending policy fixtures

- E-02 user approved in this chat on 28 October 2026: two oversold pieces at
  last-known Rs100 produce provisional COGS Rs200. Receive one at Rs120, then two
  at Rs130: settle oldest deficit with +Rs20 then +Rs30 dated COGS adjustments;
  the extra received piece enters stock at Rs130. Unknown-cost exception requires
  Manager-entered evidenced provisional cost. Zero cost must distinguish evidenced
  actual zero from missing cost. Returns before/after settlement need explicit
  linked adjustment tests before enabling this workflow; no negative lot invention.
- E-03 approved by owner in this chat on 28 October 2026: Rs1,000 carrier payment for 100 ordered/80 accepted needs
  reviewed allocation among accepted stock and agreed recoverable claim/loss.
  Do not create supplier liability for third-party payment or silently expense
  residual Rs200. `validateReviewedFreight` enforces conservation; complete receipt
  and claim/payment integration remains unimplemented. Zero-freight accepted receipts remain independent.
- E-04 proposal only: date valid through stated local day; month valid through its
  last day. Store precision (`day`, `month`, `unknown`) separately; final eligibility
  remains disabled until response. No date invented for unknown goods.
- E-06 engineering boundary: support only confirmed completed transfers with
  atomic paired equal legs and separately linked paid fee; do not offer pending
  external transfers as completed. Pending transfer/in-transit workflow deferred,
  and cannot be silently recorded as incoming money.

## Environment/dependency provenance

Windows 11 build 26200.9457; Flutter 3.44.4 cached version and successful doctor;
Dart 3.12.2; Visual Studio Community 2026 18.2.1 with Windows SDK 10.0.26100.0.
PATH warning points at G: while SDK is C:; use explicit SDK paths for reproducibility.
Initial sandbox launches stalled or could not read files; normal runtime access
was required. Android licence warnings are outside the Windows pilot scope.

Selected pins: Drift 2.35.3 and sqlite3 3.8.0 (MIT), following official
[Drift setup](https://drift.simonbinder.eu/setup/) and
[native desktop guidance](https://drift.simonbinder.eu/platforms/).
Resolver lockfile and actual runtime tests determine availability; published
version selection alone is not verified installation. Flutter UI/BLoC packages
will be selected when that slice begins. No toolchain upgrade performed.
