# Supplier identity creation — M2 slice 39

Owner E-15 explicitly approves active Admin/Manager supplier creation. Cashiers
cannot stage, create or resolve these drafts. This creates an identity only;
opening balance, stock, payment and financial caps remain separate actions.

`packages/pos_data/lib/supplier_creation.dart` validates a stable supplier request
ID and trimmed 1–160-character name without control characters. The supplier ID
is the request ID. Names retain case and Unicode; different IDs may share a name.
There is no silent merge, reassignment or conversion of an existing customer.
The review shows the new identity ID so equal names remain distinguishable.

One durable actor-bound unresolved draft is retained in immutable security
requests/audit. Staging never creates the supplier automatically. Separate Create
commits the supplier row, saved request and creation audit in one transaction.
The data service rechecks current active role at each boundary. Duplicate requests
return the original identity; a changed payload or another actor cannot reuse the
key. A conflicting existing party ID fails and preserves that party.

The creation result contains only ID/name. A current balance requires a separate
ledger read; creation never returns an invented opening balance. The supplier
list's recorded zero follows from no recorded entries and does not mean an
original opening was reviewed or that external dues were verified.

Before-commit failure rolls all creation effects back. Lost after-commit response
and restart resolve the saved outcome without a second supplier or audit. A saved
outcome remains until explicit acknowledgement. Cancellation closes an unposted
review without deleting evidence; a stale cancellation cannot silently acknowledge
a committed result. Current authentication is required after restart/lock.

The Windows form adds one name field, separate review/Create, saved Done and
explicit cancel. Inputs survive theme/error rebuilds; sensitive draft state clears
on lock. Returning to suppliers refreshes the retained list filter/page. The
repository retains private sessions and the serial database lease. Widgets do not
write SQL or receive generic prototype posting callbacks.

Schema remains v12 and dependencies are unchanged. Existing party identities,
financial requests, ledger, money, stock and grants are untouched by creation.
Actual SQLite/Argon2id tests cover role revocation/relogin, request conflicts,
rollback, duplicate/lost response, cancellation, equal-name distinct IDs, customer
collision, unchanged financial tables and reopen. Six actual process exits cover
staging, supplier row, saved request, audit and before/after commit. Windows
repository tests independently reopen before/after commit, then resolve exactly
one supplier with no financial effects. Widget doubles and rendered images are
presentation checks, distinct from those database tests.

The first native test launch was not executed because automatic approval review
hit a usage limit. On the user's next continue, normal automatic review allowed
the same authorised synthetic checks. This was not treated as a passed test or
bypassed; actual completed results are recorded in STATUS slice 39.

References: E-15; SPEC SCOPE-01, LG-05/06, LG-11/LG-12; DATA_MODEL supplier
identities/atomic requests; ARCHITECTURE authority/transaction/recovery; DESIGN
S60–S62 and the established form components; partial AC-P-07/11. Financial
opening/payment/purchase acceptance, claims/returns, realistic history and native
device/release/pilot gates remain open. Synthetic data only.
