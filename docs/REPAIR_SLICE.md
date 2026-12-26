# Explicit repair from a verified current-schema backup

This partial M1 slice implements the missing/corrupt active-database case left
open by the ordinary restore foundation. It follows SPEC OPS-01, ARCHITECTURE's
recovery requirements, PLAN M1 and AC-P-11. It neither changes financial policy
nor grants production permission to a role. All development records are synthetic.

## Request and eligibility

`RestoreRequest(..., repair: true)` binds ID, actor, reviewed reason, explicit repair
mode and selected backup file SHA-256. `RestoreCoordinator.repair` and
`ApplicationDatabase.repair` are separate entry points from ordinary restore.
Authority is mandatory and rechecked on retry. A healthy current database is
refused here; its existing ordinary-restore flow retains a verified old snapshot.
Older/future positive schema versions require a version-specific adapter, not
automatic classification as corruption. Empty/version-zero, missing, physically
corrupt and current-v7 reconciliation failures can use explicit repair.

The application owner supports repair after startup failed, with the same
lifetime ownership lease and serial queue. Failed startup does not create even
an empty `current/` folder in an initialized missing-generation home. A durable
repair-required marker also blocks empty-database creation after early repair
interruption. Pending/unavailable repair leaves database access blocked.

## Preserve before installing

After candidate validation, exact preview-hash matching, authority and connection
closure, repair captures a forensic inventory of the old generation: absence or
known SQLite filenames, byte sizes and SHA-256 values. Unknown files and links
cause refusal. It retains a separate complete, validated copy of the selected
backup under `repair-candidate/`. This copy is independent of the installed file.

Intent is published only after that retained candidate and forensic manifest are
complete. The old generation then moves to `previous/` without opening it for
write. Missing generation is recorded explicitly. The selected candidate is
staged, verified, installed and reopened through the application adapter. Logical
contents and reconciliations are rechecked before committing. Archives retain
the original bytes, forensic manifest, candidate, request and outcome. An invalid
original is never called a verified safety backup.

## Diagnostic isolation

SQLite read-only opens can create or change WAL/SHM sidecars; this was observed
by the initial byte-preservation regression. `RecoverySchema.inspectClosed`
now copies all existing main/WAL/SHM/journal files from a **quiescent** generation
into a private diagnostic directory and probes that copy. Startup and repair
preflight use this path. Original files remain byte-for-byte unchanged if they
fail validation. Committed WAL is included rather than ignored.

This is a diagnostic copy of a closed generation, not a replacement for the
online backup API used on a live DB. The caller must own/quiesce connections.
Diagnostic cleanup checks the resolved directory is a generated child of the
explicit data home, checks regular allowed filenames, removes only those private
files and deletes an empty directory without recursive deletion. Unrecognized
files cause preservation/refusal. References:
[SQLite WAL read-only behavior](https://sqlite.org/wal.html#read_only_databases),
[SQLite URI options](https://sqlite.org/uri.html).

## Restart semantics

Before durable repair intent, interruption aborts the attempt and preserves the
unavailable original. A saved `rolledBack` outcome here means the attempt was
aborted, **not** that the old database became usable. Posting stays blocked. A
deliberate new reviewed attempt uses a new request ID. Torn unpublished metadata
and partial candidate copies cannot authorize installing a partial/empty DB.

After intent, recovery finishes the approved retained backup. It cannot roll back
to known-valid old data because the source was already unusable. It revalidates
the retained candidate and forensic manifest, verifies or preserves the original,
installs/reinstalls the selected contents, reopens and commits. This works after
another process exit during recovery and when an installed candidate is damaged.
If retained recovery data itself is invalid, startup refuses to open the active
file and preserves all artifacts for recovery from verified material.

Completed request retries return the saved outcome without another replacement,
including after subsequent actual financial postings. Changed reason/hash/mode or
actor context is not silently accepted. Normal request JSON omits the repair
field, retaining compatibility with existing ordinary-restore request records.

## Actual checks

- `test/repair_test.dart`: 189 database/lifecycle assertions for missing DB/folder,
  empty/physical/cache-invalid originals and raw WAL/SHM/journal preservation;
  denial, stale hash, explicit mode, healthy-source and old/future version refusal;
  all ten exception phases; abort versus finish-forward; reopen failure; invalid
  retained candidate; torn metadata/copy; once-only retries and later receipts.
- `test/repair_crash_test.dart` / expanded `recovery_worker.dart`: 27 scenarios and
  32 actual process exits across fifteen repair/recovery boundaries. Both missing
  generation and damaged sidecars are exercised. Actual Drift postings, balances,
  stock and durable request identity are checked after restart. A healthy source
  left with committed WAL is refused as repair and starts with its correct dues.
- Existing ordinary restore suites remain separate: 125 recovery assertions,
  22 scenarios/26 process exits and 24 database-owner lifecycle assertions.
- `test/repair_fixture.dart` uses synthetic source mutations only; cleanup shares
  the existing resolved-workspace/prefix guard. Final analyzer is clean.

Evidence: `Munshi_Codex_Handoff/evidence/m1_repair.txt`, `m1_repair_crash.txt`,
`m1_recovery.txt`, `m1_recovery_crash.txt`, `m1_application_database.txt` and
`m0_data_analyze.txt`. No handoff-validation result is counted as a database test.

No production login/caps/one-use approval, old-schema restore/upgrade, scheduled
retention/external copy, Windows UI or deployment is completed by this slice.
Physical drive failure, power-loss and actual device qualification remain gates;
process termination and simulated torn/corrupt files do not certify those cases.
