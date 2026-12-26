# Munshi POS

Offline kiryana POS, Flutter/Dart Windows and Drift/SQLite. Approved requirements
and milestone gates are in `Munshi_Codex_Handoff/START_HERE.md`; current progress
is in `Munshi_Codex_Handoff/STATUS.md`. This repository currently contains an M0
engineering foundation, not a shop-ready application.

From workspace root, direct database regressions:

```powershell
python -m unittest discover -s packages/pos_data/test -v
```

From `packages/pos_core`, domain checks (no dependencies):

```powershell
dart test/exact_test.dart
```

Use synthetic data only. See `docs/M0_CONTRACTS.md` for limits, requirement mapping,
pending policy boundaries and recovery design. No real-shop cutover is authorised.

The complete recorded M0 implementation suite runs from the workspace root:

```powershell
./tools/check.ps1
```

Set `MUNSHI_DART` to your Dart executable if the recorded C: SDK path differs.
Run `dart pub get` in `packages/pos_data` first on a new checkout. The crash suite
uses a temporary isolated package and offline resolution of the pinned dependencies.

The restricted positive-stock prototype and its v1→v2 database migration are
described in `docs/POSITIVE_STOCK_SLICE.md`. Receipt/sale posting and recovery are
tested against native SQLite; a complete cashier UI remains unfinished. The
later cash slice below supplies full shop-day database evidence.

Original-linked partial returns and separately settled refund obligations are
covered in `docs/RETURNS_SLICE.md`; these are database workflows, not a completed
cashier UI or production permission system.

Cash shifts, collections and the complete supplied shop-day fixture now run as
actual Drift/SQLite postings. See `docs/CASH_SHOP_DAY_SLICE.md` for evidence and
remaining boundaries; production authentication, UI and hardware gates remain open.

The first atomic linked exchange supports equal-price replacements with different
products and costs. Its financial and recovery contracts are in
`docs/EXCHANGE_SLICE.md`; broader exchanges and bookkeeping corrections remain open.

Wrong-customer standalone collection correction now appends linked customer
adjustments while preserving the original money event and cash close. See
`docs/CORRECTIONS_SLICE.md` for eligibility, authority, recovery and remaining cases.

Noncash customer waivers are separate from actual collections and paid expenses.
See `docs/WAIVER_SLICE.md` for the Rs5,000 / Rs4,500 / Rs500 acceptance contract.

Consistent v7 backups, recoverable restore cutover and a serial application
database owner are covered in `docs/RECOVERY_SLICE.md`. Startup recovery precedes
database creation; real process-crash tests verify restored financial history.
Flutter UI, production authentication and real-drive qualification remain open.

Explicit repair after missing/corrupt database startup preserves raw originals
and finishes an approved retained backup after interruption. See
`docs/REPAIR_SLICE.md` for eligibility, restart behavior and actual crash evidence.

Safety-backed v7→v8 upgrades, real PIN authentication, the protected waiver and
owner-approved offline Admin recovery are described in
`docs/AUTHENTICATION_SLICE.md`. Restoring or repairing a database invalidates its
old recovery codes. Broader protected actions remain open.

The Windows authentication bootstrap now lives in `apps/munshi_windows`. It
provides first-Admin setup, unlock, lock and offline recovery; wider shop setup
and financial UI remain unfinished. See `docs/WINDOWS_BOOTSTRAP_SLICE.md` for
storage, compatible dependency pins, commands and test boundaries. Run
`./tools/check_windows.ps1` for recorded analysis/tests/debug-build checks.

Authenticated first-run shop/register identity now follows Admin unlock; see
`docs/SHOP_SETUP_SLICE.md`. It creates or explicitly selects a drawer identity.
Opening balances remain a separate reviewed financial step.

That reviewed first-run financial step is now implemented for Admins in the
Windows Money accounts page. See `docs/ACCOUNT_SETUP_SLICE.md` for exact-paisa
openings, fresh PIN approval, durable request recovery, cancellation and test
boundaries. Wider operational financial screens remain unfinished.

Admin user creation and reviewed role/status changes are available in the
Windows workspace. See `docs/USER_MANAGEMENT_SLICE.md` for last-Admin protection,
session revocation, stale-review checks and actual database test boundaries.

Admin manual local backups now create consistent snapshots and restore them in
an isolated application database before recording verification. See
`docs/LOCAL_BACKUPS_SLICE.md` for request recovery, corruption detection and the
remaining scheduling, separate-drive and live-restore work.

Reviewed automatic local scheduling now runs while the app is open, including
while locked, with durable catch-up/retry and restore fencing. See
`docs/BACKUP_SCHEDULE_SLICE.md`. The subsequent destination-copy slice is below;
physical-drive qualification and retention remain open.

Admin-configured daily destination copies now stage, checksum and restore-test
each retained copy, with marker identity and unavailable-media reporting. See
`docs/EXTERNAL_BACKUPS_SLICE.md`. Physical drive separation and retention remain
unqualified/unfinished; development uses synthetic directories only.

Admin retention preview now reports verified older copies and protected/unknown
material without deleting files or saving policy. New destination copies retain
per-copy verification provenance; older unproven copies stay protected. See
`docs/RETENTION_PREVIEW_SLICE.md`.

Owner-approved Admin local cleanup now requires a separate exact review and
fresh PIN, with crash rollback/finish and immutable retirement evidence. See
`docs/RETENTION_CLEANUP_SLICE.md`. Automatic pruning and external deletion remain off.

Restore/repair now refuse unfinished or ambiguous cleanup before cutover; committed
retirement also blocks restore pending inventory reconciliation. See
`docs/CLEANUP_CUTOVER_SLICE.md`. Protected app restore is still being implemented;
shop-facing repair remains disabled by owner decision.

Completed cleanup retirement can now be reconciled against current immutable
audit before restoring an older database, retaining shop-bound inventory evidence
outside that database. See `docs/RETIREMENT_RESTORE_SLICE.md` for actual restore
and process-interruption coverage. Unfinished cleanup still blocks cutover.

The protected healthy-database restore service now binds an exact Admin review
to fresh PIN approval, current revisions and backup hashes, with safety-backed
cutover and idempotent terminal outcomes. See `docs/PROTECTED_RESTORE_SLICE.md`.
Windows restore path/reason review, fresh PIN, session clearing and saved outcomes
are now integrated; see `docs/WINDOWS_RESTORE_SLICE.md`. Shop-facing repair stays
disabled, and native/physical qualification remains open.

Register light/dark selection now persists outside executable and financial
database generations, with visible preference-failure handling and restart/
upgrade/restore verification. See `docs/APPEARANCE_SLICE.md`. Optional dua stays off.

Authenticated product search shows stable IDs and separate base units.
Admin/Manager product creation now has an explicit measurement/review, durable
draft and atomic identity/request/audit save with tested interruption recovery.
See `docs/CATALOGUE_READ_SLICE.md` and `docs/PRODUCT_CREATION_SLICE.md`.
The remaining catalogue, pricing and stock workflows are still pending.

Schema v11 adds explicit category grouping and unique exact-text barcodes,
with reviewed Admin/Manager actions, saved-result recovery and authenticated
barcode lookup. See `docs/CATALOGUE_METADATA_SLICE.md` for scope and safeguards.

Optional kiryana templates now suggest measurement with an explicit use/keep
choice and durable template references. Edited names and confirmed units remain
authoritative; no stock or prices are inferred. See `docs/PRODUCT_TEMPLATES_SLICE.md`.

Schema v12 adds reviewed positive saved prices with explicit units and immutable
old/new/actor/reason history. Existing sale/COGS/stock records remain snapshots;
bill-only rates stay separate. See `docs/SAVED_PRICES_SLICE.md`.

Admin/Manager product stock review now shows separate saleable/quarantine quantities, recorded cost and paged movement sources after ledger/cache verification. See `docs/STOCK_REVIEW_SLICE.md`; protected stock-opening entry is now available with reviewed role caps, exact units/evidenced cost, separate PIN approval and durable request recovery. See `docs/STOCK_OPENING_SLICE.md`.

Protected ordinary-stock loss now reviews recorded inventory cost, exact quantity/unit, reason and after-loss stock before a fresh PIN save. Durable recovery prevents duplicate loss/earnings effects. See `docs/STOCK_LOSS_SLICE.md`.

Supplier review now distinguishes payable/advance positions and accepted receipts from unaccepted purchase sources. Owner-approved Admin/Manager creation adds only a durable reviewed supplier identity. See `docs/SUPPLIERS_SLICE.md` and `docs/SUPPLIER_CREATION_SLICE.md`.

Original supplier payable/advance/explicit-zero entry now uses reviewed magnitude limits, fresh action-bound PIN and durable atomic recovery, with the owner-approved before-activity cutoff. See `docs/SUPPLIER_OPENING_SLICE.md`.
