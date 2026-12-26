# Non-destructive retention preview

Implemented 1 November 2026 under ARCHITECTURE backup retention, SPEC OPS-01,
PLAN M1 and the implemented backup/integrity subset of AC-P-11. Schema stays v10.
This slice has no delete, apply or policy-save operation. Its count/age values
are hypothetical inputs, not approved or enabled retention policy.

`packages/pos_data/lib/retention_preview.dart` authenticates a live Admin inside
the serial application lease. Manager/Cashier calls fail. It scans only direct
children of managed local snapshots and the currently eligible configured
destination, using known canonical schema adapters and fresh checksum/integrity/
reconciliation validation. It does not traverse unknown directories or links.

The preview proposes retaining the newest N verified copies per location and
copies inside an age window, with N at least two. The UI initially offers 7/30
as editable preview inputs; nothing is saved or run automatically. A copy can
be a candidate only when its completed verification provenance matches its
canonical bytes, it lies beyond both hypothetical limits, and no protection
applies. Age uses the later of recorded verification and manifest creation time;
an exact age boundary is old enough, but future timestamps are protected.

Protection includes newest verified copies, a verified backup for the current
app schema, pending local/automatic/external request keys, and the current
destination success. Without a verified current-schema copy in a location,
nothing there becomes a candidate. Malformed/ambiguous provenance or pending
restore/repair material blocks candidate reporting conservatively. Unknown,
partial, damaged and unproven material is retained. Active data, security fences,
restore history, upgrade safety material and probe evidence are excluded.
Unavailable or unreviewed external destinations are not recreated or scanned.

Existing local request receipts provide per-copy verification provenance.
External copies previously had only a last-success record. New successful
destination jobs now write a flushed per-copy proof under
`local-backups/external-results/`, binding request, destination/marker, source
sequence, database/content hashes and actual verification UTC time. This happens
after the retained destination was actually restored and validated and before
the job success record. Retry checks an existing proof rather than changing its
verification age. Older copies without this proof stay protected; the preview
never invents historical verification or retroactively marks them completed.

The Windows backup page opens a separate Admin retention preview with explicit
Generate, count/age selectors, a candidate/keep table and reasons. Changed inputs
hide the old report until generated again. The result is a point-in-time proposal;
it carries no deletion authority and cannot be applied as a stale cleanup plan.
All new labels are separate strings. Render inspection found a low-contrast
focused floating label in dark mode; a muted semantic label color and contrast
regression corrected it.

Actual SQLite and filesystem tests create real restored local/destination
snapshots, then check age boundaries, newest/pending protection, corrupt/unknown/
recovery exclusion, missing proof, missing media and role denial. Hashes prove
preview leaves backup/provenance bytes unchanged; posted earnings remain
unchanged. Eight actual destination crash/restart cases include the new gap
between durable proof publication and job success. Real Flutter repository tests check no file changes,
restart and Cashier denial; UI doubles cover presentation only. Two inspected
retention goldens and updated navigation references are Flutter renders, not
native/hardware certificates. Exact commands/results are in STATUS slice 23.

Subsequent owner-approved local application is documented in
`RETENTION_CLEANUP_SLICE.md`; preview alone remains non-destructive.
Still unfinished: external deletion and persistent policy, live
restore/repair UI, realistic-history performance and physical device/drive/
power-loss qualification. No real records, deployment or real-record migration
was performed. Future cleanup must revalidate authority, files and protection
inside its own recoverable operation rather than trusting this report.
