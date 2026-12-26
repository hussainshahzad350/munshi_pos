# Positive-stock database slice — 28 October 2026

This is a portable M0 prototype of the approved M2/M3 contracts. It does not
complete those milestones or bypass their authentication/UI/device gates.

## Implemented commands

`packages/pos_data/lib/positive_stock.dart` owns each transaction through Drift:

- `savePurchase`: immutable source quantity/total cost, with no inventory or
  supplier charge. Supports one ordinary product per source in this slice.
- `accept`: accepted quantity only; checks cumulative receipt against source;
  cumulative half-up allocation conserves source cost even across partial receipts.
  Posts accepted receipt, stock movement, cache, supplier charge, audit and request.
- `sell`: ordinary positive-stock lines for a named customer. Quantity uses exact
  base units; rate uses the separate displayed unit. Weighted-average removal
  snapshots COGS, with final-unit value exhaustion. Posts full customer bill charge
  and separate receipt plus one canonical named-account money event when paid.

Every command uses stable request identity and exact canonical payload comparison.
Authority is a mandatory injected callback evaluated inside the transaction; a
production login, caps, approval implementation and public UI are still absent.
There is no permissive production default. Test callbacks use synthetic actors.
Same connection serialises transactions; multi-writer topology is not certified.

## Deliberate unsupported boundaries

Only ordinary non-expiry stock, zero-freight/discount purchase sources, named
customers, no bill discount/tax/rounding adjustment and optionally one confirmed
bank/wallet payment up to bill total. Cash requires shift attribution and is
rejected in this prototype; unconfirmed electronic receipts, receive-disabled
accounts, incompatible units, insufficient stock, below-cost exceptions and
excess tender are rejected atomically. Walk-ins, splits, returns/refunds, counts,
claims, expiry lots, saved-price editing and negative-stock exceptions remain
separate required slices. These limitations are not changes to approved scope.

No product tracking setting exists yet, so no expiry-tracked catalogue may be
imported or offered through this writer. Lot eligibility remains blocked by E-04.
The absence of a UI or import endpoint prevents pretending that lot goods have
ordinary-stock support. A future catalogue command must explicitly enforce this.

## Schema/migration

`sql/001_foundation.sql` remains unchanged. `sql/002_positive_stock.sql` is an
additive transaction creating source, accepted receipt, sale/line/payment snapshot
tables with strict numeric ranges, unique links, over-receipt guard and immutable
history triggers. Direct SQL also blocks financial effects against a purchase
source. Receipt and sale reconciliation views check persisted components against
their document totals before the writer commits. `MunshiDatabase(..., positiveStockMigration: sql)` upgrades v1
to v2; legacy constructors stay on v1 and reject an unsupported newer database.
No real-shop data or legacy external application is migrated.

The new tables relate to v1's `receipt`/`sale` document kinds. Immutable audit
action identifies `purchase_source` versus `accepted_receipt`; each request and
source links to its own document. This is a technical mapping, not invoice-based
customer settlement or recognition of source invoices as payable.

## Requirement and acceptance mapping

- LG-05 / AC-LG-06: source has no effects; partial acceptance charges accepted
  cost only; later acceptance adds only the residual. No disputes are accepted.
- STOCK-01 / AC-P-02: 10kg at Rs250 +20kg at Rs280 yields 30kg, value Rs8,100;
  selling 3kg removes Rs810 COGS and leaves Rs7,290 inventory.
- LG-02 / AC-LG-02: named bill Rs900 paid Rs500 produces +900 and -500 entries,
  dues Rs400 and one money event. Current debt is not assigned to invoices.
- UNIT-01 / MONEY-01: distinct snapshot Unit/conversion/rate; no floating business
  arithmetic, numeric range/precision enforcement in core and SQL.
- LG-08 / AC-P-11 / historical regression 10: document, receipt, sale and payment
  history are immutable; renamed product/customer/account does not rewrite them.
- AC-P-04/07/11: live authority callback and account receiving state, atomic
  rollback at document/stock/ledger/money/audit/request/precommit boundaries;
  lost response/reopen/retry, request payload conflict, fresh concurrent duplicates,
  competing stale carts and final inventory reconciliation.

`test/positive_stock_test.dart` tests the actual Dart/Drift repository.
`test/test_upgrade.py` independently tests preserved v1 history, strict immutable
upgrade behavior and close-without-commit at DDL boundaries. Those migration tests
are connection interruption tests; process-crash evidence comes from the separate
child-process posting suite. Production backup/swap restore is still unimplemented.

Full shop-day JSON currently passes domain tests only. Its cash/shift, collections,
returns, losses and owner operations are not yet all persisted commands. Do not
describe the complete worked day as a database test until those commands exist.
