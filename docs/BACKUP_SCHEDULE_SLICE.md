# Reviewed automatic local backups

Implemented 1 November 2026 under SPEC OPS-01, PLAN M1 and the implemented
backup/recovery portion of AC-P-11. Schema remains v10. No old SQL, financial
posting rule or permission cap was changed.

The Local backups page has an explicit Admin schedule review: enabled/disabled
and 15, 30, 60 or 240 minutes. Thirty minutes is only the initial editor choice;
it is not enabled or approved until Save. Settings commit as an immutable
`backup_schedule` security event plus an idempotent request result, using existing
authentication tables. Review binds actor, current configuration revision and
the active external security generation. Stale reviews and changed request reuse
fail. Cashier/Manager configuration calls fail in the real repository/service.

`backup_schedule.dart` is a part of the local-backup library. Its unattended
entry point can only execute the latest reviewed local-backup configuration.
It checks that the reviewing user is still an active Admin and that the external
restore/repair fence matches. It has no arbitrary actor/authority callback,
live-restore, financial posting or pruning capability. No PIN/session is saved
for unattended work, and timer work never refreshes authentication sessions.
After an ordinary restore/repair or loss of the reviewer's Admin access, the
schedule pauses for a current Admin to review it again. This is a fail-closed
engineering implementation of reviewed configuration, not a new recovery power.

The repository checks on application startup and every 30 seconds while Munshi
is open, including while locked. There is no Windows background service; nothing
runs after the application exits. The first enabled run is immediately due.
Success schedules the next run from completion. Downtime produces one catch-up
run, not a burst of historical interval jobs. An in-flight timer guard and the
application's serial lease prevent duplicate/concurrent work.

`local-backups/schedule-state.json` is flushed through atomic rename before and
after a run. It records due time, sequence, pending random request, attempt,
success and result. Process death resumes the pending key, preserving one logical
snapshot. A caught failure retains evidence and retries with a fresh key after
one minute. A durable success survives a lost response. Missing state creates a
fresh request rather than reusing a completed snapshot key. Malformed state is
retained and fails visibly. A clock earlier than the durable observed time pauses
execution; no snapshot is falsely marked current because of clock rollback.

Every automatic backup uses the same real isolated application restore and
canonical integrity/reconciliation checks as manual backups. Completed snapshot
status can update the open Admin backup page without touching a session. The
bottom strip shows automatic last-test time or an attention message; the
separate-drive warning stays present. Neither a job firing nor a file existing
is reported as verified recovery.

Actual financial SQLite fixtures exercise synthetic-clock cadence, logout,
concurrent ticks, restart/catch-up, exceptions, corruption and an actual ordinary
restore that fences the old schedule. Four child processes really exit after
configuration, pending intent, backup completion and result persistence. Restart
requires no logged-in user and must retain one verified snapshot and unchanged
earnings. Real Flutter repository tests check locked execution, restart catch-up,
disable and Cashier denial. UI doubles test explicit Save and failure visibility;
inspected renders cover settings and light/dark failure states. Exact counts,
commands and results are in STATUS slice 21 and evidence logs.

Daily configured-destination copies were subsequently implemented in
`EXTERNAL_BACKUPS_SLICE.md`, using synthetic directories without physical-drive
certification. Still unfinished: retention,
live restore/repair UI, realistic-history performance and native/device/power-loss
qualification. Serial verification may delay other queued work on large data;
no rush-hour performance claim is made. All development records were synthetic.
