# Retired-copy inventory across restore

This M1 slice implements SPEC OPS-01, ARCHITECTURE backup/retention/recovery and
the relevant AC-P-11 subset. It removes slice 25's blanket block on completed
cleanup when retirement provenance can be retained safely. E-10 protected restore
UI/facade is still separate; E-11 shop-facing repair remains disabled.

Under the application serial lease, `cleanup_cutover.dart` first refuses
unfinished, malformed, redirected or ambiguous cleanup evidence. For a completed
committed cleanup without an inventory receipt it verifies the exact plan,
authorization, retirement and completion request fingerprints and full audit
details in the current database. No newer audit or user rows are inserted into
the selected backup. It publishes a flushed immutable `inventory.json` alongside
the completed journal, bound to the exact plan and original shop security
identity outside the replaceable generation. An interrupted flushed
`inventory.pending` is validated and published on retry; mismatched/partial
material stays blocked and preserved.

Completed retirement is a historical filesystem fact, not renewed cleanup
authority. After restore changes the security fence, the receipt remains valid
for inventory accounting only. `RetentionCleanup._retired` combines matching
database audit and retained receipts; conflicting hashes fail closed. Original
local-backup request receipts are retained. Missing retired copies no longer
appear as unexplained failed backups, and the existing journal key protection
prevents recreation through old backup requests. Unknown files are never treated
as retired. Unfinished cleanup remains blocked; no fresh deletion is authorized.

`ApplicationDatabase.restore` reconciles before cutover. Explicit technical repair
only accepts already reconciled completed history and otherwise refuses; this
does not grant app repair authority. Test-only inventory and maintenance fault
callbacks permit genuine process termination without changing production rules.

The actual restore suite creates a verified backup, posts a later collection,
completes approved local cleanup, then restores the earlier database. It checks
the selected document history, absence of injected retirement auth rows, healthy
two-copy status, stale-session denial, retired-request rejection, restart and
integrity. Process exits interrupt inventory staging/publication and cutover
before/after generation installation and commit. A rolled-back restore needs a
new reviewed request; an installed request retry must retain subsequent postings.
Tampered inventory blocks status/cutover rather than silently accepting it.

Exact commands, counts and results are recorded in STATUS slice 26 and evidence.
All records and directories are synthetic. Native media loss, physical drives,
printers/scanners/drawers and realistic-history performance remain unqualified.
No real-shop restore, migration or deployment was performed.
