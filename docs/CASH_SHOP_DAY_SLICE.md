# Cash, controlled money operations and persisted shop day

28 October 2026. This expands the portable M0 database prototype; M1–M6 release
and UI/authentication/hardware gates remain open. Synthetic data only.

## Cash and collection contracts

`004_cash_collections.sql` upgrades v3 to v4 in one transaction. It copies existing
refund obligations/payments without changing values or timestamps, replaces their
tables with broader document provenance, and restores immutable guards/views.
Foreign keys remain enabled. Return refunds retain their source; customer
collections can now create excess obligations without fabricating a return.

The same mandatory-authority transaction writer now supports:

- One-time money-account and stock cutover openings, distinct from profit.
- One open shift for the single pilot register, tied to an actual cash account.
  Opening count records an observation; it never adds money. Immutable openings
  and closes determine live shift state; no editable status rewrites history.
- Running-account collection with exact account, actual tender/change/retained,
  applied receivable and excess obligation. Electronic collection needs manual
  confirmation and cannot invent cash change. Receiving state is checked at commit.
- Cash checkout with saved tender/change/retained snapshot and actual shift ID.
  Full customer charge plus separate receipt still posts once. Walk-ins, splits
  and checkout excess settlement remain unfinished; collection excess is supported.
- Immutable close expected/count/difference/reason, with one separately classified
  `cash_variance` money event when nonzero. A second live authority check receives
  the exact expected/count/difference before adjustment. This is a mandatory
  callback contract, not a shipped PIN, role-cap or one-use token implementation.
  Denial rolls back the whole close; a retry returns the original committed close.

SQL rejects new cash money events without a matching open shift. Electronic events
retain actor/time/source without claiming a drawer movement. Old historical rows
are preserved, not silently assigned to a fictional shift. All newly posted v4
money events retain original account-label snapshots; older snapshots stay in
their original sale/refund source tables rather than guessed historical labels.

## Remaining worked-day commands

Controlled source methods post paid expenses, supplier payments including advance,
owner withdrawals, completed transfers with paired legs and separate paid fee,
and explicit ordinary-stock loss at weighted-average cost. Loss has separate
quantity/base Unit/reason/cost, never lost selling revenue. No expiry-triggered
automatic disposal or supplier reimbursement is invented.

Supplier signed entries subtract actual payments once. The technical v1 ledger
role `receipt` is a signed settlement entry for either party kind; the immutable
`supplier_payment` source identifies the outflow. It is not a customer collection
or operating expense. Owner withdrawals likewise affect money without expenses.
Transfers require distinct accounts, confirmed completion and reference; pending
transfers cannot be posted as incoming money. Fee is a separate linked paid expense.
Every transfer money leg has a separate canonical ID inside the same transaction.

The v4 `recorded_earnings` view separates sales, historical net COGS, loss, paid
expenses and cash variance. It is a narrow all-time prototype report: date-filtered
reporting, waivers, negative-stock settlements and full financial corrections are
unfinished. Do not claim a complete reports module from this view.

## Actual verification

- `cash_test.dart`: cash cannot post without/open/after wrong or closed shift;
  tender/change/excess, confirmed electronic receipt, refund, close rollback,
  denied variance authority, duplicate close, preserved count and carry-forward.
- `returns_test.dart`: original return/obligation/payment/party rows compare
  unchanged across v3→v4; FK check and immutable/refund guards remain effective.
- `test_upgrade.py`: v4 fresh upgrade and close-without-commit at each DDL boundary,
  foreign keys enabled throughout. These are connection interruption tests.
- `cash_crash_test.dart`: 19 real child-process exit/reopen/retry cases for shift
  opening, cash collection with excess and closing variance; cash, dues, refund
  residual, canonical money and reconciliation match once after recovery.
- `shop_day_test.dart`: reads independent `fixtures/shop_day.json`, executes all
  11 events as actual application/database commands, compares every state field
  after each event, injects each implemented logical write boundary, verifies no
  partial rows, loses commit response and reopens/retries every event. Ending rice
  is 27kg/value Rs7,293.86; cash Rs3,290, JazzCash Rs600, customer dues Rs3,100,
  supplier payable Rs3,600. Net sales Rs600, net COGS Rs536, gross profit Rs64,
  loss Rs270.14, paid expense Rs100 and shortage Rs10 yield loss Rs316.14.
- `money_ops_test.dart`: Rs1,000 transfer plus Rs20 fee yields source -1,020,
  destination +1,000 and expense 20; rollback separately at each leg; no unpaid
  expense, no overdraft, supplier advance once, drawings excluded from expenses,
  duplicate request protection and original account label after rename.

Full worked-day **database** evidence now exists. It does not certify physical
printing, crash recovery for every unimplemented workflow, production permission
security, backup/swap restore or the entire POS. Expiry E-04 remains pending;
lots, counts, claims, linked exchanges and negative-stock settlement workflows
remain incomplete. No real records or live-shop migration/deployment is authorised.
