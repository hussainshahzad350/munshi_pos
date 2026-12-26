# Equal-price linked exchange contract

This M0 E-05 slice supports one original line (including cumulative partial
quantities) exchanged for one or more different products with the same total
net selling value. It supports ordinary positive stock, named customers and
saleable/quarantine returned condition. No money changes hands. Unequal-price,
same-product, missing-bill and negative-stock exchanges remain unsupported.

`PositiveStockWriter.equalExchange` in `packages/pos_data/lib/positive_stock.dart`
freezes the replacement draft before awaiting, derives the customer from the
original sale, and requires the injected live authority for the exchange and
both child commands. Production login, configured caps and one-use approval are
still unimplemented. A callback accepting a synthetic Manager is test authority,
not production permission evidence.

The replacement is charged and the original return credited within one outer
SQLite transaction. Equal credit must offset the full replacement charge, so
pre-existing dues are unchanged and no temporary refund/advance is committed.
An unrelated refund obligation is never spent. Original net/COGS allocations
use cumulative shares; replacement COGS uses its own live weighted average.
The original date, customer and price/cost snapshots are preserved.

Example: original selling price Rs100, cost Rs60; replacement selling price
Rs100, cost Rs80. Net revenue is unchanged; net COGS rises Rs20 and recorded
margin falls Rs20. Neither a second receipt nor a physical refund is recorded.

Additive schema v5 (`sql/005_equal_exchange.sql`) records immutable original-return
and replacement links plus explicit zero settlement. Its reconciliation/insert
guard rejects different customers, unequal totals, paid replacements, money
events, new refund obligations and same-product replacement. The posting writer
also reconciles the existing child stock, sale and return effects before commit.
Each child has a deterministic request identity, audit and document, but its
nested transaction releases only a savepoint. Only the parent may signal an
after-commit boundary. Thus a crash after either child returns must still roll
back both until the outer transaction commits.
Before a new exchange writes either side, it rejects pre-existing documents
using either internal child request ID. It cannot adopt a previously posted
standalone sale/return and falsely describe those effects as one atomic exchange.
A retry of the committed parent recovers its saved result before this check.

References: SPEC LG-04/LG-08, STOCK-01, MONEY-01, UNIT-01; DECISIONS E-01/E-05;
AC-P-11; historical integrity regressions 3, 6 and 8 (equal price/different cost).
This does not satisfy all E-05 correction or exchange acceptance requirements.

Verification commands (from `packages/pos_data`):

```text
dart run test/exchange_test.dart
dart run test/exchange_crash_test.dart
dart analyze
```

`exchange_test.dart` compares all table contents after every injected logical
write failure, then checks lost response/reopen, eight duplicate submissions,
immutability, partial returns, quarantine, over-return and independent financial
expectations. `exchange_crash_test.dart` kills a real child process at every
repeated write boundary, including both child savepoint releases, then reopens,
checks commit visibility and retries twice. Python `test_upgrade.py` separately
checks schema preservation and interruption at every v5 DDL boundary. The latter
is connection interruption evidence, not process-crash posting evidence.

All data is synthetic. No Flutter screen, production authority, printer or real
shop workflow is certified by these checks. E-04 expiry eligibility is pending.
