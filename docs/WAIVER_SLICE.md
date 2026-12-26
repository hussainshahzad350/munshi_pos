# Noncash customer waiver

SPEC LG-09 / AC-LG-10: opening dues Rs5,000, actual collection Rs4,500 and
authorised waiver Rs500 leave dues zero. Only Rs4,500 is received. The Rs500
write-off is a separate loss, recognised once. Opening dues are not revenue.

`PositiveStockWriter.waiveCustomerDues` in
`packages/pos_data/lib/positive_stock.dart` requires positive integer paisa,
customer, reviewed reason and the injected live authority. It rechecks current
running dues inside the transaction; no invoice allocation is introduced. A
waiver cannot exceed dues or produce a customer advance. It appends one negative
`waiver` ledger entry, one source/snapshot, document, audit and durable request.
It does not add money, stock, paid expense or refund-obligation events.

The actual collection and the waiver are separate facts. If waiver authority is
denied, the already received Rs4,500 stays recorded and Rs500 remains due. A
failed waiver never pretends the money was not received. Duplicate retries of
the same request recover once; a different request must recheck the remaining
dues rather than reuse a stale preview.

Additive schema v7 (`sql/007_customer_waivers.sql`) preserves all earlier history
and requires exact source-to-ledger conservation. It rejects mutations, extra
ledger entries and any money/stock/refund event under a posted waiver. Direct SQL
also rejects a waiver that leaves negative customer dues. The immutable source
is `customer_waivers`; its generic v1 document envelope is not a money receipt.
Statements must show the waiver separately from actual Paid amounts.

The existing all-time `recorded_earnings` query gains `waiver_loss_paisa`, summed
once from waiver sources. Operating result subtracts that value once, using
`recordedOperatingResult`. This is not a completed period-filtered report/export.
Original closed cash counts remain unchanged because no money moves.

References: SPEC LG-09, LG-03, REPORT-01, MONEY-01; DECISIONS E-05; AC-LG-10;
AC-P-11 and the tested posting-authority boundary of AC-P-07. Synthetic Manager
callbacks are not production authentication/caps or one-use approval evidence.
Reversing a waiver, general write-off corrections and complete statements remain
unfinished. No new business policy is inferred.

`test/waiver_test.dart` verifies 94 assertions including the independent AC-LG-10 amounts in actual
Drift/SQLite, populated v6→v7 preservation, all-table rollback at each write,
lost response/reopen/retry, duplicate submits, eligibility/authority, SQL guards,
snapshots, unchanged cash close and once-only earnings. `waiver_crash_test.dart`
terminates a real child at each write/commit occurrence, then reopens and retries.
Python's DDL interruption test is separately labelled connection interruption.
`tools/check.ps1` records exact commands, results and exit codes in `evidence/`.

All data is synthetic. UI, production permissions, hardware and live cutover
remain separate gates.
