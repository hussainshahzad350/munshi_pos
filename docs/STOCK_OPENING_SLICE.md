# Protected original stock — M2 slice 36

The existing stock review now opens a durable original-stock entry/review flow
for current Admins and Managers. SPEC LG-11/LG-12 supplies this permission within
explicit Admin-reviewed limits. No illustrative cap is enabled automatically.
Admin separately reviews a maximum total inventory cost per opening for each
role. Cashier entry, cap configuration and pending-review access are denied.

`packages/pos_data/lib/stock_opening.dart` owns exact command validation, authority,
durable review, cap review, PIN challenge and posting. It uses existing immutable
`auth_requests`/`auth_events`, existing `auth_grants`/`auth_approvals`, canonical
`requests`/`documents` and the existing stock-opening source/movement/cache.
There is no schema or dependency change. The application remains schema v12;
the data tests also exercise the existing v10 contracts directly.

Entry requires product identity/name/base-unit snapshot, positive exact quantity,
explicit dimension-compatible unit, evidenced nonnegative total cost, valid
cutover date and a nonblank evidence note. kg/L convert exactly to g/ml; pc/g/ml
do not permit fractional base quantities. Blank cost never becomes zero. An
explicit evidenced zero is supported by the existing nonnegative original-stock
valuation contract; this does not enable zero saved selling prices.

Staging freezes the command under an actor-bound request and immutable audit.
Only one unresolved stock opening per actor is available. Its selected product
is recovered even when another product's action is opened. No draft is posted
automatically. Cancel closes an unposted intent; a saved outcome requires explicit
acknowledgement. A stale cancellation cannot silently acknowledge a newly saved
result. Restart requires a new authenticated session and fresh PIN for an
unposted review. PINs and bearer approval tokens never enter emitted UI state.

Approval is a fresh same-user PIN challenge bound to actor/session, the entire
review including display quantity/unit/note, request, financial/security revisions
and 30-second expiry. Posting rechecks active role, inclusive cost cap, product
snapshot, no previous movement in either bucket and ledger/cache agreement.
The writer callback is constructed inside this narrow use case and only accepts
the exact original-stock effect. It is not exposed through the UI repository.

Approval consumption, original source, stock movement/cache, canonical request,
financial audit, saved review and the cap/approval snapshot commit in one outer
transaction. A rollback leaves no consumed approval or partial opening. Retry of
an exact saved command acknowledges the original result even after later cap
changes; a different command under that key is rejected. Financial source and
consumed full-review approval are checked when resolving a saved result.
No money event, party liability, sale or revenue is created.

The Windows form uses separate quantity/unit/cost cells, explicit date/evidence,
review followed by PIN/save, a saved result and explicit cancellation/Done.
Admin limit changes have a separate review/save step. Inputs survive theme and
error rebuilds; lock disposes the form and clears the sensitive emitted review.
Stock already containing movements cannot receive another original opening.
Corrections, supplier receipt, expiry lots and counts remain separate work.

Evidence is in STATUS slice 36. Actual SQLite/Argon2id tests cover inclusive caps,
denials, stale financial/security approvals, expiry, exact units/cost, rollback,
lost response, concurrent replay, changed product, role revocation, cancellation,
immutable source rows and actual selected-backup restore. Nine actual process
exits cover staged, approval, document, stock/cache, audit, request, source and
before/after commit. Windows repository tests independently reopen before/after
commit and resolve one opening. Widget doubles and inspected Flutter renders
are presentation evidence, separately identified from those database tests.

References: SPEC STOCK-01/STOCK-02, UNIT-01, MONEY-01, LG-11/LG-12, OPS-01;
DATA_MODEL stock source/movement/cache and atomic requests/audit;
ARCHITECTURE approval/atomicity/recovery; DESIGN S30–S34/page 17;
partial AC-P-01/02/05/07/11. M0/M1/M2 are not complete. Realistic history/load,
interactive Windows scaling, printer/scanner/drawer, physical power-loss/drive,
installer and live-shop acceptance remain open. Synthetic data only.
