# Protected manual local backups

Implemented 1 November 2026 under SPEC OPS-01, ARCHITECTURE backup/migration
contracts, PLAN M1 and AC-P-11. This slice implements manual local creation,
actual isolated restore verification and last-success visibility. Automatic
scheduling was added in the subsequent `BACKUP_SCHEDULE_SLICE.md`. Retention,
physical separate-drive qualification and live restore remain unfinished.
Configured-destination setup/copy now has its own `EXTERNAL_BACKUPS_SLICE.md`.

`packages/pos_data/lib/local_backups.dart` runs under ApplicationDatabase's serial
lease and authenticates a live Admin session before reading status or creating a
backup. Cashier/Manager calls are rejected. It uses the existing SQLite backup
API and canonical BackupStore manifest/checksum/schema/integrity/reconciliation
validation; it never copies a live WAL database as an ordinary file.

Data stays beneath the application's data home:

- `local-backups/snapshots/`: published snapshot folders containing exactly the
  canonical database and manifest.
- `local-backups/records/`: flushed request/actor/sequence/state records, separate
  from snapshot contents. These contain no PIN or bearer session.
- `local-backups/restore-tests/`: isolated application homes for actual restore
  tests. Successful probes are removed after guarded path verification; failed or
  interrupted probes and unpublished snapshot evidence are retained.

The request key is hashed for path construction. Its initiating Admin is bound
to the record, so another Admin cannot adopt it. A retry reuses the published
snapshot instead of capturing later shop activity under the same request.
Interrupted/failed requests do not count as verified. A durable success is not
erased by a subsequent lost response. Nothing is automatically pruned.

Verification starts a separate application database in an isolate and restores
the snapshot through the real RestoreCoordinator. Its narrowly bound internal
authority permits only that candidate/hash and isolated verification request.
After real application reopen it checks canonical content hash, integrity and
foreign keys. The retained source is validated again before recording success.
The active generation is never replaced; its live restore callback remains
fail-closed. E-08 revocation happens only in the isolated test home's security
generation, leaving the active recovery-code scope untouched.

Status uses recorded sequence rather than wall-clock ordering and revalidates
retained files. A damaged latest snapshot loses verified status while a previous
valid copy can remain visible. Invalid request records fail closed and remain
available for investigation. A damaged published snapshot is not overwritten;
the Admin can explicitly start a new backup after an error. After restart an
unverified attempt is shown honestly, and a fresh explicit action can create a
new request; the backend can also retry the original key.

The Windows Local backups page shows the location, last verified/attempt UTC
times, incomplete/failure state and explicit create/recheck controls. The bottom
strip shows checked last-success information on the page and when returning to
the workspace. Both retain the separate-drive warning. The app never labels
same-PC snapshots as protection from loss of the PC. No live restore action is
exposed by this page.

Actual SQLite tests use posted financial fixtures and production Argon2id. They
check isolated application restore, active content/security-generation
preservation, role denial, every service fault, lost responses, stable retry,
restart and damaged-file detection. Four child processes actually terminate at
intent/snapshot/restore-test/result boundaries. Flutter tests separately exercise
the real authenticated repository and UI-double interactions; six render tests
include four new inspected backup images. These are not native hardware tests.

See STATUS slice 20 and evidence logs for exact commands/results. Larger-history
performance, retention, physical external-drive restore,
native interactive qualification and power-loss certification remain open. No
real-shop data or deployment was used.
