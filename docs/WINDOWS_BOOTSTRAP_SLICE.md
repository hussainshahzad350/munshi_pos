# Windows authentication bootstrap

This partial M1 slice adds `apps/munshi_windows`, a Flutter Windows application
using the existing Dart/Drift application database owner. It implements initial
Admin setup, one-time offline-code acknowledgement, unlock, explicit offline
Admin recovery, manual/idle/focus locking and authenticated code rotation.
Business permissions and credential checks remain in the data layer.

References: SPEC SCOPE-01, LG-11/LG-12, LANGUAGE-01, OPS-01; approved E-07/E-08;
ARCHITECTURE BLoC/use-case separation, one writer and data persistence; DESIGN
S01–S04, mockup pages 45/47; relevant AC-P-07/11 and PLAN M1. This is the first
security UI slice, not completion of shop/register/account-opening setup or M1.

## Source and storage

- `lib/access_repository.dart` is the narrow UI adapter. All database work uses
  `ApplicationDatabase.use`; the private session token never enters widget state.
- `lib/access_cubit.dart` controls pages and submission gates. PINs stay out of
  emitted state. A late login cannot reopen a screen after lock/focus loss.
- `lib/app.dart` implements the reference's compact forms, forest-green actions,
  neutral light/dark surfaces, external labels, keyboard submission and scrolling.
  Validation focuses the first invalid field. Theme toggles preserve form input.
- `lib/strings.dart` centralizes English strings. Unicode names are preserved;
  a full Urdu interface is not implemented.
- `lib/main.dart` stores data in `%LOCALAPPDATA%/MunshiPOS`, outside installation
  binaries. An absolute `--data-home=` override is accepted only in development
  builds for synthetic qualification. There is no silent fallback to a new data
  folder after an initialized database is missing or corrupt.

The subsequent [shop identity slice](SHOP_SETUP_SLICE.md) adds v9 shop/register
setup after Admin unlock. Its tested cash drawer identity is separate from
reviewed monetary openings, which remain unfinished.

Canonical SQL remains in `packages/pos_data/sql`. `tools/sync_app_sql.ps1` copies
it into bundled assets; a Flutter test compares every bundled migration with its
canonical source. Installed binaries have no runtime dependency on source paths.
Run the sync before a build whenever canonical SQL changes.

## Security behavior

Setup uses a stable request key and initial Admin identity; repeated submits are
gated in the Cubit and idempotent in SQLite. If setup saved but code display was
lost, sign in and issue a new code with a fresh PIN challenge. Plaintext recovery
codes are displayed once, require acknowledgement and clear on navigation/lock.
Recovery-code inputs and PIN inputs are obscured; secret controls clear on submit
and disposal. No automatic clipboard copy or plaintext credential draft is used.

Offline reset derives a stable logical retry key from the normalized Admin name
and random code. A committed reset can be resolved after restart with the same
code/new PIN. The data-layer single-use, active-Admin and external security-fence
rules still govern it. Reset does not sign the user in automatically.

Five minutes without input locks the UI; actual keyboard/pointer activity alone
refreshes the underlying session. Background timer ticks never refresh it.
Focus loss locks immediately and clears displayed codes and form secrets.
Restart always returns to unlock. Admin code rotation is hidden from Cashiers;
domain role checks remain authoritative. App-managed restore UI is not exposed:
its authority callback fails closed until a protected restore workflow exists.

## Compatible dependency choice

The installed Flutter 3.44.4 pins `meta: 1.18.0`. The previous sqlite3 3.8.0 pin
requires hooks >=2.2, whose record-use dependency requires meta >=1.19. Resolving
the actual Flutter app exposed this incompatibility. The shared data package now
pins sqlite3 3.5.2 and hooks 2.0.2, without SDK overrides. Drift stays 2.35.3 and
cryptography stays 2.9.0. App state uses MIT flutter_bloc 9.1.1 / bloc 9.2.1.
Locks record the full resolved graphs. Official sources:
[sqlite3 3.5.2 manifest](https://github.com/simolus3/sqlite3.dart/blob/sqlite3-3.5.2/sqlite3/pubspec.yaml),
[flutter_bloc](https://pub.dev/packages/flutter_bloc/versions/9.1.1),
[bloc](https://pub.dev/packages/bloc/versions/9.2.1).

The Windows x64 crash harness verifies the sqlite3 3.5.2 native artifact against
upstream SHA-256 `2bf39f2aadafdc59a90b260f582a8fccebc5b89eb94175fdbaa9148c1e1f084d`.
The pinned package's `test-sqlite3` / local `directory` hook loads a private copy
through normal bundled linking and revalidates its hash. Production app builds
retain the default bundled-library hook. The test-only hook avoids repeated
network downloads and Windows parent/worker DLL replacement locks.

## Verification and limits

`tools/check_windows.ps1` records Flutter analysis, Flutter tests and Windows
**debug** compilation separately in `Munshi_Codex_Handoff/evidence/`.
`test/access_database_test.dart` uses actual SQLite and production Argon2id
parameters: setup, concurrent submits, code rotation/reset, committed retry after
restart, no restored session, late-login lock, immutable audit/request outcome,
reconciliation, and damaged-database refusal. No financial fixture is auto-seeded
into the app. Widget tests use a clearly identified UI double for layout, theme,
focus, acknowledgement, duplicate Enter, role visibility and lock presentation.
They are not counted as backend financial tests.

Final commands/results and native-window observations are recorded in STATUS.md.
Shop/register identity and reviewed original account openings now have separate
tested slices; see `SHOP_SETUP_SLICE.md` and `ACCOUNT_SETUP_SLICE.md`. Financial
operations, broader protected commands, persistent appearance settings, backup scheduling and
restore UI remain unfinished. No release installer, real-shop deployment,
printer/scanner/drawer, separate-drive or physical power-loss certification is
claimed. Existing exact-money formatting and separate Unit-column requirements
remain applicable as financial UI is added.
