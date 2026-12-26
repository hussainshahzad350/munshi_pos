# Protected healthy-database restore

This data-service slice implements owner-approved E-10 under SPEC OPS-01/LG-11,
ARCHITECTURE recovery, PLAN M1 and the relevant AC-P-07/AC-P-11 subset. E-11
shop-facing repair remains disabled. No Windows restore screen is enabled yet.
Schema stays v10; this adds no financial arithmetic or historical SQL changes.

`ProtectedRestore` in `packages/pos_data/lib/protected_restore.dart` is part of
the application-owner library so it can hold one serial maintenance lease across
authorization, cleanup reconciliation and cutover without a nested-lease deadlock.
The ordinary low-level restore authority remains unchanged and fail-closed in
the Windows app. Protected restore supplies a separate, exact-request authority
only after the production authentication checks below.

Freeze requires a live active Admin, a nonempty reason and an exact supported
current-schema backup. It validates the canonical backup and stores immutable
review request/audit evidence plus a flushed nonsecret review file outside the
replaceable database. The review binds actor, session hash, security/financial
revisions, recovery fence, resolved candidate path, database/content/manifest
hashes and five-minute review expiry. Plaintext PINs and bearer sessions are not
persisted. Saved metadata is evidence, not an independent authority grant.

Apply rechecks the live Admin, exact frozen database fingerprint, saved evidence,
path and file hashes. It verifies the real PIN with production Argon2id and
throttling, then consumes the action-bound approval in immutable audit before
cutover. A 30-second execution deadline is checked again after safety-copy work
and flushed intent, before generation replacement. The serial lease prevents
intervening application postings/permission changes. Failure before cutover
requires a new review; a consumed PIN approval is never silently renewed.

The existing coordinator creates and validates a retained safety database,
performs recoverable cutover, reopens/reconciles and archives exact request and
outcome. Startup uses the existing recovery mechanism before opening the active
database. Successful restore invalidates sessions and old recovery codes through
the existing E-08 fence. A current Admin may inspect a saved terminal result or
acknowledge it again without replaying cutover; this read-only acknowledgement
does not require another PIN or overwrite later payments. A rolled-back request
stays rolled back; a new restore requires a new review and fresh PIN.

Actual database tests cover roles, wrong PIN, concurrent submissions, review and
approval expiry, changed session/security/financial context, modified candidate
manifest, saved-review tampering, consumed pre-intent approval, safety snapshot
contents, result retry and later-payment preservation. Five genuine process exits
cover candidate validation, durable intent, previous generation moved, candidate
installed and durable commit. Restart tests load saved reviews under fresh
authentication and verify rollback/installation, explicit new review and integrity.
Exact commands/counts/results are in STATUS slice 27 and evidence. UI doubles and
handoff validation are not used as backend evidence.

Remaining: Windows candidate selection/review/outcome integration, older-schema
candidate conversion, physical media/power-loss and native-device qualification.
Missing/corrupt current data cannot use this healthy-database service. No real
records were used; real-shop restore, migration and deployment remain unauthorized.

Subsequent `WINDOWS_RESTORE_SLICE.md` completes bounded Windows path-entry,
review/PIN and saved-outcome integration; the other gates remain open.
