# Reviewed local backup cleanup

Implemented under owner-approved E-09, SPEC OPS-01/LG-11, ARCHITECTURE backup
retention and PLAN M1; covers the relevant AC-P-07/AC-P-11 subset. Schema remains
v10. The owner approved Admin-only, fresh-PIN cleanup; external deletion and
automatic pruning remain disabled.

The preview is still non-destructive. A separate review freezes at most 50 exact
local candidates, their database/content/manifest hashes, actor/session,
security/financial revisions and restore fence. The review lasts five minutes.
Apply rechecks live Admin authority, unchanged protection and files, then checks
the real PIN through production authentication/throttling. A 30-second action
deadline is checked again before commit. Changed authority, postings, bytes,
protection or session require a new review. PINs are not persisted.

`packages/pos_data/lib/retention_cleanup.dart` stages the exact folders under a
flushed same-home intent. Before durable commit, interruption restores originals;
after commit, restart finishes only the authorized purge. Fixed expected files
are hash-checked and deleted individually; unknown files, links, altered bytes
or ambiguous journals stop the operation and preserve evidence. Immutable
authorization/retirement/completion events and stable request keys prevent
duplicate submission and recreation through old backup requests. Original backup
receipts remain available for provenance and numbering. Financial postings and
the recovery fence are unchanged.

`apps/munshi_windows/lib/access_repository.dart` recovers cleanup before backup
timers and reports unresolved journals without disabling healthy database
access. `cleanup_review_view.dart` provides an explicit target review, obscured
fresh PIN and confirmation; the PIN clears before asynchronous submission.
The Cubit retains existing lock/epoch protections. UI doubles test presentation
only; separate real repository tests exercise startup recovery.

Evidence in `Munshi_Codex_Handoff/evidence/`: 163 real database/filesystem
assertions, nine crash scenarios with ten actual process exits (including a
second interruption during rollback), 37 preview and 56 manual-backup regression
assertions, clean data/Windows analysis, 37 Flutter tests and successful Windows
debug compilation. Ten visual tests include inspected light/dark review and
completion renders. Exact commands/results are in STATUS slice 24. These are
application tests, not handoff validation or native hardware qualification.

Only synthetic fixtures were deleted. Persistent retention policy, external-copy
cleanup, live restore/repair UI, physical media/power-loss and realistic-history
qualification remain open. A future live restore facade must settle pending
cleanup before cutover and reconcile retirement inventory afterward: restoring
an older database cannot silently authorize replay of a newer cleanup journal.
Changed restore fences fail closed; no force-delete recovery is provided.
