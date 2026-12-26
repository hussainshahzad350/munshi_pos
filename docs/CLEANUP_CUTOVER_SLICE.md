# Cleanup and restore cutover exclusion

The application serial owner now checks cleanup evidence before ordinary restore
or explicit repair, before calling authority or changing a generation. This
implements ARCHITECTURE recovery/retention, SPEC OPS-01 and the AC-P-11 subset.
`packages/pos_data/lib/cleanup_cutover.dart` is called by both maintenance entry
points in `application_database.dart` under the lifetime ownership lease.

Absent cleanup history is allowed. A fully rolled-back job must have matching
intent/result fingerprint, no commit marker, an empty staging directory and no
unknown evidence. Missing, malformed, linked, unknown or incomplete material
blocks cutover without deleting it. This does not execute cleanup or grant
restore permission. Committed cleanup, including completed purges, temporarily
blocks cutover until retirement inventory reconciliation is implemented; older
backups can omit those audit rows. This conservative limitation is intentional.

Actual tests use real posted financial fixtures, real verified backups, production
PIN authentication and failures at intent publication, moved-copy rollback and
durable cleanup commit. They exercise restore and repair refusal, clean rollback
reaching the existing authority callback, result tampering and preservation of
documents, party/money entries, stock movements/balances and recorded earnings.
No active generation is replaced during these refusal tests. Historical restore
and repair suites separately exercise successful cutover and interruption.

Owner decisions E-10/E-11, recorded 2 November 2026, approve an active-Admin,
fresh-PIN, exact reviewed healthy-database restore with reason and safety copy;
shop-facing repair stays disabled. This slice establishes the independent cutover
guard, not that protected restore facade or UI. Technical fixture authority is
not production permission. Real-shop restore/migration/deployment remains
unauthorized. Hardware and power-loss qualification remain open.

Exact commands and actual results are recorded in STATUS slice 25 and evidence.
Subsequent `RETIREMENT_RESTORE_SLICE.md` implements retained retirement provenance
and supersedes the temporary blanket block on fully completed committed cleanup.
Unfinished or ambiguous cleanup continues to block cutover.
