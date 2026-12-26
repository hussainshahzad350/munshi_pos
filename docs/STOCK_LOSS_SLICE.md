# Protected stock loss — M2 slice 37

The stock review now opens a bounded loss flow for ordinary saleable inventory.
Current Admins and Managers may use it within explicitly Admin-reviewed per-role
maximum loss costs. Cashiers cannot prepare, resolve or post losses. Production
starts with no grants. This follows SPEC LOSS-01 and LG-11/LG-12; no new owner
approval or automatic disposal policy is inferred.

`packages/pos_data/lib/stock_loss.dart` owns exact input, cost preview, durable
review, limits, PIN approval and posting. It uses existing immutable security
request/audit records and existing approval, loss source, financial request,
movement/cache and earnings contracts. Canonical schema remains v12, unchanged.
There is no dependency change. Direct data tests exercise the existing v10
contracts; real Windows repository tests use all twelve bundled migrations.

Input requires exact positive quantity, explicit supported unit, date, note and
reason: damaged, spoiled or missing. This slice does not implement expiry-lot
disposal, quarantine loss, disputed-claim stock or negative/provisional cost.
The wider schema's historical expired reason is not exposed as an eligibility
workaround while expiry work remains incomplete.

The service reads product name/base unit, current saleable quantity/total value
and immutable movement count in one transaction after union-key reconciliation.
The reviewed cost is exact weighted-inventory removal cost, with half-up final
rounding and full residual value drained by last-unit removal. The operator
cannot type a replacement cost or use selling price. Explicit kg/L quantities
convert to g/ml; both entered and base units remain in the frozen review.

Staging is durable and actor-bound, with one unresolved loss per actor. It never
posts automatically. Review freezes the full input, product, stock quantity,
value, movement version, loss cost and derived after-loss quantity/value.
Any later movement for that product invalidates the review, even if quantity
and value return to their earlier values. Product snapshot and cache mismatch
also fail. The operator must cancel and prepare a new review after stock changes.
The app's resume route resolves the original pending product first.

Fresh same-user PIN approval binds the full command, request, actor/session,
financial/security revisions and 30-second expiry. Live authority, inclusive cap
and stock snapshot are rechecked in the posting transaction. Approval consumption,
loss source, stock/cache, request, financial audit, saved review and policy snapshot
commit together. Saved recovery verifies the actual original loss quantity, cost,
base unit, reason, canonical request and consumed full-review approval.

Repeated saved requests acknowledge one result; conflicting keys fail. Unposted
cancellation and saved acknowledgement are explicit and different. A stale cancel
cannot silently acknowledge a newly saved result. Restart requires authentication
and fresh approval for an unposted review. The repository retains private sessions
and serial database ownership; no prototype callback is exposed to widgets.
PINs are cleared on submit and never enter emitted state. Lock removes the review.

The Windows form provides separate quantity/unit/cost columns, cost preview,
after-loss snapshot, reason/note/date, a separate PIN/save step and durable result.
Whole monetary amounts omit `.00`. Tables scroll when space is constrained.
After-loss values are snapshots for this loss, not a claim of current stock after
later postings. Actual stock can be refreshed through Stock review.

The cost appears once in `recorded_earnings.stock_loss_paisa`. No sale, money
event, supplier credit or presumed reimbursement is created. Independent actual
database assertions cover 500 g from 2,000 g/value Rs500 costing Rs125, preserved
1,500 g/value Rs375, and the final one-paisa drain from three low-cost pieces.
The ABA fixture records a separate real loss and accepted equal-cost receipt;
it is not an undocumented adjustment of the reviewed source.

Actual SQLite/Argon2id, snapshot/restore, nine abrupt process exits and Windows
repository before/after-commit recovery are distinguished in STATUS from widget
doubles and inspected Flutter renders. Initial test-fixture and layout failures
are retained; checks were fixed without removing rejection/overflow assertions.

References: SPEC LOSS-01, STOCK-01/STOCK-02, UNIT-01, MONEY-01, LG-11/LG-12,
OPS-01; DATA_MODEL loss/stock/atomic source contracts; ARCHITECTURE authority,
one writer, transaction and recovery; DESIGN S31-L/page 56. Partial
AC-P-01/02/07/09/11. M0/M1/M2 and full P-09 remain unfinished. Realistic history,
physical Windows scaling, printers/scanners/drawer, physical drive/power-loss,
installer and real-shop pilot gates remain open. Synthetic records only.
