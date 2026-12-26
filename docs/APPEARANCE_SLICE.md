# Persistent register appearance

This bounded M1 settings slice implements PLAN M1 and DESIGN's light/dark,
draft-preservation and S96 appearance requirements. The existing theme action
remains available before unlock; no money, stock or permission policy changes.
Optional dua stays off with no placeholder text or new setting.

`packages/pos_data/lib/appearance.dart` stores versioned immutable light/dark
choices in `home/appearance/`, outside executable binaries and `current/`.
An exclusive file lock protects publication. A small flushed temporary record
is renamed to the next revision; a failed unpublished write leaves the previous
choice usable, while an interrupted result after publication loads the published
choice. Repeatedly selecting the saved value does not create another revision.
Unknown, unsupported, damaged or redirected material is preserved rather than
overwritten. The app then falls back to light with a visible session-only warning;
it never blocks login or financial operations solely for preference failure.
Revision/pending files are retained; no automatic preference cleanup is added.

Windows `main.dart` loads appearance before the first frame. `app.dart` changes
theme immediately and saves asynchronously, disabling only repeated theme clicks
while saving. It preserves form state and displays a warning if saving fails.
Production injects the real store; existing UI-only test hosts may omit it.
No financial SQLite schema or historical migration changes.

Actual filesystem tests cover restart, interrupted publication/result, unchanged
earlier bytes and refusal to overwrite unknown/damaged records. Real v7→v8 schema
upgrade tests check the preference survives alongside full financial-row
preservation. Existing real Windows restore tests now check appearance across
installed, rolled-back and committed/restarted cutovers. A real-file widget test
changes theme while a PIN draft is populated, restarts the app, and checks the
warning/preservation path for an unknown future preference file. None of these
appearance-file checks are described as financial/backend verification.

The initial UI run exposed a narrowed footer introduced by its warning container
and a fake-time test/I/O stall. The footer now stretches to its prior width; the
test starts and awaits real I/O in `runAsync`. Existing golden baselines remain
unchanged. Commands, actual counts, initial interrupted-run evidence and final
results are in STATUS slice 29.

Actual installer/binary replacement, native interactive/125% scaling and physical
devices remain unqualified. This proves process restart, database upgrade and
database restore retention, not a completed release-installation gate. All data
is synthetic; real-record migration and deployment remain unauthorized.
