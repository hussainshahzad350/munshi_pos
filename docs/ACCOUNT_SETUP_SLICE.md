# Protected original account openings

Implemented 1 November 2026. This is the M1 Admin first-run account slice, under
SPEC ACCOUNT-01, CASH-02, LG-11, REPORT-01 and OPS-01. Relevant acceptance gates
are AC-P-05 (no second opening inflow), AC-P-07 (inclusive caps and stale/replayed
approval), and AC-P-11 (atomic posting, retry, upgrade and restore).

## Authority and financial effect

`packages/pos_data/lib/account_setup.dart` requires a live Admin session. No
opening limit is granted by default: an Admin explicitly reviews a maximum and
then confirms the exact account opening with a fresh PIN. The short-lived ticket
binds the actor/session, complete command, policy/security/financial revisions
and expiry. Authority is checked again when the ticket is consumed inside the
posting transaction. Broader Manager opening permissions are not implemented by
this first-run facade.

An opening records a specific cash/bank/wallet identity, provider where required,
name, amount, date, note and receiving flag. Integer paisa is used throughout.
This bounded prototype supports nonnegative original balances; it does not
invent an overdraft policy. Existing accounts without an opening display
“Not entered”; zero requires explicit entry. Accounts with movements or shifts
cannot receive a new original opening through this facade.

SQL `010_account_setup.sql` preserves the immutable opening source and reviewed
policy evidence. Metadata, one-use approval consumption, financial source,
opening ledger row, request result and audit commit together. Reconciliation
checks their agreement. There is no cash movement, shift count, stock effect,
customer/supplier balance, revenue or profit from this setup operation.
Posted openings cannot be edited or discarded.

## Application and restart behavior

The Windows Money accounts page reviews the cap, account and amount/date/note
before PIN confirmation. Whole monetary amounts omit `.00`. Domain rules remain
outside widgets. The authenticated repository holds the private session token;
PINs are cleared after submission and are never placed in intent files.

`account_request_journal.dart` flushes the original nonsecret command and actor
to `pending-account-opening.json` before approval/posting. A retry or restart
first queries the immutable committed request. A saved result is shown and its
intent archived; an unposted intent needs fresh approval. No background replay
posts money. Invalid intent files fail closed and are retained for investigation.
Another Admin cannot adopt the pending intent in this slice.

The original Admin may explicitly discard an unposted request with a reason.
Cancellation is audited in the database before its file is archived and blocks
the old key even if an unused approval exists. Cancellation cannot undo posted
history. A crash between the database decision and file archival is resolved by
querying that decision on the next authenticated load.

## Verification and limits

Actual SQLite/Argon2id tests cover inclusive limits, wrong PIN, effect/session/
revision/expiry mismatch (including expiry at consumption), eight concurrent
submissions, all nine posting faults, explicit zero, immutable history,
reconciliation, durable intent, restart and audited cancellation. Child processes
really terminate at the intent boundary and each posting boundary. Separate
v9→v10 upgrade tests preserve old financial/shop/security rows and distinguish
additive update from ordinary restore. Restore/repair still revoke recovery codes
under approved E-08.

Twenty additional actual v9→v10 upgrade process terminations cover preparation,
open DDL and cutover phases using `test/shop_crash_test.dart account`; restart
must retain all old financial/security rows and the unchanged update code scope.

Flutter tests include real repository/database before-commit and after-commit
restart cases; UI doubles are used only for interaction tests. Ten inspected
golden renders use installed Windows Segoe UI and Material icons. These are
Flutter renders, not native keyboard/scaling or printer certification. See
STATUS slice 18 and `Munshi_Codex_Handoff/evidence/` for exact run results.

Still unfinished: existing-account edits, broader role/user/policy management,
protected operational financial screens, backup scheduling/restore UI, native
interactive qualification and physical devices. No real records or deployment
were used.
