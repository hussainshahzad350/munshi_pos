# Consistent backup and recoverable restore

This partial M1 implementation addresses ARCHITECTURE's backup/restore contract,
SPEC's data safety requirement, PLAN M0/M1 recovery gates and AC-P-11. It does
not complete either milestone, production permissions, Windows UI or deployment.

## Backup format and validation

`packages/pos_data/lib/recovery.dart` uses the SQLite online backup API, including
committed WAL data, into a private staging folder. It closes the standalone
snapshot in DELETE journal mode, validates it, writes and flushes a versioned
manifest, then publishes the entire folder by rename. It never copies only the
main file of a live database. A failed partial folder is retained, not advertised
as a successful backup or used to overwrite an existing destination.

Format 1 has `shop.sqlite` and `manifest.json`, with creation time, byte length,
schema version/fingerprint, file SHA-256 and logical content SHA-256. Validation
requires regular files and rejects WAL/SHM/extra files. Logical fingerprints
include all current application tables, including immutable history, requests,
audit, money, source snapshots and stock caches. They remain stable when an
application reopen changes SQLite journal headers.

`RecoverySchema` is built from application-owned canonical SQL. It compares the
actual schema definition, not only `user_version`; runs SQLite integrity/FK
checks; checks every current posting/stock reconciliation view; and rejects
missing document request/audit provenance, negative customer dues, negative
money balances and over-refunded obligations. The initial adapter supports the
current v7 schema only. Older/future or altered schemas are rejected, rather
than silently converted during restore. A future version-specific upgrade flow
must take its own verified safety backup.

The subsequent optional v8 authentication slice now supplies explicit v7/v8
adapters and safety-backed startup upgrade. Ordinary v8 restore still requires
a v8 candidate. Its external security generation also invalidates old offline
Admin codes after restore/repair; see [authentication slice](AUTHENTICATION_SLICE.md).
The v7 tests below retain their original scope.

The checksum dependency `crypto: 3.0.8` was already transitively locked and
cached; it is now pinned directly (BSD-3-Clause). `dart pub get --offline`
resolved it without changing runtime dependency versions. Sources inspected:
[SQLite online backup](https://sqlite.org/backup.html),
[Dart crypto 3.0.8](https://pub.dev/packages/crypto/versions/3.0.8), and the
installed sqlite3 3.8.0 native backup API/implementation. Checksums detect damaged
files; OS access control and production restore authority remain separate gates.

## Cutover and recovery

The caller supplies an explicit owned data home. Only known database files are
allowed in `current/`; unexpected files are preserved and cause refusal. Fixed
generation paths and validated lowercase request IDs keep moves within that home.
An OS file lock serializes maintenance across service instances. No recursive
delete is used by the recovery service.

1. Validate the selected backup and its preview checksum; check mandatory request
   authority. Close all application connections and block new posting.
2. Publish the immutable request in `restore-pending/`. Copy and verify the
   candidate there; make and validate a consistent `safety/` backup of the old DB.
3. Flush/publish the intent before renaming `current/` to `previous/`, then move
   the prepared candidate into `current/`. Sidecars travel with their generation.
4. Reopen through the actual application adapter, close the verification reader,
   and recheck schema, reconciliation and logical contents. Publish the commit
   marker only after these checks succeed.
5. Retain the request, outcome, safety snapshot and old/rejected generations under
   `restore-history/restore-<request-id>/`. Return the verified outcome.

Startup runs recovery before opening or creating the active DB. Before commit,
it recovers old contents from the verified safety snapshot; after commit, it
verifies the installed candidate. A damaged committed candidate falls back to
the old snapshot. Rollback itself can be interrupted and resumed. Partial copies
and rejected generations are retained for inspection. A torn unpublished
metadata file cannot authorize moving the active database.

Repeated restore IDs with the same actor/reason/preview hash return their saved
terminal outcome, including `rolledBack`, without restoring again. Changed
payloads are rejected. A deliberate new restore attempt uses a new request ID.
Retrying a successful restore cannot erase later financial postings. Request
authority is checked on retries too; startup continuation of an already recorded
operation is automatic recovery. The mandatory callback is a seam for future
production authentication and approvals, not their implementation.

Ordinary restore requires a valid current v7 database so it can create a verified
safety snapshot. The later explicit repair path for a missing/corrupt active DB
is documented in `REPAIR_SLICE.md`; it preserves raw originals and finishes the
selected retained backup after durable intent. Old-version restore/migration,
scheduled backup retention, daily separate-drive copying and last-success UI
remain unimplemented. Archives/partial artifacts are retained;
there is no automatic purge policy. External-drive restore and power-loss/filesystem
durability qualification remain release gates. Actual tests cover process exit,
not loss of electricity or disk hardware failure.

## Application connection owner

`lib/application_database.dart` owns the persistent Drift connection and serial
queue. First-run creates a canonical empty v7 database in an explicit data home;
an initialized home with a missing DB is blocked instead of replaced with an
empty one. A lifetime application lock prevents a second owner. Queries/posting,
backup, restore and disposal are queued, so maintenance drains existing work and
later work receives the reopened connection. A pending unresolved recovery keeps
posting blocked. Disposal releases the connection and application lease.

Consumers must finish managed callbacks and must not retain DB connections or
query subscriptions outside them. This owner is ready for a Flutter bootstrap,
but no UI, system user-data path selection, installer, login, role caps or one-use
approval is claimed complete. Restore authority is mandatory with no permissive
production default. Tests inject synthetic authority and explicit temporary homes.
Startup and repair now use detached diagnostics for closed generations, because
even read-only SQLite validation can create WAL/SHM sidecars on a damaged source.
See `REPAIR_SLICE.md` for the preservation regression, fix and actual WAL tests.

## Actual verification

- `test/recovery_test.dart`: 125 database/filesystem assertions, live WAL and
  uncommitted exclusion, later writes excluded from saved history, independently
  expected financial/stock values, checksum/schema/ledger/cache/FK corruption,
  every restore exception phase, denied/stale request, unchanged unrelated files,
  actual connection close, OS locking, reopened-app failure, interrupted rollback
  and torn metadata recovery.
- `test/recovery_crash_test.dart`: 22 scenarios, 26 actual child exits across 21
  distinct backup/cutover/rollback boundaries plus damaged committed-candidate
  recovery. Every backup is actually restored; money, dues, stock and durable
  posting request identity are verified through Drift after recovery.
- `test/application_database_test.dart`: 24 assertions covering first-run, one
  owner, queued posting/maintenance, denial/retry, restart persistence, missing-DB
  refusal and startup after a real process exit with `current/` absent.
- Existing correction/waiver process suites rerun after the isolated worker helper
  gained optional worker-file support: eight and seven cases respectively.

Runner evidence is `Munshi_Codex_Handoff/evidence/m1_recovery.txt`,
`m1_recovery_crash.txt`, `m1_application_database.txt`, `m0_correction_crash.txt`,
`m0_waiver_crash.txt`, and final `m0_data_analyze.txt`. All test data is synthetic.
Only synthetic test cleanup recursively deletes, after checking the resolved
absolute directory remains beneath the workspace with the expected prefix.
