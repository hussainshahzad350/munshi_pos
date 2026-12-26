# Wrong-customer standalone collection correction

This E-05 slice implements SPEC LG-08 and AC-LG-09 for a standalone collection
whose full retained value was applied to dues. It restores the original customer's
dues and applies the same amount to the reviewed target customer's current dues.
The target must have sufficient live dues. Original excess/refund cases, checkout
receipt correction, repeated correction chains and wrong amount/account correction
remain unsupported. Rejecting these cases does not settle their policies.

Example: A owes Rs500, B owes Rs600. A collection of Rs300 actually belongs to B
but was recorded against A. Before correction A owes Rs200 and B Rs600. After
correction A owes Rs500 and B Rs300. Actual cash stays Rs300, and the original
collection's tender/change, source account, money event, shift and dates remain
unchanged. No physical refund, new receipt, stock or earnings event is posted.

`PositiveStockWriter.correctCollectionCustomer` in
`packages/pos_data/lib/positive_stock.dart` rechecks authority and live balances
inside one transaction. Two signed correction entries and an immutable source
record link to the original collection and its canonical money event. The
document has kind `correction`, the reviewed reason and `reverses_id` provenance.
The original customer name and target name captured here are labels reviewed at
correction time; no historical name is fabricated. Request/payload equality,
source uniqueness and reversal uniqueness protect against duplicate correction.

Additive schema v6 (`sql/006_collection_corrections.sql`) preserves all v1–v5
history. Direct SQL guards require exact two-party conservation, an eligible
fully applied original collection, correct source/money/reversal links and no
new physical-money or stock movement. After posting, no extra correction entry
may be appended under that document. Mutation/deletion is rejected.

For an already closed cash shift, a separate `closed_shift_correction` authority
callback receives the exact original event/account/shift/close, parties, amount,
date and reason. The approved close ID is saved as provenance. Closing an open
shift later does not retroactively label an earlier correction as post-close.
The immutable count and expected balance remain unchanged.

`collection_attribution` presents the effective customer against the single
original money event while retaining original customer and correction references.
`closed_shift_collection_corrections` lists subsequent corrections separately.
These are data queries, not completed statement/cash-book UI or date-filtered
reporting. Statement corrections must remain separate from actual Paid amounts.

References: SPEC LG-08/09, LG-03 no customer advance, MONEY-01; DECISIONS E-05;
AC-LG-09; AC-P-11 and the authority boundary of AC-P-07. Full production login,
caps and one-use approvals remain unimplemented; synthetic callbacks only test
the posting contract. No claim that all E-05 requirements are complete.

`test/correction_test.dart` checks 111 actual Drift/SQLite assertions: populated
v5→v6 row preservation, independent dues/cash results, every logical write
rollback, stale target dues, denied authority, exact closed-shift payload,
lost-response/reopen, concurrent duplicate retry, original row preservation,
direct SQL rejection, reviewed-name snapshots, electronic receiving Off and
open/closed-shift attribution. `test/correction_crash_test.dart` kills a child
process at all eight write/commit boundaries and retries after reopen. The
Python upgrade interruption test separately checks DDL rollback, not a real
process crash. Exact command/exit evidence is recorded by `tools/check.ps1`.

All data is synthetic. No live records or real device qualification is involved.
