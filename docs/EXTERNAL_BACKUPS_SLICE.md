# Configured destination backup copies

Implemented 1 November 2026 under SPEC OPS-01, ARCHITECTURE backup contracts,
PLAN M1 and the implemented backup/restore portion of AC-P-11. Schema remains
v10. All development destinations are synthetic directories in the workspace;
physical separation and real removable-drive recovery remain unqualified.

`packages/pos_data/lib/external_backups.dart` is part of the local-backup library.
Admin explicitly reviews enabled/disabled and an existing absolute destination
folder. The immutable configuration event/request binds the reviewing Admin,
configuration revision, canonical path, destination marker and current restore
fence. Stale/conflicting reviews fail; Manager/Cashier calls fail before destination
access. Disabling works without the medium being attached. No PIN or bearer
session is stored for unattended work.

The application creates a dedicated `MunshiBackups-<shop-key>` container beneath
the reviewed folder. Its `target.json` has a random identity bound to the stable
application security-generation initial record. Each run requires that exact
identity; a reused drive letter, removed marker or substituted directory cannot
silently become the destination. Input paths must exist, be absolute and avoid
the application's data tree. Filesystem links are rejected through regular-file/
directory checks. The application does not recreate missing media or overwrite
an invalid existing marker. Unrelated files and all backup evidence are retained.

The startup/30-second app timer independently services local scheduling and
destination copying, including while locked. The first enabled copy is due
immediately, then 24 hours after verified completion. Downtime produces one
catch-up. Nothing runs after Munshi exits. Admin can also explicitly copy now.
Absent media is checked before creating extra local snapshots; errors remain
visible and retry after one minute. The reviewing Admin must remain active and
the restore fence must match; ordinary restore/repair pauses the old configuration
until reviewed again. No financial permission, live restore or pruning is added.

`local-backups/external-state.json` records the durable pending key and due/result
state. A process interruption resumes the same local source and destination key.
Caught failures retain incomplete evidence and schedule a fresh attempt. A lost
response after durable success does not erase that result. Clock rollback and
malformed metadata fail visibly.

Each job first produces a verified local snapshot through the existing service.
The closed canonical database and manifest are streamed in bounded chunks into
a new temporary folder on the destination. The application flushes writes,
validates exact checksums/schema/integrity/reconciliation and performs an actual
isolated application restore before publication. Rename publishes within the
same destination parent. After publication it validates and restores the retained
copy again before saving success. Existing published copies are never overwritten.
Status/timer rechecks validate the retained last-success file, so later corruption
or missing/wrong media cannot be concealed by an old success record.

The Windows backup page has explicit destination Save and Copy/verify controls,
path/status/last-test display and an attention message in the bottom strip.
Configuration alone is not copy success. It makes no claim that a different path
or drive letter proves a different physical disk. The live shop generation is
never replaced by verification; its restore authority remains fail-closed.

Actual SQLite tests use posted financial fixtures and production authentication.
They cover authority, stale/idempotent review, daily boundaries, missing and
changed media, damaged copies, every service fault, restart, actual ordinary
restore fencing, canonical copy validation and unchanged earnings/integrity.
Seven child processes terminate after review, pending intent, local source,
copying, validation, publication and durable result. Restart without login must
finish one source and one published verified destination copy. Partial evidence
is retained. Real Flutter repository tests exercise locked copies, unavailable
media, continued access, disable and Cashier denial; UI doubles cover interaction
separately. Inspected renders use installed Windows fonts, not native device tests.

Exact commands/counts/results are in STATUS slice 22. Still open: physical drive
separation, device disconnect/power loss on actual hardware, native interactive
qualification, realistic-history throughput, retention and live restore/repair
UI. Verification holds the serial writer lease and has not passed rush-hour
performance qualification. No real records, live migration or deployment occurred.
