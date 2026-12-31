# Current status

Updated: 31 December 2026, Asia/Karachi.

## Current summary (authoritative)

**Phase K audit remediation (`T20`–`T25`) complete and merged to `main`:** `T20` hardened Backup/Restore safety, mandatory `.sha256.json` manifest + full field checks + TOCTOU staging re-hash, `errno 32` retry/backoff, active Admin/PIN verification + session revocation, symlink checks, `PRAGMA foreign_key_check` in `verifyReopen`, and fixed missing `requests` row in `_recordAuditEvent`; `T21` made stock adjustments atomic and authorized with supplier-claim `party_entries` credit, upgraded `013_negative_stock.sql` to canonical v13 contract, wired E-02 `settlement_adjustment_paisa` into `recorded_earnings` + `ReportsRepository`, validated replay in `reconcileReceiptArrival`, and wired `NegativeStockService` into POS checkout; `T22` fixed `ThermalReceiptFormatter._pair` `RangeError`, fixed `DeviceExportWriter` UTF-8 + safe rename-backup-first replace, persisted pending `requestId` per submission slot in feature Cubits, wired `onBarcodeScanned` in `app.dart`, guarded `F1–F9` behind `isEditableTextFocused()`, and added `isClosed` guards across 5 cubits; `T23` made `_verifyActor()` fail closed across 6 feature repositories, added `014_audit_hardening.sql` (`auth_sessions` immutability triggers + 18 missing FK indexes, mirrored to `assets/sql/`), and added `packages/pos_devices` to `tools/check.ps1`; `T24` enforced fail-closed `AuthenticationFailure` read auth on `receiving`, `stock_adjustments`, `backup`, and `dashboard` repositories (`P1-5`), wrapped `SqliteSupplierPaymentsRepository.postPayment` pre-reads/validation/write/post-reads inside one `db.transaction()` (`P1-15`), and added multi-page PDF 1.4 pagination with verified `xref` offsets in `packages/pos_devices` (`P1-10` pagination); `T25` added widget/branch tests lifting `print_preview_dialog.dart` from `0.0%` to `98.9%` (`87/88`) and `backup_cubit.dart` from `38.1%` to `98.3%` (`116/118`) with zero production edits.

Pre-handoff owner decisions (`E-04`, `E-03`, `E-02`, `E-11`, Single-User Owner Mode UI flag, English-first M2–M4, Windows-only scope, and swarm workflow) are now **APPROVED & LOCKED** in `DECISIONS.md` alongside the autonomous backlog in `TASK_QUEUE.md` (Phase A `T01`–`T03`, Phase B `T04`–`T05`, Phase C `T06`–`T09`, Phase D `T10`–`T12`, Phase E `T13`–`T14`, and Phase F `T15` complete: Offline SQLite Backup, Restore & Integrity Verification in `apps/munshi_windows/lib/features/backup/` using `VACUUM INTO` hot snapshots, `.sha256.json` sidecar manifests, `PRAGMA integrity_check`/`foreign_key_check`/reconciliation view checks, atomic close-swap-reopen with pre-restore safety snapshot and rollback, and `audit_events` logging; Phase G `T16` complete: `packages/pos_devices` thermal 58mm/80mm, ESC/POS, and PDF 1.4 receipt/statement export wired into Sales and Customers; `T17` complete: `BarcodeWedgeBuffer` and `DesktopShortcutHost` with F1–F9 shortcuts and Ctrl+B scan focus routing; Phase I `T18` complete: `features/stock_adjustments/` physical count shortages and supplier claims over `PositiveStockWriter.loseStock`; `T19` complete: read-only Shop Dashboard (S05) landing view in `features/dashboard/`). Windows build and check-script verification (`check.ps1`, `check_windows.ps1`, `dart analyze`, `flutter analyze --no-pub`, `flutter test`, and `flutter build windows --debug --no-pub` with downloadable debug runner artifact) is now automated via GitHub Actions in `.github/workflows/windows_ci.yml` (`windows-latest`). On run `52921227439`, Windows CI verified `78/78` non-golden Flutter tests passing plus the native Windows debug build (`37.3 MB` `munshi-windows-debug-runner` artifact uploaded), and `windows-data-and-handoff` passed `validate_handoff.py` plus the full `tools/check.ps1` suite in `25m19s`; the 23 expected `access_visual_test.dart` golden diffs predate the Phase B desktop shell (`test/goldens/` frozen under guardrails) and run non-blocking until the dedicated golden-refresh task. To conserve Windows runner minutes, automatic `pull_request` triggers are removed, concurrency cancels superseded runs per workflow/ref, `push` to `main` is path-filtered (`apps/munshi_windows/**`, `packages/pos_core/**`, `packages/pos_data/**`, `tools/**`, `.github/workflows/windows_ci.yml`), and an `ubuntu-latest` `detect-changes` job gates `windows-app-and-build` (`apps/munshi_windows/**`, `packages/**`, `tools/check_windows.ps1`, workflow) and `windows-data-and-handoff` (`packages/pos_core/**`, `packages/pos_data/**`, `tools/check.ps1`, `Munshi_Codex_Handoff/**`, workflow). Manual runs via `workflow_dispatch` execute `windows-app-and-build` by default; check `run_data_suites=true` (or run `gh workflow run windows_ci.yml -f run_data_suites=true`) to include the ~29m `windows-data-and-handoff` job. Interactive GUI visual smoke tests and physical printer/scanner/cash-drawer hardware qualification still require a real Windows PC.
The current code is a Dart/Drift SQLite v12 prototype with cutover openings,
ordinary stock receipt/sale/return/loss, refund obligations, cash shifts/closing,
collections, supplier advances, paid expenses, owner withdrawals, transfers and
equal-price linked exchanges between different products and fully applied
standalone wrong-customer collection correction and separate noncash waivers.
Consistent current-schema backups, recoverable generation cutover and a serial
application database owner now have real database/process-interruption evidence.
Explicit missing/corrupt-startup repair preserves original bytes and can finish
the verified selected backup after interrupted cutover or recovery.
The complete supplied shop day now passes as actual database postings (749
assertions), not just domain arithmetic. The latest checkpoint is slice 41 below;
older checkpoints describe the state at their time and do not override this one.

Safety-backed v7→v8 upgrades, real PIN credentials, reviewed role caps and
one-use approvals now cover the protected waiver slice. Owner-approved offline
Admin recovery is implemented, including invalidation after restore/repair.
Broader protected actions, remaining exchanges/corrections,
negative-stock settlement, lots/counts/claims, full reports, external backup cleanup,
automatic conversion of selected old-schema restore candidates,
full financial UI and hardware qualification are unfinished. A Windows Flutter
bootstrap now provides first-Admin setup, one-time code presentation, unlock,
locking, offline recovery, authenticated shop/register identity setup and
protected reviewed original money-account openings with durable request recovery.
Admin user creation and reviewed role/status changes now have protected Windows
UI, immutable request/audit evidence and real repository restart tests.
Admin manual local backups now create consistent snapshots, test actual isolated
application restore, revalidate retained files and show checked last-success state.
Explicit Admin-reviewed automatic local backups now run while the app is open,
including locked state, with durable due/attempt/result and restart catch-up.
Admin-configured daily destination copies now stage, checksum-validate and
actually restore-test retained copies, with identity and missing-media reporting.
Synthetic directories do not certify physical drive separation.
Admin retention preview now classifies verified older copies and protected
material without deleting files or saving policy. New external copies carry
per-copy restore-verification provenance; older unproven copies stay protected.
Owner-approved local cleanup now has a separate exact Admin review, fresh PIN,
stale-context/file checks and recoverable rollback/finish with immutable evidence.
Automatic pruning and persistent retention policy remain off.
Debug compilation and Flutter application tests
are recorded below; native interactive UI/device qualification remains open.
Owner E-10 now approves active-Admin, fresh-PIN reviewed healthy-database restore;
E-11 keeps shop-facing repair disabled. The serial maintenance boundary refuses
unfinished/ambiguous cleanup. Completed retirement can now retain shop-bound
inventory provenance before restore, without inserting newer audit into old data.
The protected healthy-database restore service now enforces exact frozen Admin
review and fresh PIN under the serial maintenance lease, with startup outcomes.
Windows now provides exact backup-folder/reason review, fresh-PIN confirmation,
session clearing and saved restore outcomes after unlock. App repair stays disabled.
Register appearance now persists outside financial generations, including process
restart, schema upgrade and restore, with visible nonfinancial preference errors.
Authenticated product search shows stable identities and separate base units. Owner-approved Admin/Manager creation now has a durable reviewed draft, atomic identity/request/audit save and explicit saved-result recovery.
Reviewed category grouping and exact unique barcode links now have v10-to-v11 upgrade, restore and process-interruption evidence.
Optional kiryana measurement templates now preserve edited names and confirmed units, with durable versioned references and tested old-request compatibility.
Reviewed positive saved-price changes now preserve explicit units and immutable old/new history, with v11-to-v12 upgrade, restore and crash/retry evidence.
Manager/Admin stock review now verifies ledger/cache agreement before showing recorded
quantity/value and paged movement sources. Protected non-expiry original-stock entry now
uses reviewed role caps, durable exact reviews and single-use fresh-PIN approval.
Protected damaged/spoiled/missing saleable-stock loss now reviews exact recorded
cost and after-loss quantities, with stale/ABA protection and durable PIN-approved posting.
Supplier review now shows recorded payable/advance balances, paged account entries
and ordinary purchase/accepted-receipt sources with source reconciliation.
Owner-approved Admin/Manager supplier identity creation now has durable review,
atomic request/audit and explicit saved-result recovery without financial effects.
Original signed supplier balance now has reviewed caps, explicit payable/advance/zero,
fresh PIN and atomic recovery, with owner-approved E-16 before-activity enforcement.
Admins and Managers can now review and save a one-product purchase source with
its historical supplier/product names, entered unit and source reference.
Next: continue protected receiving using the established M1 posting
foundation; expiry-dependent work and native/device gates remain open.
Neither M0 nor M1 is complete. See slice 41 for verification and the exact next action.

## Implementation checkpoint — M2 slice 41 (purchase-source entry)

12 November 2026. The owner approved Admin and Manager source entry in E-17.
This slice covers a single product per ordinary purchase source. Schema v12
carries the original display snapshot in the immutable canonical request and
audit payload. Older sources retain their existing representation and display
the current product base unit. Supplier references remain descriptive fields.
Idempotency applies to the reviewed request ID.

- Changed `../packages/pos_data/lib/purchase_source_command.dart`,
  `purchase_sources.dart`, `positive_stock.dart`, `suppliers.dart` and the
  three `test/purchase_sources*` files. Windows paths include
  `../apps/munshi_windows/lib/purchase_source_view.dart`, `supplier_views.dart`,
  `access_repository.dart`, `access_cubit.dart`, `app.dart`, `strings.dart`,
  the widget/render tests and supplier/purchase-source images. The existing
  test runner has two new recorded checks.
- The supplier account opens a searchable product picker and exact quantity,
  unit, cost, date and reference form. A durable actor-bound review precedes
  Save. The database rechecks live role and supplier/product identity. The
  source, document, request, audit and saved review commit atomically. Restart
  recovers an unposted review or the committed result. The source is distinct
  from accepted receipts and has zero inventory, payable and cash effects.
- The historical source detail uses the saved names and measurement. The
  existing receipt writer checks the reviewed base unit against the current
  product before applying any quantities. Legacy source and receipt regression
  cases still use their original base-unit payload.
- References include E-17, SPEC LG-05, UNIT-01, MONEY-01 and STOCK-01,
  DATA_MODEL purchase source and acceptance, DESIGN S40–S43 and partial
  AC-LG-06, AC-P-01/02/07/11.
- `../../tools/check.ps1 -Only @('m2_purchase_sources','m2_suppliers','m0_positive_stock','m0_shop_day','m0_data_analyze')`
  from the data package exited 0. Real SQLite tests exercised four rollback
  boundaries, exact/concurrent replay, restart, role and identity checks,
  historical snapshots after renames, base-unit mismatch rejection and partial
  receipt. A 10 kg/Rs2,500 source left stock and payable at zero. A later
  4 kg acceptance created Rs1,000 payable and left 6 kg unaccepted. Existing
  supplier, stock and shop-day suites passed 68, 115 and 749 assertions
  respectively. Logs are in `evidence/m2_purchase_sources.txt`,
  `m2_suppliers.txt`, `m0_positive_stock.txt` and `m0_shop_day.txt`.
- The isolated crash worker first failed to resolve cryptography from the
  default offline cache. The failure is retained in
  `evidence/m2_purchase_sources_crash_initial_failure.txt`. Rerun uses the
  existing pinned cache identified by the workspace package configuration.
- From the app, `flutter test --no-pub test/access_visual_test.dart --update-goldens --name 'review purchase source|review supplier payable' --reporter expanded`
  passed two render tests. The new review shows separate quantity and unit and
  Rs2,500 without decimal zeros. Evidence `m2_purchase_sources_renders.txt`.
- With the existing `PUB_CACHE` explicitly selected,
  `./tools/check.ps1 -Only @('m2_purchase_sources_crash','m0_data_analyze')`
  exited 0. Six actual process exits covered staging, source row, request,
  audit, before commit and after commit. All 54 crash assertions passed.
  Evidence `m2_purchase_sources_crash.txt`.
- The initial Windows suite detected a second Save call before the widget
  refreshed. The database replay was already idempotent. The Cubit now checks
  the saved review before making a call. The test still asserts one call. The failure log is retained in `evidence/m2_purchase_sources_windows_initial_failure.txt`.
  `./tools/check_windows.ps1` then passed analysis, all 82 Flutter tests and
  the native debug build. After the historical-name heading cleanup,
  `./tools/check_windows.ps1 -Only @('analyze','build')` passed again and both
  focused visual comparisons passed without golden updates. Final build took
  21.5 seconds. Evidence `m1_windows_analyze.txt`, `m1_windows_tests.txt`,
  `m1_windows_build.txt` and `m2_purchase_sources_final_visual.txt`.
- Remaining work includes protected receiving, supplier payments, claims,
  freight allocation, expiry E-04, other sales/report flows and device/pilot
  gates. Native hardware and physical interruption tests remain open.
- Exact next action is to add the protected ordinary receipt review for a
  selected saved source, revalidate residual quantity and stock cost inside
  commit, and verify that accepted inventory and supplier liability post once.
  Test partial acceptance, stale reviews and recovery before exposing Save receipt.

## Implementation checkpoint — M2 slice 40: original signed supplier balance

7 November 2026. Owner approved E-16 before-activity cutoff during this slice.
Completed bounded original supplier opening workflow; M0/M1/M2 remain unfinished.
Schema remains v12; no migration or dependency change.

- Changed: new `../packages/pos_data/lib/supplier_opening.dart`,
  `test/supplier_opening_test.dart`, `supplier_opening_worker.dart`,
  `supplier_opening_crash_test.dart`; `lib/positive_stock.dart` adds exact signed
  supplier-opening source route through existing authority/atomic writer;
  `../tools/check.ps1`. Windows `lib/access_repository.dart`, `access_cubit.dart`,
  `app.dart`, `supplier_views.dart`, `strings.dart`, new `supplier_opening_view.dart`;
  actual repository restarts, widget/render tests; three new opening images and
  updated account-action image. Contract `../docs/SUPPLIER_OPENING_SLICE.md`, R-23.
- Current Admin/Manager within explicit per-role Admin-reviewed magnitude limits;
  Cashier denied and no default production grants. Payable/advance uses positive
  exact magnitude; No previous balance explicitly records zero. Date/note and
  supplier identity snapshot are required. No money, stock, sale or revenue.
- E-16 rechecks any supplier entry, accepted receipt or payment before staging,
  approval and commit; zero-valued activity still blocks. Unaccepted sources
  alone remain uncharged and do not block. Later corrections are separate work;
  the app offers no unrestricted adjustment fallback.
- Fresh same-user PIN binds full signed review, actor/session, financial/security
  revisions and expiry. Consumption/document/entry/request/audit/saved review/
  policy snapshot commit together. Saved replay verifies original party/amount/
  kind/date/note and approval, then acknowledges once even after later receipt.
  Durable pending review never posts automatically; restart needs fresh access
  and approval for an unposted command. Explicit cancel cannot silently discard
  a saved result. Theme/error copies preserve input; lock clears it.
- References: SPEC LG-06, LG-11/LG-12, MONEY-01, OPS-01; E-16; DATA_MODEL supplier
  opening/atomic party source; ARCHITECTURE authority/transaction/recovery;
  DESIGN S60–S62; partial AC-LG-07 and AC-P-05/07/11. Units elsewhere unchanged;
  whole monetary amounts omit `.00`.
- Commands and actual results:
  - Initial `./tools/check.ps1 -Only @('m2_supplier_opening','m0_positive_stock','m0_shop_day','m0_data_analyze')`
    (invoked as `../../tools/check.ps1` from data package): 81 actual supplier
    opening assertions, 115 existing positive-stock assertions, all 749 actual
    shop-day assertions and clean analysis; exit 0. Shared-writer regression logs
    `evidence/m0_positive_stock.txt`, `m0_shop_day.txt`.
  - First crash fixture correctly failed its Rs2,000 advance against a copied
    Rs500 cap. Corrected the synthetic reviewed cap to Rs2,000; assertions and
    production policy were unchanged. Preserved
    `evidence/m2_supplier_opening_crash_initial_failure.txt`.
  - Final `./tools/check.ps1 -Only @('m2_supplier_opening_crash','m2_supplier_opening','m0_data_analyze')`:
    162 assertions across nine actual process exits; expanded 87 actual SQLite/
    Argon2id opening assertions including prior zero acceptance/payment and
    intervening activity; clean analysis; exit 0. Evidence
    `evidence/m2_supplier_opening_crash.txt`, `m2_supplier_opening.txt`,
    `m0_data_analyze.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'supplier opening reviews advance direction and amount before separate PIN save' --reporter expanded`:
    one affected presentation test passed, exit 0;
    `evidence/m2_supplier_opening_widget.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review supplier opening|review supplier payable' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_supplier_opening_renders.txt`.
    Inspected advance Rs2,000 and explicit zero review in both themes with
    separate PIN/save. Flutter renders are not native interactive evidence.
  - Final `$env:CI='true'; ./tools/check_windows.ps1`: clean analysis (5.2s),
    all 80 Flutter tests passed (87s), native Windows debug build succeeded
    (40.2s), exit 0. Evidence `evidence/m1_windows_analyze.txt`,
    `m1_windows_tests.txt`, `m1_windows_build.txt`. Final golden comparisons
    ran without updating images.
- Actual coverage: payable +Rs2,000, advance -Rs2,000, explicit zero and one-paisa
  advance; inclusive magnitude cap, negative/zero/direction validation, Cashier/
  Manager policy denial, wrong PIN, supplier snapshot, expiry/stale policy/
  unrelated-financial context, role revocation/relogin, immutable entries,
  per-boundary rollback, lost after-commit response and concurrent exact replay.
  Rs2,000 original advance plus Rs10,000 accepted receipt yields Rs8,000 payable
  once; saved-opening replay after receipt does not reapply it. Prior zero-cost
  acceptance, prior actual payment and payment after approval reject new opening.
  Nine abrupt exits recover one original entry/approval/request and no stock or
  money. Actual snapshot/restore preserves an unposted one-paisa advance, requires
  new approval and posts it once. Synthetic technical restore authority is not
  permission to restore real shop records. Two actual Windows repository
  before/after-commit restarts independently resolve one signed opening.
  Widget doubles/renders are presentation checks, not backend financial tests.
- Remaining blockers: protected purchasing/payment entry, source display snapshots,
  supplier corrections/claims/returns, counts/lots, expiry E-04 and provisional
  negative-cost settlement, wider billing/report UI. Setup usability review remains
  open. Native Windows interaction/125% scaling, physical scanner/printer/drawer,
  physical separate-drive/power-loss, realistic history/load, installer and pilot
  remain unqualified. No real records, migration or deployment used.
- Exact next action: implement the next bounded ordinary purchase-source vertical
  slice for existing suppliers/products: explicit quantity/unit and evidenced total
  cost with durable review and historical supplier/product/unit snapshots. Saving
  the source must create no stock or supplier charge. Preserve old source history
  through a tested additive migration if needed; then protect linked accepted
  receipts separately with live quantity/cost/authority revalidation. Keep freight,
  claims and expiry-dependent exceptions outside this initial bounded flow.

## Implementation checkpoint — M2 slice 39: approved supplier identity creation

7 November 2026. E-15 explicitly approved by owner during supplier review work.
Completed bounded supplier identity slice; M0/M1/M2 remain unfinished. Canonical
schema v12 and pinned dependencies are unchanged.

- Changed: new `../packages/pos_data/lib/supplier_creation.dart`,
  `test/supplier_creation_test.dart`, `supplier_creation_worker.dart`,
  `supplier_creation_crash_test.dart`; `../tools/check.ps1`; Windows
  `lib/access_repository.dart`, `access_cubit.dart`, `app.dart`, `strings.dart`,
  `supplier_views.dart`, new `supplier_form_view.dart`; actual repository restart,
  widget and render tests; three creation images and updated supplier-list images.
  Contract `../docs/SUPPLIER_CREATION_SLICE.md`, E-15 and R-22.
- Active Admin/Manager only; Cashier denied. Trimmed name and stable reviewed
  identity, no silent name merge or existing-customer conversion. Actor-bound
  durable review stages without posting; supplier/request/audit commit atomically.
  Exact duplicates acknowledge one saved identity. Current role is rechecked on
  retry; changed payload/actor conflicts fail. Saved result persists until Done;
  stale cancellation cannot silently acknowledge a newly committed result.
- Creation result contains identity only. No opening balance, party entry, money,
  stock, financial request or grant is created. A derived recorded zero among no
  entries does not certify actual supplier dues or an entered cutover opening.
  Separate name/review/Create/saved workflow retains list filter/page. Theme/error
  rebuilds preserve draft; lock clears it. Repository retains private sessions
  and serial database ownership.
- References: E-15; SPEC SCOPE-01, LG-05/06, LG-11/LG-12; DATA_MODEL supplier
  identity/atomic request/audit; ARCHITECTURE current authority/atomicity/recovery;
  DESIGN S60–S62 and existing form components; partial AC-P-07/11.
- Commands and actual results:
  - The first native test launch was not executed: automatic approval review
    hit a usage limit. No pass was claimed. On the user's next continue the
    same authorised synthetic checks passed normal automatic review and ran;
    no bypass was used. This blocker is resolved for the recorded checks.
  - Final `./tools/check.ps1 -Only @('m2_supplier_creation','m2_supplier_creation_crash','m0_data_analyze')`
    (invoked as `../../tools/check.ps1` from data package): 41 actual SQLite/
    Argon2id assertions, 54 crash assertions across six actual process exits,
    clean data analysis; exit 0. Evidence `evidence/m2_supplier_creation.txt`,
    `m2_supplier_creation_crash.txt`, `m0_data_analyze.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'supplier identity requires separate review and idempotent create, then clears on lock' --reporter expanded`:
    one affected presentation test passed, exit 0;
    `evidence/m2_supplier_creation_widget.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review supplier identity|review supplier payable' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_supplier_creation_renders.txt`.
    Inspected separate review/Create and saved acknowledgement in light/dark;
    supplier list explicitly exposes Add supplier. These are Flutter renders.
  - Final `$env:CI='true'; ./tools/check_windows.ps1`: clean analysis (13.4s),
    all 76 Flutter tests passed (80s), Windows native debug build succeeded
    (55.1s), exit 0. Evidence `evidence/m1_windows_analyze.txt`,
    `m1_windows_tests.txt`, `m1_windows_build.txt`. Final image comparisons
    ran without updating the golden files.
- Actual database coverage: wrong role, active-session role revocation and fresh
  Manager login, actor/payload conflict, collision preserving an existing customer,
  atomic rollback at supplier/request/audit/before-commit, lost after-commit response,
  concurrent replay, explicit cancellation/acknowledgement, distinct equal-name
  identities, unchanged financial tables/grants and restart. Six actual process
  exits resolve one supplier/create audit and no financial documents/stock. Two
  actual Windows repository before/after-commit restarts independently resolve
  one identity, zero entries/money/stock/grants and valid foreign keys. UI doubles
  and renders are presentation evidence; no handoff validator used as backend tests.
- Remaining blockers: protected supplier original balances, payment/receipt entry,
  source historical snapshots, claims/returns/counts/lots, expiry E-04, provisional
  negative-cost settlement and broader billing/report UI. Setup usability review
  remains open. Native interaction/125% scaling, physical scanner/printer/drawer,
  physical separate-drive/power-loss, realistic history/load, installer and pilot
  remain unqualified. No real records, migration or deployment used.
- Exact next action: inspect the original signed supplier-opening contract and
  implement reviewed previous-balance entry (payable or advance), explicit date/
  note, current-role limits and fresh action-bound PIN approval. Save only the
  authorised original party entry plus source/request/audit/consumption atomically;
  test duplicate, role/cap/stale context and recovery before exposing its form.
  Keep it separate from actual payments, stock acceptance and revenue; resolve
  any genuinely unspecified opening/cutoff policy before enabling dependent writes.

## Implementation checkpoint — M2 slice 38: supplier balances and source review

7 November 2026. Completed read-only supplier vertical slice. Schema remains v12;
M0/M1/M2 remain unfinished. Owner E-15 subsequently approved supplier identity
creation; that next slice is in progress and is not included in this read-only
completion claim.

- Changed: `../packages/pos_data/lib/suppliers.dart`, `test/suppliers_test.dart`,
  `../tools/check.ps1`; Windows `lib/access_repository.dart`, `access_cubit.dart`,
  `app.dart`, `strings.dart`, new `supplier_views.dart`; actual repository restart,
  widget and render tests; four supplier images and updated workspace navigation
  images. Contract `../docs/SUPPLIERS_SLICE.md`.
- Current Admin/Manager reads recorded payable/advance positions, signed account
  movements and purchase/accepted-receipt sources. Cashier denied. No write grant.
  No invoice allocation, duplicate advance offset or automatic claim classification.
  Unaccepted source quantities carry no payable. Dedicated base-unit columns and
  whole-money formatting retained. Existing prototype source snapshots are labelled
  as current product units; no invented historical unit/name evidence.
- Source/request/audit checks, receipt/charge/stock and payment/account checks
  reject inconsistent ordinary sources, including a missing zero-cost charge.
  Unsupported future adjustment roles fail closed pending their source mapper.
  Each read is authenticated and transactional. Pages are bounded/keyset-scoped;
  returning from account/receipt detail preserves list filters. Lock clears data.
- References: SPEC LG-05/06/07, STOCK-01, UNIT-01, MONEY-01, LG-11/LG-12;
  DATA_MODEL supplier signed entries/source recognition; DESIGN S60–S62;
  partial AC-LG-06/07 and AC-P-01/02/07/11. Not full purchasing/claims acceptance.
- Commands and actual results:
  - `./tools/check.ps1 -Only @('m2_suppliers','m0_data_analyze')` (invoked from
    data package as `../../tools/check.ps1`): initial 63 assertions, then final
    68 actual SQLite/Argon2id assertions after zero-charge/role-revocation cases;
    clean analysis, exit 0. `evidence/m2_suppliers.txt`, `m0_data_analyze.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'supplier signed balances and acceptance sources retain filters then clear on lock' --reporter expanded`:
    one affected widget test passed, exit 0; `evidence/m2_supplier_widget.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review supplier payable|review first-run shop|review Unicode name' --reporter expanded`:
    three render tests passed, exit 0; `evidence/m2_supplier_renders.txt`.
    Inspected supplier list, dark account and receipt detail; scrollable source
    tables retain separate units/costs. Flutter renders are not native captures.
  - `$env:CI='true'; ./tools/check_windows.ps1`: clean analysis (5.4s), all 72
    Flutter tests passed (84s), Windows debug build succeeded (44.9s), exit 0.
    Preserved pre-creation logs `evidence/m2_supplier_read_windows_analyze.txt`,
    `m2_supplier_read_windows_tests.txt`, `m2_supplier_read_windows_build.txt`.
- Actual database evidence: Rs2,000 advance gives -200,000 paisa; 95 kg/value
  Rs9,500 accepted from source 100 kg/value Rs10,000 gives payable Rs7,500;
  final 5 kg acceptance gives Rs8,000. Source-only saves do not charge. Literal
  search, list/entry/source/receipt paging, supplier/source cursor scope, live
  Manager/Cashier/logout/role-revoked denial, corrupt-source/zero-charge rejection,
  unchanged financial tables and restart pass. Actual app repository test confirms
  partial receipt and private-session reopen with all twelve migrations.
  No new atomic posting/crash or backup-restore claim is made for these reads.
- Remaining blockers: financial supplier creation/opening/payment/receipt workflows,
  claims/counts/lots/negative-cost settlement, expiry E-04 and broader operations.
  E-15 supplier creation is approved but still under implementation. No new real
  data, deployment, migration or physical-device qualification. Setup usability,
  125% native interaction, printers/scanner/drawer, physical drive/power-loss,
  realistic history and release/pilot gates remain open.
- Exact next action: complete E-15 supplier identity creation with separate review,
  actor-bound durable drafts, atomic identity/request/audit, duplicate protection,
  role/collision/cancel checks, restart and native crash tests, then its Windows
  form. Do not create opening balances, stock, payments or financial caps.

## Implementation checkpoint — M2 slice 37: protected stock loss

7 November 2026. Completed bounded ordinary saleable-stock loss vertical slice.
M0/M1/M2 remain unfinished. Schema remains v12; no dependency change.

- Changed: new `../packages/pos_data/lib/stock_loss.dart`,
  `test/stock_loss_test.dart`, `stock_loss_worker.dart`, `stock_loss_crash_test.dart`;
  `../tools/check.ps1`; Windows `lib/access_repository.dart`, `access_cubit.dart`,
  `app.dart`, `stock_review_view.dart`, `strings.dart`, new `stock_loss_view.dart`;
  actual repository restart tests, widget/render tests, two loss review images
  and updated stock-action images. Contract `../docs/STOCK_LOSS_SLICE.md`, R-20.
- Current Admin/Manager only, within explicit per-role Admin-reviewed loss-cost
  cap; no default production grants. Exact quantity/unit, date, approved bounded
  reason and note are required. Service derives loss cost from current inventory
  quantity/total value, snapshots product and movement version, and shows the
  after-loss quantity/value. No editable cost or selling-price valuation.
- Any product movement invalidates a review, including equal-balance ABA, as do
  changed product and inconsistent cache. Separate fresh same-user PIN approval
  binds actor/session, full command, financial/security revisions and expiry.
  Approval consumption, original loss source, stock/cache, canonical request,
  financial audit, saved review and cap snapshot commit in one transaction.
  Exact saved replay returns the original result. Stale cancellation cannot
  silently acknowledge a committed loss. Lock/restart require fresh access;
  unposted review requires new approval and never posts automatically.
- Existing weighted removal drains all residual value at the last unit. Loss
  cost enters the existing recorded-earnings loss component once; no sale,
  money event or presumed supplier reimbursement. Separate quantity/unit/cost
  columns, historical after-loss snapshot and whole-money formatting are retained.
- References: SPEC LOSS-01, STOCK-01/STOCK-02, UNIT-01, MONEY-01, LG-11/LG-12,
  OPS-01; DATA_MODEL stock/loss/source/audit; ARCHITECTURE live authority/atomicity/
  recovery; DESIGN S31-L/page 56. Partial AC-P-01/02/07/09/11, not full P-09.
- Commands and actual results:
  - Initial new-fixture compile/type issues (accepted-receipt argument and a
    strict exception helper declaration) were corrected. Stock snapshot changes
    explicitly assert StateError; approval failures assert AuthenticationFailure.
    An initial copied crash query misspelled `stock_losses`; corrected the query
    without removing its source-count assertion. App analysis caught a copied
    opening-only getter; corrected it to the actual available-stock condition.
    Initial widget test caught a table overflow; added horizontal scrolling.
    Preserved logs `evidence/m2_stock_loss_initial_failure.txt`,
    `m2_stock_loss_crash_initial_failure.txt`, `m2_stock_loss_widget_initial_failure.txt`.
  - Final affected `./tools/check.ps1 -Only @('m2_stock_loss','m0_data_analyze')`
    (invoked as `../../tools/check.ps1` from data package): 85 actual SQLite/
    Argon2id assertions including unrelated-financial-posting approval rejection
    and actual backup/restore, plus clean data analysis; exit 0. Evidence
    `evidence/m2_stock_loss.txt`, `m0_data_analyze.txt`. Earlier affected run had
    84 passing assertions before adding that final stale-approval regression.
  - `./tools/check.ps1 -Only @('m2_stock_loss_crash','m0_data_analyze')`:
    171 assertions across nine actual process exits and clean data analysis,
    exit 0. Reran `./tools/check.ps1 -Only @('m2_stock_loss_crash')` after correcting
    only the copied console result label to say loss rather than opening.
    Evidence `evidence/m2_stock_loss_crash.txt`, `m0_data_analyze.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'loss reviews recorded cost and unit before separate PIN save and lock clearing' --reporter expanded`:
    one affected presentation test passed, exit 0; `evidence/m2_stock_loss_widget.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review loss cost|review stock quantities' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_stock_loss_renders.txt`.
    Inspected light/dark loss review against page 56: 0.5 | kg | 125 loss,
    1500 | g | 375 after-loss snapshot and visible separate PIN/save. These are
    Flutter renders, not native interactive-device evidence.
  - Final `$env:CI='true'; ./tools/check_windows.ps1`: clean analysis (10.5s),
    all 69 Flutter tests passed (139s), native Windows debug build succeeded
    (49.6s); exit 0. Evidence `evidence/m1_windows_analyze.txt`,
    `m1_windows_tests.txt`, `m1_windows_build.txt`. Final golden comparisons
    ran without image updates.
- Actual database coverage: 500 g of 2,000 g / Rs500 costs Rs125 and leaves
  1,500 g / Rs375. Zero-cost first removal and last-two-piece one-paisa residual
  drain from three pieces/value one paisa preserve zero quantity/zero value.
  Inclusive caps, Cashier/Manager policy denial, invalid precision/dimension/
  insufficient stock, wrong PIN, expiry, changed cap, stale stock and equal-cost
  accepted replenishment ABA, role revocation/relogin, immutable loss history,
  missing-cache rejection, rollback, concurrent retry and lost response are tested.
  Nine actual exits recover one loss/consumed approval/request with earnings once.
  Actual selected-backup restore preserves the unposted water review and requires
  new approval; reposting resolves one loss. Synthetic technical restore authority
  does not authorise shop-data restore. Two real Windows repository before/after
  commit restarts recover exact stock without duplicate loss or money. Widget
  doubles and golden comparisons are presentation checks, not backend tests.
- Remaining: expiry E-04, lot/quarantine disposal, counts/claims/provisional
  negative-cost settlement, supplier/purchase/billing UI and broader reports.
  Setup usability review remains open. Physical Windows interaction/125% scaling,
  scanner/printer/drawer, physical separate-drive/power-loss, realistic history/load,
  installer and pilot remain unqualified. No real data, migration or deployment.
- Exact next action: inspect existing supplier party/entry and accepted-receipt
  contracts, then add the authenticated supplier list with signed balances and
  source details as the next purchasing vertical slice. Keep supplier advances,
  accepted liabilities and unaccepted pending/disputed goods distinct. Resolve
  any genuinely missing creation/opening permission before enabling those writes.

## Implementation checkpoint — M2 slice 36: protected original stock entry

7 November 2026. Completed bounded non-expiry stock-opening vertical slice.
M0/M1/M2 remain unfinished; schema remains v12 and dependencies unchanged.
No real-shop data, migration or deployment is authorised or used.

- Changed: new `../packages/pos_data/lib/stock_opening.dart`,
  `test/stock_opening_test.dart`, `stock_opening_worker.dart`,
  `stock_opening_crash_test.dart`; `../tools/check.ps1`. Windows
  `lib/access_repository.dart`, `access_cubit.dart`, `app.dart`,
  `stock_review_view.dart`, `strings.dart`, new `stock_opening_view.dart`;
  actual repository/restart, widget and visual tests, two opening review images
  and updated stock-action images. Contract `../docs/STOCK_OPENING_SLICE.md`, R-19.
- Admin reviews explicit per-role maximum total cost before entry; production
  has no default grants. Current Admin/Manager only, Cashier denied. Positive
  exact quantity, dimension-compatible explicit unit, evidenced nonnegative
  total cost, valid cutover date and required note are frozen under an immutable
  actor-bound draft. Existing pc/g/ml and kg/L scales are retained. Blank cost
  is rejected; explicit evidenced zero follows the existing valuation contract.
- Separate fresh same-user PIN approval binds the full reviewed snapshot,
  actor/session, financial/security revisions and 30-second expiry. Commit
  rechecks role/cap, unchanged product, no earlier movement and ledger/cache
  integrity. One outer transaction consumes approval and saves original source,
  movement/cache, financial request/audit, saved review and cap/approval snapshot.
  Exact committed retries acknowledge one result; conflicting reuse fails.
- Durable pending review survives interruption; no automatic posting. Saved
  outcomes remain until Done, unposted cancellation is explicit and stale cancel
  cannot acknowledge an uncertain saved result. Restart/lock requires a new
  session; unposted review requires a fresh PIN. Repository owns private sessions
  and serial lease. Units have separate columns and whole money omits `.00`.
  Original opening creates no sale, party liability, cash event or revenue.
- References: SPEC STOCK-01/STOCK-02, MONEY-01, UNIT-01, LG-11/LG-12, OPS-01;
  DATA_MODEL stock source/ledger/cache and atomic request/audit; ARCHITECTURE
  approval/transaction/recovery; DESIGN S30–S34/page 17. Partial AC-P-01/02/05/07/11.
- Commands and actual results:
  - Initial direct service test had a test API compile error in the role-change
    fixture; corrected to the existing positional API. Next test exposed the
    new fault adapter mapping `ledger` instead of the writer's `stock` boundary.
    Corrected instrumentation; rollback assertions were retained. Initial app
    analyzer also caught a duplicate UI-double counter; renamed the new counter.
    A restricted formatter SDK lookup failed and was rerun in the permitted
    native environment. None of these failed attempts is counted as a pass.
  - `./tools/check.ps1 -Only @('m2_stock_opening','m2_stock_opening_crash','m0_data_analyze')`:
    74 actual SQLite/Argon2id assertions, 162 crash assertions across nine actual
    process exits, clean data analysis; exit 0. Added immutable-source/product
    change and selected-backup restore cases afterward.
  - Final affected `./tools/check.ps1 -Only @('m2_stock_opening','m0_data_analyze')`
    (invoked as `./../../tools/check.ps1` from data package): 87 actual database
    assertions including actual snapshot/restore and clean analysis, exit 0.
    Evidence `evidence/m2_stock_opening.txt`, `m2_stock_opening_crash.txt`,
    `m0_data_analyze.txt`. Crash implementation unchanged by the added tests.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'opening requires exact fields and distinct reviewed PIN save, then lock clears' --reporter expanded`:
    one affected UI test passed, exit 0; `evidence/m2_stock_opening_widget.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review exact opening|review stock quantities' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_stock_opening_renders.txt`.
    Inspected both opening themes: explicit 2 | kg | 500 and separate PIN/save.
    Flutter renders are not native-window hardware evidence.
  - Final `$env:CI='true'; ./tools/check_windows.ps1`: clean analysis (5.5s),
    all 65 Flutter tests passed (73s), native Windows debug build succeeded
    (50.9s); exit 0. Evidence `evidence/m1_windows_analyze.txt`,
    `m1_windows_tests.txt`, `m1_windows_build.txt`. Final visual comparisons ran
    without updating golden images.
- Actual coverage: inclusive Admin Rs500 cap, lower Manager cap, no default caps,
  wrong PIN/Cashier/Manager policy denial, expiry and stale security/financial
  revisions, role revocation/fresh login, product snapshot rejection, 2 kg =
  2,000 g at Rs500, 1.250 L = 1,250 ml, evidenced zero, immutable posted evidence,
  cancellation, before-commit rollback and lost after-commit response. Actual
  concurrent retries retain one source and consumed approval. Nine abrupt exits
  recover through staging and every posting boundary to one opening. Actual
  selected backup restore retains original rice cost/source/approval and removes
  the later synthetic water opening. This uses synthetic technical authority,
  not permission to restore shop records. Two real Windows repository restarts
  independently resolve before/after commit with no duplicate stock or money.
  UI double/render checks are presentation evidence, not backend calculations.
- Remaining blockers: expiry E-04, lots/counts/claims/negative-cost settlement,
  purchasing/billing/reports and wider protected commands. Setup usability review
  remains open. Target Windows interaction/125% scaling, physical printer/scanner/
  drawer, separate-drive/power-loss, realistic history/load, installer and pilot
  gates are unqualified. No full M0/M1/M2 completion claim.
- Exact next action: integrate a protected non-expiry stock-loss vertical slice
  for existing products, using current weighted-cost preview, exact quantity/unit,
  approved loss reason, reviewed role caps and fresh action-bound approval.
  Recheck current balance/value and ledger integrity inside atomic posting;
  preserve durable review/recovery, last-unit cost drain and duplicate protection.
  Keep disposal separate from sales, supplier reimbursement and expiry eligibility.

## Implementation checkpoint — M2 slice 35: stock review before opening entry

7 November 2026. Completed the bounded read-side vertical slice supporting
original stock-opening review. M0/M1/M2 remain unfinished. Schema remains v12;
no new financial posting permission or unreviewed cap is granted.

- Changed: `../packages/pos_data/lib/stock_review.dart`,
  `test/stock_review_test.dart`, `../tools/check.ps1`; Windows
  `lib/access_repository.dart`, `access_cubit.dart`, `app.dart`,
  `catalogue_view.dart`, `strings.dart`, new `stock_review_view.dart`;
  actual repository, widget and render tests; new light/dark stock images and
  catalogue action images. Contract: `../docs/STOCK_REVIEW_SLICE.md`, R-18.
- Active Admin/Manager review shows saleable/quarantine quantities and recorded
  total cost with explicit base-unit columns, whole money without `.00`,
  business dates, actor/source references and bounded keyset movement pages.
  One transaction validates current role and union-key ledger/cache agreement.
  Missing/orphan/mismatched cache rows block valuation instead of silently
  creating zeros or repairs. Genuine empty stock remains distinct from posting
  an opening. Each page refreshes current positions; multi-page history is not
  a frozen issued statement. Lock removes the sensitive view.
- References: SPEC STOCK-01/STOCK-02, UNIT-01, MONEY-01, LG-11/LG-12;
  DATA_MODEL stock ledger/cache and missing-cache reconciliation;
  ARCHITECTURE serial ownership/authenticated use cases; DESIGN S30 and supplied
  page 17 (Manager/Admin valuation). Partial AC-P-01/02/07/11.
- Commands and actual results:
  - Initial direct `dart run test/stock_review_test.dart` failed because the new
    synthetic loss fixture supplied an unsupported reason. Corrected it to the
    existing approved `damaged` value; production validation was unchanged.
  - `./tools/check.ps1 -Only @('m2_stock_review','m0_data_analyze')` exited 0:
    35 actual SQLite assertions and clean data analysis. Evidence:
    `evidence/m2_stock_review.txt`, `m0_data_analyze.txt`.
  - From app, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review stock quantities|review catalogue base' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_stock_review_renders.txt`.
    Inspected both stock themes against DESIGN/page 17; source history scrolls
    horizontally when wider than the available area. These are Flutter renders,
    not native interactive inspection.
  - Final `$env:CI='true'; ./tools/check_windows.ps1` exited 0: clean app
    analysis (17.2s), all 61 Flutter tests passed (113s), native Windows debug
    build succeeded (63.2s). Evidence `evidence/m1_windows_analyze.txt`,
    `m1_windows_tests.txt`, `m1_windows_build.txt`. No golden update was used in
    this final comparison run. Actual database/repository tests are distinguished
    above from widget doubles and rendered-image comparisons.
- Actual database coverage: synthetic original opening 2,000 g / Rs500 followed
  by 500 g damage produces 1,500 g / Rs375; movement cost is -Rs125. Pages retain
  source/date/actor and exact values. Read operations leave all checked financial
  tables unchanged. Manager read/Cashier denial, logged-out sessions, invalid
  cursors/limits, missing/orphan/wrong-cost cache rejection and reopen pass.
  The Windows repository test separately covers private-session lock/restart
  and empty stock without inventing cache rows. Widget doubles test unit/money
  rendering, theme preservation and lock clearing.
- Remaining: protected stock-opening command/review, reviewed limits/one-use
  approval and durable pending posting remain next; this slice does not certify
  new atomic posting or duplicate-submit behavior. Existing opening/loss writer
  is synthetic fixture preparation only. Expiry E-04, broader valuation,
  lots/counts/claims, purchases/billing/reports and setup usability remain open.
  Physical Windows interaction/125% scaling, scanner/printer/drawer, external
  disk/power-loss, realistic history performance and installer gates remain
  unqualified. No real records, migration or deployment used.
- Exact next action: implement the protected non-expiry original-stock-opening
  command for existing products using explicit quantity/unit, evidenced total
  cost/date/note, reviewed role caps and fresh action-bound approval. Preserve
  a durable reviewed request, enforce no prior movement, and test atomic posting,
  duplicate requests, stale authority and restart/crash recovery before exposing
  its entry/review form. Keep purchases, revenue and saved prices separate.

## Implementation checkpoint — M2 slice 34: reviewed saved prices/history

2 November 2026. Owner approved E-14 positive Admin/Manager saved-price changes.
Completed bounded pricing slice; M0/M1/M2 remain unfinished. Bill-only overrides,
stock valuation and historical postings remain separate. Setup review stays open.

- Changed: `../packages/pos_core/lib/saved_price.dart`, `test/saved_price_test.dart`;
  canonical `../packages/pos_data/sql/012_saved_prices.sql` and identical Flutter
  asset; data `lib/database.dart`, `application_database.dart`, `recovery.dart`,
  new `saved_prices.dart`; new price fixture, saved-price/upgrade/crash tests and
  worker; `../tools/check.ps1`. Windows `access_repository.dart`, `access_cubit.dart`,
  `app.dart`, `catalogue_view.dart`, `strings.dart`, new `saved_price_view.dart`,
  real repository/widget/render tests; three new price images and intentionally
  updated catalogue action images. No dependency change; schema is now v12.
- Prices start Not set; no historical/default price inferred. Immutable price
  revisions snapshot product name/base, previous rate/unit/source, new explicit
  rate/unit/conversion, actor, reason and entered UTC. Derived current view,
  strict positive integer paisa, dimension/chain/FK/audit reconciliation and
  immutable priced-base guards protect integrity. Rates stay per entered unit;
  BigInt/half-up final quantity pricing avoids rounded per-base-price conversion.
- Actor-bound durable review freezes the old price and expected revision. Live
  role/product/revision checks reject stale and ABA contexts. History/request/
  audit commit together; retries never rewind later prices. Restart preserves
  unposted reviews or saved outcomes for explicit confirmation/acknowledgement.
  UI requires positive amount, unit, reason and separate Save; history has
  separate old/new unit columns. Whole money omits `.00`; decimals/theme/lock
  behavior and before/after-commit real repository recovery are tested.
- References: STOCK-01, MONEY-01, UNIT-01; DATA_MODEL saved price/history and
  atomic requests/audit; DESIGN S20–S24 and explicit price-update distinction.
  Partial AC-P-01/02/07/10/11, historical sale snapshot subset. E-14, R-17;
  `../docs/SAVED_PRICES_SLICE.md`.
- Commands and actual results:
  - Initial `./tools/check.ps1 -Only @('m2_price_domain','m2_saved_prices','m0_core_analyze','m0_data_analyze')`:
    38 exact price assertions, 58 actual saved-price DB assertions, clean analysis,
    exit 0. Added direct SQL type/zero/chain, changed-unit and bill-only cases.
  - Final `./tools/check.ps1 -Only @('m2_price_domain','m2_saved_prices','m2_price_upgrade','m2_price_crash','m0_core_analyze','m0_data_analyze')`:
    38 exact price assertions, 68 actual SQLite/Argon2id price assertions,
    73 actual v11→v12 upgrade/restore assertions, 72 crash assertions across six
    actual process exits, clean core/data analysis; exit 0. Evidence
    `evidence/m2_price_domain.txt`, `m2_saved_prices.txt`, `m2_price_upgrade.txt`,
    `m2_price_crash.txt`, `m0_core_analyze.txt`, `m0_data_analyze.txt`.
  - From app directory,
    `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'saved price requires positive exact amount, unit, reason and separate confirmation' --reporter expanded`:
    affected widget test passed, exit 0; `evidence/m2_price_widget.txt`.
  - From app directory,
    `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review separate saved|review catalogue base' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_price_renders.txt`. Inspected
    old/new differing units, retained history/completed state in dark theme and
    catalogue price action. Final review labels the old value Previous.
  - Final `./tools/check_windows.ps1`: clean analysis (3.4s), all 58 Flutter tests
    passed (69s), native Windows debug build succeeded (31.4s); exit 0. Evidence
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Coverage: exact Rs265/kg×500g=Rs132.50 and half-paisa boundaries, explicit
  dimensions, positive/range/precision rejection, direct SQL fractional paisa/
  zero/invalid chain rejection, current and role-revoked authority, actor conflict,
  concurrent save/retry, stale and ABA reviews, cancellation, immutable old/new
  units and priced base, exact financial rows unchanged during price edits.
  Actual stock-opening and named-sale fixtures verify original Rs125 amount/
  Rs50 COGS and persisted rate; a bill-only rate leaves saved price/history intact.
  Six abrupt process exits, v11 historical-row preservation, interrupted upgrade
  preparation/retry, actual selected v12 price-history restore and two actual
  Windows repository before/after-commit restarts pass. UI doubles/renders and
  pure arithmetic are identified separately from backend financial tests.
- Remaining blockers: expiry E-04, unfinished valuation/correction/domain and
  operational stock/purchasing/billing UI. This slice does not implement held-cart
  price revalidation, below-cost/override approvals, pack conversions or automatic
  use of saved rates in the unfinished checkout. Management price history loads
  retained product rows; realistic history performance/filtering remains open.
  Selected old-schema live restore conversion, full historical financial suite
  rerun, installer, target hardware/media/power-loss and native 125% qualification
  are not claimed. No real-shop data/deployment/migration; preview not reset.
- Exact next action: inspect existing original-stock-opening posting, live
  authority and reviewed role-cap contracts; integrate a bounded non-expiry
  stock-opening vertical slice for existing catalogue products with explicit
  quantity/unit, evidenced total cost, review, atomic idempotent posting and
  restart/recovery tests. Keep openings separate from purchases/revenue and
  ask only for genuinely unresolved business policy while continuing independent
  work. Do not invent quantities, costs, lots or supplier balances.

## Implementation checkpoint — M2 slice 33: safe kiryana templates

2 November 2026. Completed bounded optional-template slice. No permission,
financial policy, schema or dependency change; v11 and E-12 authority retained.
M0/M1/M2 remain unfinished. Setup-usability review remains open.

- Changed: `../packages/pos_core/lib/product_templates.dart`, new
  `test/product_templates_test.dart`; `../packages/pos_data/lib/product_creation.dart`,
  new `test/product_templates_test.dart`, source-reference assertions in actual
  product crash test/worker; `../tools/check.ps1`;
  `../apps/munshi_windows/lib/product_form_view.dart`, `strings.dart`, existing
  real product repository restart tests, widget/render tests, three new template
  images and updated optional-section product-form image.
- Three immutable kiryana references suggest sealed pieces, loose weight or
  loose volume. The optional section starts collapsed. Selection previews only;
  use/keep/dismiss is explicit before review. Edited names/current units survive
  selection/dismissal/theme changes. A sealed rice bag can retain `pc` when a
  weight template is considered. No name/brand/stock/cost/price/barcode/expiry/
  supplier/tracking defaults are supplied, and no saved product is edited.
- Reviewed product request/audit optionally retains template ID/revision. Old
  three-field payloads and fingerprints remain unchanged; five-field references
  are validated and survive retry/restart/interruption. Confirmed product unit
  remains authoritative even when it differs from the template suggestion.
- References: PRODUCT-01, UNIT-01; DATA_MODEL defaults/provenance and saved-item
  ownership; DESIGN S20–S24, optional sections and theme/draft preservation;
  partial AC-P-01/06/10/11. R-16; `../docs/PRODUCT_TEMPLATES_SLICE.md`.
- Commands and actual results:
  - `./tools/check.ps1 -Only @('m2_template_domain','m2_template_database','m2_product_creation','m2_product_creation_crash','m0_core_analyze','m0_data_analyze')`:
    70 template suggestion/domain assertions, 25 actual template product SQLite
    assertions, 67 existing actual product assertions covering old payloads,
    66 crash assertions across six actual process exits with template provenance,
    clean core/data analysis; exit 0. Evidence `evidence/m2_template_domain.txt`,
    `m2_template_database.txt`, `m2_product_creation.txt`,
    `m2_product_creation_crash.txt`, `m0_core_analyze.txt`, `m0_data_analyze.txt`.
  - From app directory,
    `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --name 'templates preserve|product needs explicit' --reporter expanded`:
    two widget tests passed, exit 0; `evidence/m2_templates_widget.txt`.
  - From app directory,
    `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review optional template|review product draft' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_templates_renders.txt`. Updated
    the product-form baseline for its optional section; generated/inspected
    template options and retained piece-unit/reference review in both themes.
  - Final `./tools/check_windows.ps1`: clean analysis (5.5s), all 54 Flutter tests
    passed (65s), native Windows debug build succeeded (27.4s); exit 0. Evidence
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Coverage: all three suggestions versus empty/piece/weight/volume edited
  drafts, unchanged names, explicit keep/use behavior, provenance conflict and
  unsupported-reference rejection, old request compatibility, new request
  interruption/retry/restart, unchanged existing stock and used-unit SQL guard,
  real Windows repository before/after-commit source recovery, UI choice/theme/
  lock preservation. Domain/widget/render checks are not financial backend tests.
  Actual stock opening is a separate existing-command fixture; no full historical
  financial suite, binary downgrade or installer qualification claimed.
- Remaining blockers: expiry E-04, unfinished valuation/correction/domain and
  operational UI work. Saved pricing/history, packs, richer reusable settings,
  broader editing, profile switching and stock/purchasing/billing remain open.
  Native 125%, target scanner/printer/drawer, physical backup media/power loss
  and full-app usability gates remain unqualified. Synthetic preview data was
  not reset; no real-shop data, deployment or migration used or approved.
- Exact next action: inspect STOCK-01, existing numeric/price storage and role
  cap contracts; implement separate reviewed saved-price changes with immutable
  old/new/unit/actor/reason history and real database tests. Keep bill-only
  overrides separate. Ask a focused concrete policy question only for genuinely
  unspecified price-change authority while progressing independent work.

## Implementation checkpoint — M2 slice 32: categories and exact barcodes

2 November 2026. Completed bounded catalogue metadata vertical slice. Owner
approved Admin/Manager access in E-13; no money/stock/expiry policy changed.
M0/M1/M2 remain unfinished. Setup-usability review remains open.

- Changed: `../packages/pos_data/sql/011_catalogue.sql` and identical Flutter
  asset; `lib/database.dart`, `application_database.dart`, `recovery.dart`,
  `catalogue.dart`, new `catalogue_metadata.dart`; new catalogue fixture,
  metadata/upgrade/crash tests and worker; `../tools/check.ps1`.
  Windows `access_repository.dart`, `access_cubit.dart`, `app.dart`,
  `catalogue_view.dart`, `strings.dart`, new `catalogue_metadata_view.dart`,
  corresponding actual repository/widget/render tests, three new metadata render
  images and intentionally updated catalogue light/dark images.
- Additive schema v11 starts categories/grouping/barcodes empty and preserves
  existing product units, financial rows and pending product drafts. Existing
  safety-backed startup upgrade and canonical recovery validation include v11.
  Exact-text global barcode uniqueness, FK links, immutable metadata, and
  request/actor/audit-payload reconciliation prevent ambiguous scanner identity.
  Leading zeroes and case remain intact. No barcode/stock/cost/price inferred.
- Reviewed Admin/Manager category creation, initial grouping and unused barcode
  linking now have durable draft/save/acknowledgement/cancellation and replay
  handling. Live actor/product/unit checks happen in the transaction. Current
  links are displayed in Manage; Cashier mutation controls are hidden and the
  service denies them. Authenticated exact barcode lookup and product search work.
  Category edits/reclassification and barcode deletion/reassignment stay unavailable.
- References: PRODUCT-01, UNIT-01; DATA_MODEL categories/products/units/barcodes
  and atomic requests/audit; DESIGN S20–S24. Partial AC-P-01/06/07/10/11 only.
  E-13, R-15 and `../docs/CATALOGUE_METADATA_SLICE.md` describe the boundaries.
- Commands and actual results:
  - Initial metadata DB run failed reconciliation because the saved audit target
    used the draft key instead of the saved request key. Preserved
    `evidence/m2_catalogue_metadata_initial_reconciliation.txt`; fixed the audit
    link and retained the reconciliation check.
  - Initial checks ran while reconciliation SQL was strengthened. That caused
    a canonical hash mismatch with the already-copied crash worker and Flutter
    asset bundle; also exposed expected missing/changed render baselines.
    Preserved `evidence/m2_catalogue_metadata_schema_changed_during_check.txt`
    and `m2_catalogue_metadata_initial_ui_checks.txt` (49 passed, three failed,
    exit 1). Restarted checks against the finalized canonical SQL; no assertions
    weakened and no unknown schema accepted.
  - Final `./tools/check.ps1 -Only @('m2_catalogue','m2_catalogue_metadata','m2_catalogue_upgrade','m2_catalogue_metadata_crash','m0_data_analyze')`:
    21 existing catalogue assertions, 60 metadata assertions, 83 v10→v11
    upgrade/actual-restore assertions, 60 crash assertions across six real process
    exits, clean data analysis; exit 0. Logs `evidence/m2_catalogue.txt`,
    `m2_catalogue_metadata.txt`, `m2_catalogue_upgrade.txt`,
    `m2_catalogue_metadata_crash.txt`, `m0_data_analyze.txt`.
  - From app directory,
    `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review exact barcode|review catalogue base' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_catalogue_metadata_renders.txt`.
    Inspected metadata form, dark exact barcode review and updated catalogue.
  - Final `./tools/check_windows.ps1`: clean analysis (3.8s), all 52 Flutter tests
    passed (72s), native Windows debug build succeeded (37.0s); exit 0.
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Coverage: exact zeroes/case, barcode search, duplicate and competing link
  blocking, SQL immutability/uniqueness, actor isolation/role denial, mismatched
  audit-payload detection, atomic rollback and uncertain result, cancellation,
  six abrupt process exits, durable review/result restart, actual v11 backup/
  restore, interrupted v10 upgrade preparation and exact old-row preservation.
  Upgrade fixtures include actual stock-opening value and saved product draft;
  no classifications are invented. Real Windows repository restart retains
  category/barcode identity. UI doubles/screenshots are presentation checks,
  not financial backend tests. No full historical financial suite rerun claimed.
- Remaining blockers: expiry E-04 and unfinished valuation/correction/domain/UI
  work; templates, saved pricing/history, packs and broader product editing,
  operational stock/purchasing/billing, full reports remain unfinished. Selected
  old-schema live restore conversion remains unsupported. Physical scanner,
  printer/drawer, backup media, power-loss, installer and native 125% workflow
  qualification remain open. Synthetic preview data was not reset; no real-shop
  records, deployment or migration approved or used.
- Exact next action: implement the bounded kiryana template/default selection
  slice under PRODUCT-01/AC-P-10, with explicit measurement confirmation and
  tests that edited drafts/used units survive template changes and that no stock,
  price, cost, barcode or supplier balance is invented. Then continue saved-price
  history and stock-opening UI after checking their existing authority contracts.

## Implementation checkpoint — M2 slice 31: reviewed product identity creation

2 November 2026. Owner approved E-12 Admin/Manager product creation in this chat.
M0/M1/M2 remain unfinished; setup-usability feedback remains open for later review.

- Changed: `../packages/pos_data/lib/product_creation.dart`,
  `test/product_creation_test.dart`, `test/product_creation_crash_test.dart`,
  `test/product_creation_worker.dart`, `../tools/check.ps1`;
  `../apps/munshi_windows/lib/product_form_view.dart`, `catalogue_view.dart`,
  `access_repository.dart`, `access_cubit.dart`, `app.dart`, `strings.dart`;
  real repository, widget and render tests. Four new product render images and
  intentionally updated catalogue light/dark images. Canonical SQL remains v10;
  no dependency change, financial posting change or real-record migration.
- Product name and explicit pieces/weight/volume identity are reviewed before
  Save. Admin/Manager authority and actor/payload match are checked in the data
  transaction. Durable nonsecret draft, product identity, idempotent saved result,
  immutable audit and explicit acknowledgement/cancellation use existing tables.
  Drafts/outcomes recover after restart without automatic posting. Concurrent
  first save and committed retries create one product. No stock/cost/price/lot/
  barcode inferred; a sealed bag can remain `pc`. Cashier creation is hidden and
  independently rejected by the service. Used-base-unit SQL guard is unchanged.
- References: PRODUCT-01, UNIT-01; DATA_MODEL products/units and immutable audit;
  DESIGN S20–S24 and theme/draft preservation. Partial AC-P-01/06/07/10/11.
  Permission E-12; engineering R-14; `../docs/PRODUCT_CREATION_SLICE.md`.
- Commands/results:
  - `./tools/check.ps1 -Only @('m2_product_creation','m2_product_creation_crash','m0_data_analyze')`:
    65 product DB assertions at that run, 54 crash assertions with six actual
    process exits (stage/product/request/audit/before-commit/after-commit), clean
    analysis, exit 0. Then added live role-demotion tests;
    `./tools/check.ps1 -Only @('m2_product_creation','m0_data_analyze')` passed
    67 actual SQLite/Argon2id assertions and clean analysis, exit 0.
    Evidence `evidence/m2_product_creation.txt`, `m2_product_creation_crash.txt`,
    `m0_data_analyze.txt`.
  - Initial DB fixture failed startup stock reconciliation, then ledger/request/
    audit validation because manually seeded guard stock was incomplete. Preserved
    `evidence/m2_product_creation_initial_fixture.txt` and
    `m2_product_creation_initial_ledger_fixture.txt`. Replaced that fixture with
    actual established `PositiveStockWriter.openingStock`; did not relax startup
    checks. Verified no creation stock before this separate guard fixture.
  - Targeted Flutter product test initially failed because its helper only found
    filled buttons while Done is outlined. Preserved `m2_product_widget_initial.txt`;
    corrected finders. Product/catalogue targeted tests then passed, exit 0,
    `evidence/m2_product_widget.txt`.
  - Initial full Windows checks: clean analysis; 47 passed, one catalogue render
    test failed from the new Add product action/help text, exit 1. Preserved
    `evidence/m2_product_initial_ui_checks.txt`. Inspected changed catalogue image.
  - From app directory, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review product draft|review catalogue base' --reporter expanded`:
    two render tests passed, exit 0; `evidence/m2_product_renders.txt`. Inspected
    product form, exact piece-bag review in dark theme, and catalogue images.
  - Final `./tools/check_windows.ps1`: clean analysis (3.0s), all 49 Flutter
    tests passed (60s), native Windows debug build succeeded (42.2s), exit 0.
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Final test-only cleanup uses a resolved canonical workspace path. From app
  directory, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_database_test.dart --name 'real product' --reporter expanded`:
  both real product repository restart tests passed, exit 0; evidence
  `evidence/m2_product_repository.txt`.
- Coverage: validation/explicit units, actor isolation, Cashier denial, live
  Manager demotion/re-auth denial, transactional rollback, concurrent creation,
  uncertain commit, cancelled request, later independent product retained,
  restart/result recovery, used-unit SQL rejection, FK/auth/stock reconciliation,
  app repository before/after-commit recovery and UI theme/lock/role visibility.
  UI doubles/screenshots are presentation checks, not financial backend tests.
  Actual financial opening is used only for the guard fixture. No full historical
  financial suite rerun or real hardware/installer qualification is claimed.
- Remaining blockers: expiry E-04, remaining negative-stock/valuation/corrections,
  categories/templates/barcodes/prices/conversions/editing and operational stock/
  purchasing/billing UI remain unfinished. Native interactive 125% scaling,
  physical backup-media, scanner/printer/drawer and full-app usability review
  remain open. Preview synthetic data was not reset; no real-shop deployment.
- Exact next action: implement versioned category/barcode catalogue metadata
  with unique barcode identity constraints and v10 upgrade/restore preservation
  tests before adding its UI. Preserve used units and historical snapshots;
  inspect authority contracts and ask only for genuinely unspecified catalogue
  mutation permissions. Keep expiry-dependent behavior blocked and do not infer
  stock, cost or prices from templates.

## Implementation checkpoint — M2 slice 30: authenticated catalogue list

2 November 2026. Completed read-only vertical slice; M0/M1/M2 remain unfinished.
Owner reports Admin setup is difficult, and asked to continue development with
complete-app review later. Recorded as an open usability issue in
`../docs/CATALOGUE_READ_SLICE.md`; no protection or review requirement waived.

- Changed: `../packages/pos_data/lib/catalogue.dart`,
  `test/catalogue_test.dart`, `../tools/check.ps1`;
  `../apps/munshi_windows/lib/catalogue_view.dart`, `access_repository.dart`,
  `access_cubit.dart`, `app.dart`, `strings.dart`; corresponding widget/render
  tests and catalogue light/dark goldens. Two workspace goldens intentionally
  updated after inspecting the new Products entry. No schema/dependency changes.
- Current-session authenticated Drift query returns stable product IDs, names,
  separate base units, literal name/ID search and bounded ID-cursor pagination.
  Read-only list is available to active roles; no costs, balances, stock, prices,
  mutations or inferred templates exposed. Search draft survives theme changes;
  lock discards catalogue state. Empty fresh catalogue stays empty.
- References: PRODUCT-01, UNIT-01, DATA_MODEL products/units; DESIGN S20–S24 and
  quiet tables. Partial AC-P-01/06/10 only. R-13 records engineering scope.
- Commands and actual results:
  - `./tools/check.ps1 -Only @('m2_catalogue','m0_data_analyze')`: 21 actual
    SQLite/Argon2id catalogue assertions, clean data analysis, exit 0.
    Evidence `evidence/m2_catalogue.txt`, `m0_data_analyze.txt`.
  - Initial `./tools/check_windows.ps1 -Only @('analyze','tests')`: clean analysis;
    42 tests passed, two workspace screenshot comparisons failed from the new
    Products button, exit 1. Preserved `evidence/m2_catalogue_initial_ui_checks.txt`.
    Inspected changed screenshot before updating expected workspace images.
  - From app directory, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_visual_test.dart --update-goldens --name 'review catalogue|review first-run shop identity|review Unicode'`:
    three render tests passed, exit 0; `evidence/m2_catalogue_renders.txt`.
    Inspected catalogue light/dark images. Other baselines remain unchanged.
  - Final `./tools/check_windows.ps1 -Only @('analyze','tests')`: clean analysis
    (5.7s), all 45 Flutter tests passed (58s), exit 0. Logs
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`.
- Coverage: piece-labelled oil pack versus loose rice grams/volume millilitres,
  Urdu literal search, wildcard and injection-shaped input, pagination, runtime/
  logged-out rejection, Admin/Manager/Cashier reads, no financial rows or FK
  failures; UI search, explicit unit, theme draft retention and lock clearing.
  UI doubles/render checks are not financial backend tests. Existing actual
  app restore/opening/backup/authentication regressions passed in the full run.
- Limitations/blockers: read-only slice creates no new products. Catalogue
  creation/categories/barcodes/prices/conversions remain unfinished. Expiry E-04,
  remaining valuation/correction work and native 125%/physical-device qualification
  remain open. No new Windows executable build or full historical financial suite
  run for this slice; running preview was not replaced or reset. No real data used.
- Exact next action: implement authenticated, idempotent non-expiry product
  creation with explicit piece/weight/volume identity and transaction/audit tests,
  preserving used units and historical snapshots. Inspect existing role-cap
  contracts first; ask a focused question only for genuinely unspecified mutation
  permission. Then integrate the reviewed product form. Do not invent stock,
  cost, saved price or barcode from product names/templates.

## Implementation checkpoint — M1 slice 29: durable appearance

2 November 2026. Completed bounded nonfinancial settings slice. Optional dua stays
off; no policy, schema, financial arithmetic or historical migration changes.

- Changed: `../packages/pos_data/lib/appearance.dart`, new
  `test/appearance_test.dart`, preference retention assertions in
  `test/schema_upgrade_test.dart`, runner in `../tools/check.ps1`;
  `../apps/munshi_windows/lib/main.dart`, `app.dart`, `strings.dart`, actual-file
  widget test and retention assertions in existing real restore repository tests.
- Light/dark choice is read before first frame and stored under `home/appearance`
  outside binaries/current DB. Exclusive lock, flushed unpublished record and
  immutable revisions preserve the last published choice across interrupted
  save/result. Unknown, damaged, future or redirected material is preserved.
  Preference failure defaults to light and visibly warns that changes may be
  session-only; financial operations/login are not blocked. Existing drafts,
  PIN privacy and theme action availability remain intact. No pruning introduced.
- References: PLAN M1 settings/themes, DESIGN S96 and draft/theme preservation,
  ARCHITECTURE data-location/migration expectations; relevant AC-P-11 upgrade/
  restore subset. Appearance-only filesystem checks are nonfinancial storage
  checks, not backend financial tests. Contract `../docs/APPEARANCE_SLICE.md`, R-12.
- Commands/results:
  - `./tools/check.ps1 -Only @('m1_schema_upgrade','m1_appearance','m0_data_analyze')`:
    101 actual schema-upgrade assertions (including appearance retention), 17
    real appearance filesystem assertions, clean data analysis, exit 0. Evidence
    `evidence/m1_schema_upgrade.txt`, `m1_appearance.txt`, `m0_data_analyze.txt`.
  - Initial `./tools/check_windows.ps1` exposed narrowed footer goldens and a
    stalled new widget fixture caused by starting file I/O in fake time. Stopped
    that run explicitly (interrupted, exit 1); preserved partial output in
    `evidence/m1_appearance_initial_ui_checks.txt`. Corrected footer stretch and
    started/awaited test I/O in runAsync; did not change golden baselines.
  - From `../apps/munshi_windows`, `C:/src/flutter/bin/flutter.bat test --no-pub test/access_widget_test.dart --plain-name 'appearance persists across app restart without erasing a PIN draft'`:
    affected actual-file widget test passed, exit 0.
  - Final `./tools/check_windows.ps1`: clean analysis (3.0s), all 43 Flutter tests
    passed (56s), debug Windows build succeeded (37.3s), exit 0. Evidence
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Coverage: actual new store instances/restart, interrupted publication/result,
  repeated selection, preserved unknown/damaged bytes, actual v7→v8 database
  upgrade, appearance retained in installed/rolled-back/committed app restore
  tests, PIN draft preserved during theme change, app restart and failure warning.
  Existing 11 render tests pass unchanged. No full historical financial suite or
  actual installer/binary replacement certification is claimed.
- Gate audit: Windows project, exact domain/data boundary, serial owner,
  authentication/reviewed approvals, durable request recovery, current-schema
  consistent backups/restore, shop/register/original openings and basic appearance
  settings now have implementation evidence. Native interactive/125% scaling,
  realistic-history performance and target physical media/printer/scanner/drawer
  checks remain unqualified. Old-schema selected restore candidates remain
  unsupported/fail-closed. E-04 expiry and broader E-05/domain/UI remain unfinished;
  M0/M1 are not declared complete. Relevant M1 posting foundation supports the
  next bounded non-expiry catalogue slice; this does not waive any open gate.
- Exact next action: read PRODUCT-01/UNIT-01 and DATA_MODEL catalogue contracts,
  inspect existing product schema and mockups, then implement the first authenticated
  catalogue/product vertical slice with explicit units and synthetic database
  tests. Do not create stock or infer cost/price/barcode from templates; keep
  expiry-dependent behavior blocked and ask only for genuinely missing business
  permissions. No real-shop data, migration, restore or deployment is authorized.

## Implementation checkpoint — M1 slice 28: Windows restore review/outcomes

2 November 2026. Completed bounded Windows integration of approved E-10.
E-11 app repair remains disabled; no real data or deployment involved.

- Changed: `../apps/munshi_windows/lib/access_repository.dart`,
  `access_cubit.dart`, `app.dart`, `local_backups_view.dart`, `strings.dart`,
  new `restore_view.dart`; new controlled UI fixture and actual repository,
  widget and render tests. `../packages/pos_data/lib/protected_restore.dart`
  now includes selected backup creation UTC in the frozen fingerprint.
  No schema, financial arithmetic or historical SQL changed.
- Admin supplies an existing absolute backup folder and reason; no native file
  picker dependency added. Separate review shows resolved folder, creation UTC,
  full database hash, reason, replacement consequences and obscured fresh PIN.
  PIN clears before async submission. Cubit preserves draft review across busy/
  error/background updates and existing privacy/epoch protections remain active.
  Repeated Enter submits once. Every attempted application clears private access;
  login then saved-outcome review is required. Unsafe startup remains unavailable.
- Repository uses the tested protected service; ordinary low-level restore stays
  denied. Saved installed/rolled-back/unposted outcomes are visible after fresh
  login; no request automatically reruns. Missing/corrupt current data has no app
  repair path. Refer to `../docs/WINDOWS_RESTORE_SLICE.md`.
- Requirement/acceptance references: E-10/E-11, SPEC OPS-01/LG-11, DESIGN S90–S97,
  ARCHITECTURE recovery, PLAN M1, implemented AC-P-07/AC-P-11 subset.
- Commands and actual results:
  - `./tools/check_windows.ps1 -Only @('analyze','tests')`: clean analysis;
    initial tests failed on three expected backup golden changes and one obsolete
    restore-unavailable assertion. Retained in
    `evidence/m1_restore_ui_initial_checks.txt` (tests exit 1). Replaced obsolete
    assertion with restore-entry and zero-automatic-restore checks; separate-drive
    warnings still asserted. No financial/recovery assertion weakened.
  - From `../apps/munshi_windows`, `C:/src/flutter/bin/flutter.bat test --no-pub --update-goldens test/access_visual_test.dart`:
    all 11 render tests passed (14s), exit 0. Inspected new light/dark review and
    outcome images at 1366x768; exact details and confirm fit. Evidence
    `evidence/m1_restore_renders.txt`, test goldens. UI fixture DTOs deliberately
    have no matching frozen DB authorization and cannot authorize real restore.
  - Final `./tools/check_windows.ps1`: clean analysis (3.0s), all 42 Flutter
    tests passed (63s), Windows debug build succeeded (37.1s), exit 0. Evidence
    `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
    Includes three new actual repository tests for installed/previous-moved/
    committed outcomes with real PINs, account openings, backups and restart;
    one widget and one visual test are presentation evidence only.
  - `./tools/check.ps1 -Only @('m1_protected_restore','m0_data_analyze')`:
    96 actual protected restore assertions and clean data analysis, exit 0,
    after adding backup creation UTC. Evidence `evidence/m1_protected_restore.txt`,
    `m0_data_analyze.txt`. Slice 27 separately records five genuine process exits;
    those were not newly rerun for the timestamp/UI addition.
- Actual repository coverage: rejected PIN clears access, new review after
  reauthentication, safety-backed restore, interruption rollback/committed finish,
  saved outcome after app restart, later-opening presence/absence matching outcome,
  foreign keys and authentication reconciliation. Handoff checks are not used as
  backend tests. No full historical financial-suite rerun claimed.
- Remaining: old-schema selected-candidate conversion, durable appearance settings
  audit, broader protected actions, E-04 expiry, full operational catalogue/stock/
  billing/report UI and realistic-history performance. Native interactive/125%
  scaling is unqualified; physical separate-drive/disconnect/power-loss and target
  printer/scanner/drawer checks still require real-device access. M0/M1 remain open.
  Real-shop restore, migration and deployment still require explicit approval.
- Exact next action: inspect remaining M1 settings storage and persist the chosen
  appearance across restart/upgrade outside replaceable executable files, with
  synthetic restart verification; keep optional dua off. Reconcile M1 evidence
  against exit criteria before moving to the first catalogue/product UI slice.

## Implementation checkpoint — M1 slice 27: protected restore service

2 November 2026. Completed data-service slice implementing approved E-10; E-11
app repair remains disabled. No Windows restore screen is enabled yet.

- Changed: `../packages/pos_data/lib/protected_restore.dart` as part of
  `application_database.dart`, new `test/protected_restore_test.dart`,
  `protected_restore_crash_test.dart`, process worker and recorded runner.
  Exact current-schema backup review binds reason, actor/session, security and
  financial revisions, recovery fence, resolved path and all backup hashes.
  Five-minute review and 30-second execution deadlines are enforced; real fresh
  PIN is throttled and its exact approval consumed before cutover. Production
  low-level authority remains unchanged. No schema/financial SQL changes.
- Immutable DB review/authorization and nonsecret saved review support outcome
  lookup under fresh Admin authentication after restart. Existing coordinator
  retains safety, validates/reopens, resolves interruption and invalidates old
  recovery scope. A terminal request acknowledges its result without repeating
  cutover or deleting later payments. Unposted consumed reviews need new review.
- Requirements: E-10/E-11, SPEC OPS-01/LG-11, ARCHITECTURE recovery, PLAN M1,
  AC-P-07/AC-P-11 subset. Contract: `../docs/PROTECTED_RESTORE_SLICE.md`.
- Commands/results:
  - `./tools/check.ps1 -Only @('m1_protected_restore','m0_data_analyze')`:
    final 96 actual SQLite/Argon2id assertions, clean data analysis, exit 0.
    Evidence `evidence/m1_protected_restore.txt`, `m0_data_analyze.txt`.
    An initial fixture expected one archive but omitted the existing schema
    upgrade archive; corrected to require exactly one additional archive. Initial
    failure retained in `m1_protected_restore_history_fixture_failure.txt`.
    Expanded 96-assertion run initially reported deprecated test-only dispose;
    replaced with close and reran the affected suite/analysis cleanly.
  - `./tools/check.ps1 -Only @('m1_protected_restore_crash','m1_application_database','m1_cleanup_cutover','m0_data_analyze')`:
    49 restart assertions / five genuine process exits, 24 lifecycle and 32
    cutover assertions, clean analysis, exit 0. Logs named for each check under
    `evidence/`. Candidate validation, durable intent, previous moved, candidate
    installed and durable commit were interrupted in real processes.
  - `./tools/check_windows.ps1`: all 37 Flutter tests passed (43s), clean Windows
    analysis (56.3s), debug build succeeded (45.8s), exit 0. Evidence
    `m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Coverage: role/wrong-PIN denial, concurrent submit, stale session/security/
  financial context, both deadlines, modified candidate and saved review, actual
  safety DB containing later payment plus consumed approval, immutable history,
  no automatic pre-intent replay, fresh review after rollback, and later-payment
  preservation on result retry. These are application/database/process tests;
  UI doubles and handoff validation are not backend evidence.
- Remaining: Windows selection/review/outcome integration, old-version candidate
  conversion, E-04 expiry, full operational stock/billing/report UI and broader
  permissions. Physical media/power-loss, native interactive/scaling, printers,
  scanner/drawer and realistic-history qualification remain open. Synthetic only;
  no real restore/migration/deployment is authorized. M0/M1 remain incomplete.
- Exact next action: expose this service through the Windows repository; build
  backup-folder selection plus exact consequence/reason review and obscured PIN;
  clear the session after any attempted cutover, show saved outcomes after fresh
  login and exercise real repository restart plus keyboard/light/dark renders.
  Keep app repair disabled under E-11.

## Implementation checkpoint — M1 slice 26: retirement across restore

2 November 2026. Bounded reconciliation slice completed and verified.
No shop-facing restore/repair is activated by this slice.

- Changed: `../packages/pos_data/lib/cleanup_cutover.dart`,
  `application_database.dart`, `local_backups.dart`, `retention_cleanup.dart`;
  new `test/retirement_restore_test.dart`, process worker and recorded runner;
  updated `test/cleanup_cutover_test.dart` to require completed reconciliation
  before reaching existing authority. No assertions weakened.
- Before healthy cutover, exact completed plan/authorization/retirement/completion
  request fingerprints and full audit details are matched. Flushed immutable
  `inventory.json` binds the exact completed journal to the original shop security
  identity outside `current/`. Interrupted `inventory.pending` publication is
  checked and resumed. No newer user/audit rows are added to the selected backup.
  Local backup status merges matching audit and retained receipts; conflict,
  tampering, redirected paths or unfinished cleanup fail closed. Old backup
  requests remain held and cannot recreate retired copies after restore.
- Existing repair guard accepts only already reconciled completed material.
  E-11 shop-facing repair remains disabled. E-10 active-Admin/fresh-PIN/exact-review
  restore facade is not yet implemented. Technical fixture authority is not a
  grant to production roles. Schema stays v10; financial SQL/arithmetic unchanged.
- References: SPEC OPS-01, ARCHITECTURE recovery/retention, PLAN M1, AC-P-11 subset,
  R-11 in DECISIONS.md and `../docs/RETIREMENT_RESTORE_SLICE.md`.
- Checks: initial new actual restore suite passed 72 assertions and five process
  exits. Expanded retry/tamper fixture initially failed because a restore retry
  correctly invalidated its connection-bound session. Failure retained in
  `evidence/m1_retirement_restore_session_fixture_failure.txt`; test now explicitly
  checks invalidation, reauthenticates and requires provenance-specific rejection.
  Final expanded run passed 108 actual assertions and five real process exits.
- Commands/results for this slice:
  - `./tools/check.ps1 -Only @('m1_retirement_restore','m1_cleanup_cutover','m1_retention_cleanup','m1_local_backups','m1_application_database','m0_data_analyze')`:
    24 lifecycle, 56 local-backup, 163 cleanup and 32 cutover assertions passed
    before the expanded fixture session failure described above (PowerShell exit
    1; failing Dart suite exit 255). This run did not complete successfully.
  - After correcting and strengthening the session/provenance fixture,
    `./tools/check.ps1 -Only @('m1_retirement_restore','m1_cleanup_cutover','m1_retention_cleanup','m0_data_analyze')`:
    108 retirement/restore assertions with five real process exits, 32 cutover
    assertions, 163 cleanup assertions and clean data analysis (exit 0). Evidence:
    `evidence/m1_retirement_restore.txt`, `m1_cleanup_cutover.txt`,
    `m1_retention_cleanup.txt`, `m0_data_analyze.txt`; prior passing regressions in
    `m1_local_backups.txt`, `m1_application_database.txt`.
- Actual restore coverage: selected pre-cleanup history replaces a later
  collection, no newer retirement auth rows are injected, two verified retained
  copies remain visible without false failures, stale sessions/retired requests
  are denied, later payments survive an installed-request retry, tampered receipt
  requires provenance-specific rejection, and a second restart preserves status.
  Five actual exits cover inventory staged/published plus previous generation
  moved, candidate installed and durable restore commit. These are application/
  database/process checks, not handoff validation or physical power-loss tests.
- `./tools/check_windows.ps1` (exit 0): clean analysis (7.1s), all 37 Flutter
  tests passed (54s), debug Windows build succeeded (48.0s). Evidence:
  `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
  No visual changes or golden updates. Native interaction/device checks remain
  separate and unqualified.
- Remaining: protected restore facade/UI, old-schema candidate conversion,
  E-04 expiry, broader protected actions, full operational stock/billing/report UI,
  realistic-history performance and physical media/power-loss/printer/scanner/
  drawer tests. M0/M1 remain open. Only synthetic records/directories were used.
- Exact next action: implement an E-10 frozen restore review bound to active
  Admin/session/security/financial revisions, exact candidate hash, reason and
  current recovery fence; enforce real fresh PIN under the serial maintenance
  lease before safety-backed cutover. Test role denial, stale review, duplicate
  request and restart outcomes. Keep E-11 app repair disabled. No real-shop
  restore/migration/deployment is authorized.

## Implementation checkpoint — M1 slice 25: cleanup/cutover exclusion

2 November 2026. Bounded serial cutover guard implemented. No production restore
permission is activated.

- Owner approvals: E-10 active Admin, fresh PIN, exact backup review, reason and
  retained safety copy for healthy-database restore; E-11 shop-facing repair stays
  disabled because missing/corrupt current data cannot establish trusted authority.
  Both explicit chat answers are recorded in DECISIONS.md. Real-shop restore,
  real-record migration and deployment remain unauthorized.
- Changed: `../packages/pos_data/lib/cleanup_cutover.dart` and both maintenance
  entry points in `application_database.dart`; new actual
  `test/cleanup_cutover_test.dart` and runner in `../tools/check.ps1`.
  Checks run under the serial ownership lease before authority or file mutation.
  Absent history or a matching, empty-staged completed rollback permits the
  existing authority check. Unfinished, malformed, linked/redirected, unknown or
  inconsistent cleanup evidence blocks cutover without removing evidence.
- Completed committed cleanup also blocks cutover for now: selected older
  backups can omit newer retirement audit. This is a documented conservative
  limitation until inventory reconciliation exists, not completed restore UI.
  No schema, financial arithmetic, role cap or historical SQL changed.
- References: SPEC OPS-01, ARCHITECTURE backup/recovery/retention, PLAN M1,
  AC-P-11 subset; `../docs/CLEANUP_CUTOVER_SLICE.md`.
- Checks already run: `./tools/check.ps1 -Only @('m1_cleanup_cutover','m1_application_database','m1_repair','m0_data_analyze')`
  passed 24 lifecycle and 189 repair assertions before the new test failed on an
  invalid mixed-case synthetic request ID. Corrected the fixture to valid IDs
  and strengthened assertions to require cleanup-specific refusal. Expanded
  `./tools/check.ps1 -Only @('m1_cleanup_cutover','m0_data_analyze')` passed 32
  actual assertions and clean analysis, including the final resolved-path rerun
  (exit 0).
  Evidence: `m1_application_database.txt`, `m1_repair.txt`,
  `m1_cleanup_cutover.txt`, `m0_data_analyze.txt` under `evidence/`.
- `./tools/check_windows.ps1` (exit 0): clean Windows analysis (48.0s), all
  37 Flutter tests passed (46s), Windows debug build succeeded (42.6s).
  Evidence: `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`,
  `m1_windows_build.txt`. No visual changes or new golden baselines in this slice.
- Coverage: actual verified backups, production PINs, intent interruption,
  committed cleanup, moved-copy rollback, tampered terminal evidence, restore
  and repair refusal, unchanged posted documents, party/money entries,
  stock movements/balances and recorded earnings. Existing successful-cutover
  lifecycle/repair tests remain separate from these refusal cases.
- Remaining gates: protected restore facade/UI and retirement reconciliation,
  older-version restore adaptation, E-04 expiry, full operational financial UI,
  realistic-history performance and native/physical media/printer/scanner/drawer
  qualification. M0/M1 remain open. No handoff checks count as database evidence.
- Exact next action: reconcile immutable retired-copy inventory across selected
  backup restore, with real before/after-cutover and retry tests; then implement
  the approved E-10 frozen review/fresh-PIN facade under the same serial lease.
  Keep E-11 app repair disabled and never trust restored credentials as current
  cutover authority.

## Implementation checkpoint — M1 slice 24: approved local cleanup

Completed bounded cleanup slice; verification finalized 2 November 2026.
Owner approval E-09 is recorded in DECISIONS.md: active Admin only, exact reviewed
local cleanup after fresh PIN and file revalidation. No external deletion or
automatic pruning permission is inferred. All development data is synthetic.

- Changed: `../packages/pos_data/lib/retention_cleanup.dart`, local backup status/
  replay handling in `local_backups.dart`, borrowed-lease preview in
  `retention_preview.dart` and schedule/external callers. Frozen plans bind exact
  targets/hashes, session, security/financial revisions and restore fence. Review
  expires after five minutes; action deadline is rechecked before commit.
- Durable intent stages same-home copies; precommit recovery restores originals,
  committed recovery finishes fixed-file deletion. Unknown/changed files fail
  closed with evidence preserved. Immutable retirement prevents old backup request
  recreation and keeps status consistent without removing original receipts.
  Schema remains v10; no financial posting or historical SQL changed.
- Windows `access_repository.dart`, `access_cubit.dart`, `app.dart`, strings and
  new `cleanup_review_view.dart` integrate startup recovery, attention reporting,
  separate exact review and obscured fresh PIN. Real repository restart tests
  cover precommit/committed recovery. Presentation doubles are UI checks only.
- Requirements: SPEC OPS-01/LG-11, ARCHITECTURE backup/retention/recovery, PLAN M1,
  relevant AC-P-07/AC-P-11 subset. Contract: `../docs/RETENTION_CLEANUP_SLICE.md`.
- Commands/results (exit 0):
  - `./tools/check.ps1 -Only @('m1_retention_cleanup','m1_retention_preview','m1_local_backups','m0_data_analyze')`:
    163 real cleanup assertions, 37 preview assertions, 56 local-backup assertions,
    clean data analysis. Final assertion refinement rerun with
    `./tools/check.ps1 -Only @('m1_retention_cleanup','m0_data_analyze')`: same
    163 assertions and clean analysis. Logs `evidence/m1_retention_cleanup.txt`,
    `m1_retention_preview.txt`, `m1_local_backups.txt`, `m0_data_analyze.txt`.
  - `./tools/check.ps1 -Only @('m1_retention_cleanup_crash')`: nine actual scenarios,
    ten process exits including interrupted rollback; log
    `evidence/m1_retention_cleanup_crash.txt`.
  - From `../apps/munshi_windows`, `C:/src/flutter/bin/flutter.bat test --no-pub --update-goldens test/access_visual_test.dart`:
    ten render tests passed; inspected light/dark cleanup review and completion.
    Initial expected golden mismatch is retained in
    `evidence/m1_cleanup_golden_update_needed.txt`; no assertions weakened.
  - `./tools/check_windows.ps1`: clean analysis (3.2s), all 37 Flutter tests passed,
    Windows debug build succeeded (37.8s). Logs `evidence/m1_windows_analyze.txt`,
    `m1_windows_tests.txt`, `m1_windows_build.txt`.
- Coverage includes actual PIN/role/session/stale financial/security review,
  expiry, duplicate submits, pending protection, unknown material, every failure
  boundary, rollback/finish, retired-request replay and unchanged earnings/fence.
  Full historical financial suite was not rerun in this slice. No handoff
  validation is described as backend verification.
- Remaining: E-04 expiry decision, broader protected actions and full financial
  UI. Live restore/repair UI authority remains fail-closed. Restoring an older
  database may omit newer retirement audit; future cutover must settle pending
  cleanup and reconcile inventory rather than replay stale journals. No force
  deletion, persistent retention policy or external cleanup is enabled.
  Physical drive separation, disconnect/power loss, native interactive/scaling,
  printer/scanner/drawer and large-history qualification remain open.
- Exact next action: implement the protected restore/repair review contract at
  the serial application boundary, first defining its active-Admin and unavailable
  database authority from approved requirements; add actual tests that pending
  cleanup cannot cross restore cutover. Ask only if a new recovery permission is
  needed. No real-shop restore, migration or deployment is authorized.

## Implementation checkpoint — M1 slice 23: retention preview and provenance

1 November 2026. Completed bounded preview/provenance slice, including the added
proof-publication process-crash/build verification.
M0/M1 remain open; deletion and retention policy are not enabled.

- Changed: `../packages/pos_data/lib/retention_preview.dart` (part of local
  backups), `local_backups.dart` part declaration, and `external_backups.dart`
  per-copy verification proof publication. New `test/retention_preview_test.dart`
  and recorded runner. Schema remains v10; no financial posting/old SQL changed.
- Preview authenticates Admin under the serial lease and scans only managed
  snapshot children plus the currently eligible configured destination, using
  canonical version adapters and fresh checksum/integrity/reconciliation checks.
  Proposed count/age limits require at least two verified copies. Newest copies,
  a verified current-version recovery copy, recent/future copies, pending request
  references and current destination success are protected. Unknown, partial,
  corrupt or unproven material is never a candidate. Ambiguous metadata/pending
  recovery blocks candidates conservatively. Active/security/restore/upgrade/
  probe material is excluded. Missing external media is not recreated.
- Successful destination jobs now atomically retain request/destination/marker,
  source order, database/content hashes and verification UTC in
  `local-backups/external-results/` after actual retained-copy restore and before
  success recording. Retry does not rewrite its original verification age.
  Missing historical proof is not backfilled or assumed successful. Added a
  process-exit boundary between durable proof and job result.
- Windows: `../apps/munshi_windows/lib/retention_view.dart`, repository/cubit/
  route/strings and backup navigation. Admin explicitly generates a proposal
  from editable count/age fields (initial 7/30). It shows Candidate/Keep with
  reasons and has no Apply/Delete/policy-save action. Other-role navigation and
  repository reads fail. Changed inputs hide the old report. Two inspected
  retention renders cover both themes; updated affected backup references.
  Dark focused floating-label contrast found during review was fixed using
  semantic muted text, with a 4.5:1 contrast regression assertion. Whole-money
  formatting and quantity Unit requirements are unchanged.
- Requirements: ARCHITECTURE backup retention, SPEC OPS-01, PLAN M1 and
  implemented AC-P-11 integrity/recovery coverage. See
  `../docs/RETENTION_PREVIEW_SLICE.md` and engineering R-10. Preview values are
  hypothetical, not owner-approved retention policy or permission to delete.
- Commands/results: `./tools/check.ps1 -Only
  @('m1_retention_preview','m0_data_analyze')` initially passed 36 database/
  filesystem assertions and clean analysis. After adding posted-earnings
  invariance, the same command passed final **37** assertions and clean analysis,
  exit 0. Evidence: `evidence/m1_retention_preview.txt`, `m0_data_analyze.txt`.
  Tests use actual restored local/destination copies, age boundaries, pending
  references, unknown/corrupt/malformed material, missing proof/media and role
  denial. Backup/provenance byte hashes and earnings remain unchanged by preview.
- The interrupted `./tools/check.ps1 -Only
  @('m1_external_backup_crash','m0_data_analyze')` continued in the background;
  on resume its specific synthetic test processes were checked before starting
  any other data-package native run. It completed seven existing crash/restart
  cases and clean analysis, exit 0. Reran the same command with the added
  proof-publication boundary: **eight actual process-crash/restart cases** and
  clean data analysis, exit 0. `evidence/m1_external_backup_crash.txt` records the
  final run; proof durability before job success no longer relies on inference.
- Initial `./tools/check_windows.ps1 -Only @('analyze','tests')` passed analysis
  and functional/repository cases, with expected new/changed render mismatches;
  preserved in `evidence/m1_retention_golden_update_needed.txt`. After inspection,
  `flutter test --no-pub --update-goldens test/access_visual_test.dart` passed
  **nine** render tests. Final full `./tools/check_windows.ps1` passed clean
  analysis, **33 Flutter tests** and Windows debug build (20.2 seconds), exit 0.
  New actual-repository case verifies unchanged files, restart and Cashier denial;
  UI doubles test explicit preview/no Apply/Delete separately. Final
  `./tools/check_windows.ps1 -Only @('analyze','build')` passed clean analysis and
  debug compilation (**48.9 seconds**), exit 0, with the extra proof boundary.
  Existing evidence logs
  are `m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
  No full rerun of all historical suites or hardware qualification is claimed.
- Remaining blockers: E-04 expiry eligibility awaits owner decision. Retention
  application/deletion, persistent retention policy, live restore/repair UI,
  wider protected financial workflows and realistic-history performance remain
  unfinished. Physical drive separation/disconnect/power-loss, native interactive
  focus/scaling and printer/scanner/drawer checks remain unqualified; computer-use
  initialization remains unavailable. All data/directories are synthetic; no real
  records, migration, release or shop deployment occurred.
- Exact next action: inspect the authority/staleness and recoverable filesystem
  operation contract needed before adding an explicit Admin retention-application
  review, including fresh validation of every proposed target. Do not
  turn this preview into automatic cleanup or prune unknown/recovery material.

## Implementation checkpoint — M1 slice 22: configured destination copies

1 November 2026. Completed bounded destination-copy slice; M0/M1 remain open.

- Changed: `../packages/pos_data/lib/external_backups.dart` (part of the local
  backup library), `local_backups.dart` part declaration,
  `test/external_backups_test.dart`, `external_backup_worker.dart`,
  `external_backup_crash_test.dart` and recorded runner. Schema stays v10; no
  financial posting logic or historical SQL changed.
- Admin explicitly reviews enable/disable and an existing absolute destination.
  Immutable event/request binds actor, revision, canonical path, shop-specific
  random marker and restore fence. Rejects stale/conflicting review, unauthorized
  roles, missing/relative/overlapping paths and invalid destination identity.
  A reused letter or missing medium is not silently recreated. No live restore,
  pruning or new financial permission is enabled. Disable needs no attached medium.
- App startup/30-second pulse independently services daily copies while open,
  including locked state. Initial run is due immediately; later runs are due 24
  hours after verified completion, with one catch-up after downtime. Durable
  pending keys resume one local source and destination. Caught failures retry
  after one minute; missing media fails before producing extra local snapshots.
  Restore/repair fence or loss of reviewer authority pauses unattended execution.
- Copies stream closed canonical files in bounded chunks into a fresh destination
  stage, flush, validate exact checksum/schema/integrity/reconciliation and perform
  an actual isolated application restore. Same-parent rename publishes, followed
  by validation and another actual retained-copy restore before durable success.
  Retained files are rechecked for later damage. Source handles close even when
  opening the destination fails. Partial/unverified evidence is retained; no
  existing snapshot is overwritten or pruned. Active financial history is untouched.
- Windows paths: `../apps/munshi_windows/lib/access_repository.dart`,
  `access_cubit.dart`, `local_backups_view.dart`, `app.dart`, `strings.dart` and
  application tests. Explicit Save/Copy controls, configured path and last-test
  status, unavailable-media/failure messages and bottom-strip attention state.
  Three inspected destination settings/unavailable/light-dark renders and updated
  existing backup references use installed fonts. They certify no native devices.
- Requirements: SPEC OPS-01, ARCHITECTURE backup contracts, PLAN M1 and implemented
  AC-P-11 recovery coverage. `../docs/EXTERNAL_BACKUPS_SLICE.md` and engineering
  R-09 document scope. No path/drive letter/synthetic test is claimed to prove
  physical disk separation or owner approval of a real destination.
- Actual commands/results: `./tools/check.ps1 -Only
  @('m1_external_backups','m0_data_analyze')` passed the initial **51** real
  financial-fixture database assertions and clean analysis. After latest-copy
  corruption checks and lost-review-response coverage, `./tools/check.ps1 -Only
  @('m1_external_backups','m1_external_backup_crash','m0_data_analyze')` passed
  final **55** assertions, **seven actual child-process exits/restarts**, and
  clean analysis, exit 0. Evidence: `evidence/m1_external_backups.txt`,
  `m1_external_backup_crash.txt`, `m0_data_analyze.txt`. Crashes cover review,
  intent, local source, copy, validation, publication and durable result; restart
  without login must finish one source and one published copy with unchanged
  earnings and empty reconciliation/FK failures. Tests also exercise missing/wrong
  media, daily boundary, clock rollback, restore fencing and disabled behavior.
- Initial Flutter analysis caught an import placed after declarations; moved it
  before compiling the form. A format invocation using a native-command wildcard
  was corrected to explicit filenames. The first application test run passed
  functional/repository cases but found new/changed render references; output is
  retained in `evidence/m1_external_golden_update_needed.txt`. Rendered/reviewed
  corrected screens before accepting references. `flutter test --no-pub
  --update-goldens test/access_visual_test.dart` passed **eight** render tests.
- Final `./tools/check_windows.ps1`: clean analysis, **30 Flutter tests** and
  Windows debug compilation (**46.3 seconds**), all exit 0. New actual-repository
  test verifies locked daily execution, unavailable media, continued active access,
  reattachment/retry, disable and Cashier denial. UI doubles test explicit Save
  and manual Copy separately and are not counted as backend tests. Logs:
  `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
  No fresh full run of every historical suite or handoff-as-backend claim is made.
- Remaining blockers/limits: E-04 expiry policy still awaits owner decision.
  Retention and live restore/repair UI, wider protected financial workflows and
  realistic-history performance remain unfinished. Verification holds the serial
  lease and has not passed rush-hour throughput qualification. Physical drive
  separation/disconnect/restore, power-loss, native interactive focus/scaling and
  printer/scanner/drawer qualification remain open; computer-use initialization
  remains unavailable. All directories/records used were synthetic in the workspace.
  No real records, real-shop migration, release or deployment was performed.
- Exact next action: inspect backup/source provenance and define an explicit Admin
  retention dry-run preview over application-owned, verified generations only.
  Preserve current/latest verified backups, pending recovery material and unknown
  files. First implement candidate reporting and tests; do not silently enable
  deletion or treat an engineering retention proposal as owner-approved policy.

## Implementation checkpoint — M1 slice 21: automatic local backup scheduling

1 November 2026. Completed bounded local-scheduler slice; M0/M1 remain open.

- Changed: `../packages/pos_data/lib/backup_schedule.dart` (part of the local
  backup library), `local_backups.dart` (private shared creation path),
  `test/backup_schedule_test.dart`, `backup_schedule_worker.dart`,
  `backup_schedule_crash_test.dart`, recorded runner. Schema stays v10; no old
  SQL, financial posting logic or role caps changed.
- Admin explicitly saves enable/disable and 15/30/60/240 minute interval. The
  editor's 30-minute selection is not enabled by default. Existing immutable
  auth events/requests store the reviewed actor, configuration revision and
  restore fence, with stale-review/conflicting-retry rejection. Unattended work
  is constrained to that latest review and a still-active Admin reviewer. It
  pauses after restore/repair or loss of that reviewer's Admin access. No PIN,
  bearer session, money permission, pruning or live restore capability is stored.
- Durable operational state tracks due/pending/attempt/success/result. Process
  death resumes the exact pending random key; missing state cannot reuse an old
  completed key. Caught errors retain evidence and retry with a fresh key after
  one minute. Backward clocks and malformed state fail visibly. Downtime creates
  one catch-up, not many missed-interval copies. All snapshots still undergo the
  actual isolated application restore and canonical validation from slice 20.
- Windows: `../apps/munshi_windows/lib/access_repository.dart` owns a guarded
  startup/30-second timer and cancels it on close. No Windows service runs after
  Munshi exits. Timer execution works while locked and never refreshes or revives
  a session. `access_cubit.dart`, `local_backups_view.dart`, `app.dart` and
  `strings.dart` add explicit schedule editing, checked automatic-result updates,
  last-test time and fail-visible bottom-strip status. Separate-drive warning
  remains. Three new inspected settings/failure light/dark renders and updated
  backup references use installed fonts, without native UI certification.
- Requirements: SPEC OPS-01, ARCHITECTURE backup contracts, PLAN M1 and the
  implemented portion of AC-P-11. See `../docs/BACKUP_SCHEDULE_SLICE.md` and
  engineering R-08. No proposal was recorded as owner approval.
- Commands/results: initial compilation caught a nullable scheduler-state spread;
  corrected it before running implementation tests. `./tools/check.ps1 -Only
  @('m1_local_backups','m0_data_analyze')` then passed 56 manual-backup assertions
  and clean analysis. `./tools/check.ps1 -Only
  @('m1_backup_schedule','m0_data_analyze')` passed **49** actual financial-fixture
  database assertions and clean analysis. `./tools/check.ps1 -Only
  @('m1_backup_schedule_crash','m0_data_analyze')` passed **four actual child-process
  exits/restarts** and clean analysis. After status propagation integration,
  `./tools/check.ps1 -Only
  @('m1_backup_schedule','m1_local_backups','m0_data_analyze')` again passed 49
  scheduler assertions, 56 manual-backup assertions and clean analysis. Final
  recorded checks exit 0; see `evidence/m1_backup_schedule.txt`,
  `m1_backup_schedule_crash.txt`, `m1_local_backups.txt`, `m0_data_analyze.txt`.
- Real cases include reviewed authority/stale configuration, synthetic clock
  boundaries, concurrent ticks, execution after logout with unchanged auth clock,
  restart/catch-up, faults/lost response, missing/malformed state, actual ordinary
  restore fencing, inactive reviewer and unchanged earnings/reconciliation/FKs.
  Process exits cover committed review, pending key, finished backup and durable
  result; restart needs no login and must retain exactly one verified snapshot.
- Initial application run passed functional/repository tests but found changed
  backup-render references; preserved output in
  `evidence/m1_schedule_golden_update_needed.txt`. Updated references only after
  source inspection/render review. `flutter test --no-pub --update-goldens
  test/access_visual_test.dart` passed seven render tests. Final
  `./tools/check_windows.ps1` passed clean analysis, **27 Flutter tests** and
  Windows debug compilation (39.0 seconds), exit 0. New real-repository tests
  cover scheduled execution after lock, one catch-up after restart, disabled
  scheduling and Cashier denial. UI doubles cover explicit Save/failure display
  separately. Evidence: `m1_windows_analyze.txt`, `m1_windows_tests.txt`,
  `m1_windows_build.txt`. No full historical-suite rerun is claimed.
- Remaining blockers/limits: E-04 expiry eligibility still awaits owner decision.
  Daily separate-drive copy/configuration/restore, retention, live restore/repair
  UI, wider protected financial workflows and large-history performance remain
  unfinished. Verification holds the serial lease, so rush-hour performance has
  not been certified. Native interactive checks remain blocked by unavailable
  computer-use initialization; physical printers/scanner/drawer, real external
  drive and power-loss qualification remain open. No real data or deployment.
- Exact next action: inspect BackupStore publication/verification and introduce
  explicit Admin separate-drive destination configuration, then a daily
  fail-visible copy job with staging, checksum/integrity and actual isolated
  restore verification using synthetic directories and unavailable-media tests.
  Do not call a second directory a physically separate drive without actual
  hardware evidence; preserve all snapshots and keep live restore disabled.

## Implementation checkpoint — M1 slice 20: protected manual local backups

1 November 2026. Completed bounded manual-backup slice; M0/M1 remain open.

- Changed: `../packages/pos_data/lib/local_backups.dart`,
  `test/local_backups_test.dart`, `test/local_backup_worker.dart`,
  `test/local_backup_crash_test.dart` and the recorded runner. Schema remains v10;
  no historical SQL or financial posting code was changed. Live Admin authority
  is checked inside the serial application lease. Cashier/Manager calls fail.
- Uses canonical BackupStore SQLite snapshots and manifest/checksum/schema/
  integrity/reconciliation validation. Each new snapshot is actually restored
  through a separate ApplicationDatabase/RestoreCoordinator in an isolate,
  reopened, compared by canonical content hash and checked for integrity/FKs.
  Retained source is revalidated before success. The active shop database and
  recovery-code generation are not replaced. Live restore remains fail-closed.
- Flushed nonsecret operational records under `local-backups/records/` bind
  actor/request and track incomplete/failed/verified state. Snapshots are separate
  canonical two-file folders. Stable retry reuses the original snapshot; a lost
  success response does not erase its result. Damaged published files are not
  overwritten. Status revalidates files, so corrupt latest copies lose verified
  status while older valid copies remain visible. No retention/pruning was added;
  interrupted/failed evidence is retained. Successful probes are safely removed.
- Windows: `../apps/munshi_windows/lib/local_backups_view.dart`, authenticated
  repository/cubit/routing/strings/footer plus real repository, widget and visual
  tests. Admin explicitly creates/rechecks local backups, sees location and UTC
  last verified/attempt times, and can start a new request after failure. Checked
  last-success state is also shown in the bottom strip/returning workspace.
  Separate-drive and scheduling limitations remain explicit; there is no live
  restore button. Four new inspected renders cover empty, verified, failed and
  dark states. Font files are not redistributed.
- Requirements: SPEC OPS-01, ARCHITECTURE backup/migration contracts, PLAN M1 and
  the implemented portion of AC-P-11. `../docs/LOCAL_BACKUPS_SLICE.md` and
  engineering R-07 document scope. Actual restore testing does not imply physical
  drive, power-loss or live pilot qualification.
- Commands/results, exit 0: `./tools/check.ps1 -Only
  @('m1_local_backups','m0_data_analyze')` initially passed 52 real database
  assertions and clean analysis. `./tools/check.ps1 -Only
  @('m1_local_backups','m1_local_backup_crash','m0_data_analyze')` passed those
  database checks, all four actual child-process exits/restarts and clean analysis
  after isolating the verification runtime. With latest-file corruption and
  new-request recovery regressions added, reran `./tools/check.ps1 -Only
  @('m1_local_backups','m0_data_analyze')`: final **56** assertions and clean
  analysis. Logs: `evidence/m1_local_backups.txt`, `m1_local_backup_crash.txt`,
  `m0_data_analyze.txt`. Financial fixtures, earnings, active canonical contents,
  session authority and recovery-code generation were actually checked.
- First Flutter run caught an invalid Flexible-inside-Wrap footer and a
  synchronous missing-session throw at the Future-returning repository boundary,
  plus new/changed render references. Fixed both source defects. Kept initial
  output in `evidence/m1_local_backups_initial_failures.txt`. Moved the actual
  restore probe to its own isolate/query executors instead of suppressing Drift's
  multiple-runtime diagnostic globally.
  `flutter test --no-pub --update-goldens test/access_visual_test.dart` passed six
  render tests after corrections/review. Final `./tools/check_windows.ps1`
  passed clean analysis, **24 Flutter tests** (including actual authenticated
  backup/restart/retry and Cashier-denial database paths) and Windows debug
  compilation (53.8 seconds), exit 0. Evidence: `m1_windows_analyze.txt`,
  `m1_windows_tests.txt`, `m1_windows_build.txt`. UI-double tests are not counted as
  backend tests. No full rerun of every historical suite is claimed.
- Remaining blockers/limits: E-04 expiry eligibility remains pending. Automatic
  local scheduling/retention, separate-drive configuration/copy/restore, live
  restore/repair UI, broader protected financial workflows and larger-history
  performance remain open. Native interactive qualification remains blocked by
  unavailable computer-use initialization; physical printers/scanner/drawer and
  real-drive/power-loss tests remain uncertified. No real data or deployment.
- Exact next action: inspect the serial backup service and operational settings
  model, then implement explicit Admin configuration of automatic local backups
  with a durable due/attempt/result record, synthetic-clock/restart tests and
  fail-visible scheduling. Preserve local-only wording until a configured
  separate-drive copy has independently passed verification. Do not silently
  prune retained snapshots or enable live restore as part of scheduling.

## Implementation checkpoint — M1 slice 19: Admin user management

1 November 2026. Completed bounded user-configuration slice; M0/M1 remain open.

- Changed: `../packages/pos_data/lib/user_management.dart` adds protected user
  listing and reasoned role/status change commands over the existing production
  Authentication service. Target before/after state and global security revision
  are bound to an immutable request result and audit event. User mutation,
  session revocation, reason/audit and request commit together. Failed writes
  roll back together; a committed retry acknowledges the original result without
  reapplying it after later changes. Schema stays v10; no historical SQL changed.
- Windows paths: `../apps/munshi_windows/lib/user_management_view.dart`,
  `access_repository.dart`, `access_cubit.dart`, `app.dart`, `strings.dart`.
  Admin creates confirmed-PIN users and reviews role/status/reason before saving.
  Manager/Cashier configuration is rejected by the real service and hidden in
  navigation. Last active Admin is protected. Self-role/status changes return to
  unlock. Creating users/assigning roles grants no financial caps and posts no
  financial documents or movements. No PIN-reset/delete interface was added.
- Visual review found duplicate Back labels and dark link/outlined-button
  contrast; fixed labels and used the approved light accent for dark button text,
  with both surface/chrome contrast regression assertions. Four new inspected
  Windows-font renders cover user list, creation and access review in light/dark.
  Updated affected workspace references after review. These are Flutter renders,
  not native desktop/device certification.
- Requirements: SPEC LG-11, PLAN M1; protected subset of AC-P-07 and AC-P-11.
  `../docs/USER_MANAGEMENT_SLICE.md` documents exact scope, replay behavior and
  limitations. Engineering R-06 records stale-review/request handling without
  changing business permissions.
- Commands/results, exit 0: `./tools/check.ps1 -Only
  @('m1_user_management','m1_authentication','m0_data_analyze')` passed the initial
  40 user-management assertions, all 104 existing Argon2id authentication/waiver
  assertions and clean analysis. After the role-away-and-back regression and
  secret-free audit checks, `./tools/check.ps1 -Only
  @('m1_user_management','m0_data_analyze')` passed the final 44 actual SQLite
  assertions and clean analysis. Logs: `evidence/m1_user_management.txt`,
  `m1_authentication.txt`, `m0_data_analyze.txt`.
- `flutter test --no-pub --update-goldens test/access_visual_test.dart` in the
  Windows app passed all five render tests after source corrections and review.
  The initial expected workspace golden mismatch run is preserved in
  `evidence/m1_users_golden_update_needed.txt`. Final `./tools/check_windows.ps1`
  passed clean analysis, all 21 Flutter tests and Windows debug compilation,
  exit 0. The new real repository/database case verifies concurrent creation,
  Cashier configuration denial, changed-access revocation, last-Admin refusal
  and idempotent change after restart. UI doubles cover interaction separately.
  Existing opening-recovery and authentication tests remain passing. See
  `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`, `m1_windows_build.txt`.
  No full rerun of every historical backend suite is claimed.
- Remaining blockers/limits: E-04 expiry policy is still pending. PIN reset for
  other users, broader cap configuration and protected financial workflows,
  backup scheduling/retention/restore UI and production performance remain open.
  Native computer-use initialization remains unavailable; physical printer,
  scanner/drawer, separate-drive and power-loss qualification remain open.
  No release, real records, migration or shop deployment was performed.
- Exact next action: inspect ApplicationDatabase.backup/restore and the
  restore-authority callback, then implement authenticated Admin manual backup
  creation/verification and last-success visibility through the Windows app.
  Preserve canonical consistency/reconciliation checks and E-08 code revocation;
  do not report file creation alone as verified recovery or introduce restore
  permission outside the approved Admin policy.

## Implementation checkpoint — M1 slice 18: protected original account openings

1 November 2026. Completed slice; M0/M1 gates remain open.

- Changed: `../packages/pos_data/sql/010_account_setup.sql`,
  `lib/account_setup.dart`, `lib/account_request_journal.dart`, versioned database/
  application/recovery integration and the optional opening note/ledger fault
  hook in the existing financial writer. New source and policy evidence reconcile
  with the immutable original opening, approval, audit and request result.
- Windows: `../apps/munshi_windows/lib/account_setup_view.dart`, authenticated
  repository/cubit/routing/strings, direct pos_core dependency and ten bundled SQL
  assets. Admin reviews a cap (none pre-granted), exact account details and a
  fresh PIN. “Not entered” differs from explicit zero; whole amounts omit `.00`.
  Bank/wallet identity/provider and receiving flag are explicit. Eight simultaneous
  backend submits and repeated UI Enter resolve to one opening. No opening creates
  stock, revenue, profit, dues, shift counts or actual money movements.
- Durable nonsecret intent survives posting/restart; committed requests are
  queried before resubmission. Unposted requests require fresh approval. Reasoned
  discard records a database cancellation before archival, and cannot undo saved
  history. Another Admin cannot adopt the original Admin's intent in this slice.
- Requirement coverage: SPEC ACCOUNT-01, CASH-02, LG-11, REPORT-01, OPS-01;
  AC-P-05, AC-P-07 and AC-P-11; PLAN M1. This is bounded Admin first-run setup,
  not full Manager/account-edit or operational Money acceptance. See
  `../docs/ACCOUNT_SETUP_SLICE.md` and engineering decision R-05.
- Actual commands/results, all exit 0:
  `./tools/check.ps1 -Only @('m0_database','m0_cash','m0_shop_day',
  'm1_account_setup','m1_account_upgrade','m1_account_crash','m0_data_analyze')`
  passed 21 direct-schema tests, 81 cash assertions, 749 actual shop-day assertions,
  the initial account suite, 15 v9→v10 upgrade/restore assertions, ten actual
  account-opening child-process terminations, and clean data analysis.
  After added cancellation/concurrency/consumption-time cases, reran
  `./tools/check.ps1 -Only @('m1_account_setup','m1_account_upgrade',
  'm1_account_crash','m0_data_analyze')`: final 482 account assertions, 15 upgrade
  assertions, ten process terminations and clean analysis. See matching
  `evidence/m1_account_*.txt`, `m0_database.txt`, `m0_cash.txt`, `m0_shop_day.txt`.
- Additional version-specific recovery check:
  `./tools/check.ps1 -Only @('m1_account_upgrade_crash','m0_data_analyze')`
  passed twenty actual v9→v10 process-crash scenarios and clean analysis, exit 0.
  `test/shop_crash_test.dart account` reuses the isolated upgrade worker, testing
  an open DDL transaction plus preparation/cutover restart with preserved old
  financial/security rows and unchanged recovery-code scope. Evidence:
  `evidence/m1_account_upgrade_crash.txt`. These are application/database checks,
  not handoff validation. This slice reran affected checks; it does not claim a
  fresh run of every historical suite.
- `./tools/sync_app_sql.ps1` synchronized canonical SQL; Flutter's asset test
  compares all ten files. Flutter pub get succeeded with pos_core made direct;
  the compatible pinned SQLite/Drift dependency selection remains unchanged.
  Inspected updated renders before accepting goldens. A prior normal run's
  expected changed-workspace golden failure is preserved in
  `evidence/m1_account_ui_golden_update_needed.txt`.
  `flutter test --no-pub --update-goldens test/access_visual_test.dart` passed four
  render tests; final `./tools/check_windows.ps1` passed clean analysis, 18 Flutter
  tests including real SQLite/Argon2id before/after-commit repository restart
  cases, and Windows debug compilation. Logs: `evidence/m1_windows_analyze.txt`,
  `m1_windows_tests.txt`, `m1_windows_build.txt`. UI doubles are not backend tests.
- Remaining blockers: E-04 expiry eligibility still awaits owner decision. Broader
  financial authority/UI, users/roles configuration, backup scheduling/retention/
  restore UI, production performance and native interactive qualification remain
  unfinished. Computer-use initialization remains unavailable; rendered goldens
  do not certify native focus/scaling. Physical printers/scanners/drawer and
  separate-drive/power-loss tests remain open. No release/live data/deployment.
- Exact next action: inspect Authentication.createUser/changeUser and its audit/
  last-Admin/session safeguards, then implement the protected Admin user-management
  Windows vertical slice with actual repository restart and authorization tests.

## Implementation checkpoint — M0 slice 1

M0 IN PROGRESS, not complete. M1–M6 have not passed their gates. Original handoff
is preserved below as historical starting state; the "not completed" baseline
is superseded only by this implementation checkpoint.

- Changed: `../packages/pos_core/lib/exact.dart` (paisa, supported quantities,
  BigInt rounding/allocation/removal/partial shares); `lib/posting.dart` interfaces;
  `../packages/pos_data/sql/001_foundation.sql` executable foundation schema,
  immutable triggers, unique sources and reconciliation; Drift native connection
  in `../packages/pos_data/lib/database.dart`; transactional customer-opening
  writer in `lib/customer_opening.dart`. No UI, auth or operational sale yet.
- References: MONEY-01, UNIT-01, STOCK-01, LG-01/08, ACCOUNT-01, CASH-02;
  AC-LG-01, relevant portions of AC-P-02/05/11 and historical regressions 1–6.
  Mapping/limits/recovery/migration plan: `../docs/M0_CONTRACTS.md`.
- Environment: Windows 11 26200.9457, Flutter 3.44.4, Dart 3.12.2, VS Community
  2026 18.2.1, Windows SDK 10.0.26100.0. Doctor confirms Windows toolchain;
  PATH points at G: SDK while active SDK is C:. Explicit C: commands used.
  No Git repository existed. No munshi-engineering skill found in available roots.
- Commands run: `flutter --version; flutter doctor -v` succeeded with normal SDK
  access (initial restricted launches stalled); doctor warns SDK PATH mismatch
  and irrelevant Android licences. `dart pub get` in pos_data succeeded, pinned
  Drift 2.35.3/sqlite3 3.8.0 with lockfile. `dart test/exact_test.dart` from pos_core
  passed 72,551 assertions (`evidence/m0_domain.txt`), including stock checkpoints
  only, not full shop-day application postings. `dart analyze` pos_core: no issues.
- Database command from workspace: `python -m unittest discover -s packages/pos_data/test -v`
  passed 9 tests, exit 0 (`evidence/m0_database.txt`). Initial restricted run could
  not open temporary DB; subsequent run found and fixed an unclosed snapshot
  connection on Windows. No assertion removed. These are NEW schema tests, not
  handoff validator results.
- Dart integration: `dart run test/opening_test.dart` from pos_data passed 35
  assertions, exit 0 (`evidence/m0_drift.txt`): precommit rollback, denied actor,
  after-commit lost response/reopen/retry, payload conflict, duplicate opening,
  opening balance, no money/stock and integrity. Authority callback is injected;
  full authentication, approval replay, concurrent writers and OS-process crash
  coverage remain unimplemented. Snapshot test is not interrupted restore proof.
- Approval: owner explicitly approved E-02 proposed negative-stock cost/settlement
  policy in this chat on 28 October. Recorded in DECISIONS.md. E-03 freight and
  E-04 expiry questions remain pending; no proposal treated as approved.
- Blockers/unrun: complete schema entity groups/migrations, full shop-day domain
  and application postings, E-02 return/settlement edge cases, E-05 workflows,
  auth/approval/recovery/restore fault matrix, Windows executable/UI and devices.
  No physical printer/scanner/drawer supplied or tested. No live cutover approved.
- Exact next action: expand M0 financial domain fixture coverage (running customer
  settlement, supplier-return variance, recorded earnings and complete shop-day
  checkpoints), then implement/test remaining schema/posting contracts. Resolve
  only the dependent freight/expiry work when owner answers arrive.

## Implementation checkpoint — M0 slice 2

- Added `../packages/pos_core/lib/settlement.dart` with current-dues-first receipt/
  return allocation, actual cash/change/refund distinction, confirmed transfer fee,
  supplier-return stock-versus-credit variance, recorded earnings, explicit freight
  conservation and deficit receipt matching. Tests in `test/financial_test.dart`
  consume independent JSON and verify all 11 shop-day state checkpoints and final
  operating loss 31,614 paisa. These are domain fixtures, not full DB postings.
- References: LG-02/03/04/06/09, REPORT-01, CASH-01, E-01/02/03/05/06;
  AC-LG-02/04/05/07/10/11 and arithmetic portions of AC-P-02/05.
- Added `../packages/pos_data/test/crash_test.dart` and `crash_worker.dart`:
  actual child-process exit before/after commit at six opening boundaries, followed
  by reopen/retry and exactly one document/entry/request/audit. Passed six cases.
  Opening integration now passes 36 assertions including eight simultaneous
  retries of an already-committed request. Fresh concurrent first submissions and
  multiple independent writers are not yet tested or supported as a topology.
- Windows harness corrections: child native SQLite assets must live in a separate
  temporary package to avoid replacing a loaded DLL. Initial shared-DLL and direct
  VM-asset attempts failed; compiled worker lacked native asset linkage. Final
  source worker with isolated pinned/offline-resolved package passed. No assertions
  weakened. `tools/check.ps1` records commands, working directories and exit codes.
- New evidence: `evidence/m0_financial.txt`, `m0_crash.txt`, `m0_core_analyze.txt`,
  `m0_data_analyze.txt`, `m0_environment.txt`; existing domain/database/Drift logs
  refreshed by the complete recorded runner. Environment includes Python 3.14.3,
  Python SQLite 3.50.4; Dart native SQLite is supplied by pinned sqlite3 3.8.0.
- Owner additionally approved E-03 “Require reviewed allocation” on 28 October
  2026 in this chat; DECISIONS.md records provenance. E-04 remains pending.
- Remaining: M0 is IN PROGRESS with expiry policy dependent work BLOCKED.
  Negative-stock return-before/after-settlement workflow, complete original-sale
  corrections/exchanges, persisted financial command coverage, sales snapshots,
  authority/authentication, restore swap interruption, remaining schema entities,
  upgrade fixtures and Flutter UI/Windows executable have not passed acceptance.
  No printers/scanners/drawers were tested. No production readiness or real data.
- Exact next action: implement positive-stock accepted receipt and sale snapshots
  through the same single-writer Drift transaction, then run the shop-day fixture
  as actual database commands with per-command fault/duplicate tests. Preserve
  disabled expiry eligibility until E-04 is answered; add original-linked negative
  stock return/settlement fixtures before enabling that exception.

## Implementation checkpoint — M0 slice 3

- Added `../packages/pos_data/sql/002_positive_stock.sql`, an additive transactional
  v1→v2 migration; v1 schema is unchanged. New purchase-source, accepted-receipt,
  sale/line/payment snapshot tables, immutable triggers, source-only recognition
  guards and receipt/sale reconciliation views. Updated `lib/database.dart` to
  apply the explicitly supplied v2 migration; unsupported newer versions fail.
- Added `../packages/pos_data/lib/positive_stock.dart`: idempotent source creation
  without stock/payable, cumulative-cost partial acceptance, positive-stock named
  sale with separate Unit/rate/conversion and original COGS/name/account snapshots.
  Full customer charge plus separate receipt and one canonical confirmed named
  electronic money event commit with stock/cache/audit/request. The transaction
  rechecks authority, receiving state, balances and reconciliation. No cash flow
  is enabled before shift attribution exists.
- References: STOCK-01, UNIT-01, MONEY-01, LG-02/05/08, SALE-01, ACCOUNT-01;
  AC-LG-02/06, relevant portions of AC-P-02/04/07/11, historical regressions
  1–5/9/10. Detailed command/schema/test map: `../docs/POSITIVE_STOCK_SLICE.md`.
- `test/positive_stock_test.dart` passes 114 actual Drift/SQLite assertions:
  accepted-only supplier charges, 30kg/Rs8,100 weighted inventory, sale COGS,
  full charge/separate payment, rollback at each tested boundary, lost response,
  fresh simultaneous duplicate submissions, competing stale carts, final-unit
  stock value exhaustion, renamed-data snapshots and direct SQL mutation/type/
  source guards. v1 posted opening amount/date survive upgrade to v2.
- `test/test_upgrade.py` adds independent direct-SQL preservation and interrupted
  DDL rollback tests; Python suite now passes 11 tests. Those interruptions close
  an uncommitted connection, not an OS process. Actual process termination is in
  the separately extended `test/crash_test.dart` and `test/crash_worker.dart`:
  21 before/after-commit termination/reopen/retry cases across opening, accepted
  receipt and sale/payment passed with exactly-once effects and reconciliation.
- Commands: explicit C: Dart `format lib test/positive_stock_test.dart`,
  `run test/positive_stock_test.dart`, `run test/crash_test.dart`, `analyze` from
  pos_data; Python `-m unittest discover -s packages/pos_data/test -v` from root.
  All completed with exit 0. `../tools/check.ps1` now records the positive-stock
  suite as `evidence/m0_positive_stock.txt`, alongside refreshed prior checks.
- Remaining limitations: mandatory injected authority callbacks still need real
  login/caps/single-use approvals. This slice supports ordinary stock, zero-freight/
  zero-discount sources, named customers, and no payment or one confirmed bank/
  wallet payment up to bill total. Cash, walk-ins, split/excess tender, discounts,
  lots/expiry, negative-stock exception, returns/refunds, claims and counts are
  not silently approximated. Full shop-day remains domain-only, not DB postings.
  M0 is IN PROGRESS, E-04 dependent eligibility BLOCKED; M1–M6 not complete.
  No UI, physical printer/scanner/drawer qualification or real records/cutover.
- Exact next action: implement original-sale-linked partial return eligibility,
  cumulative original net/COGS residues, saleable/quarantine destinations and
  separate refund obligations with duplicate/over-return tests; then add the
  cash shift/collection commands required to run the full shop day in SQLite.

## Historical handoff baseline

### Completed in the original handoff

- Consolidated approved v4.0 discussion into canonical Markdown.
- Preserved seven specification PDFs and two matching statement samples as supporting references.
- Included selected actual mockup-page PNGs, source provenance and hash manifest.
- Defined milestones, independent expected fixtures, audit regressions and bounded open decisions.
- Package/reference validation is recorded in evidence/handoff_validation.txt after execution.

## Not completed

At initial handoff there was no application source or executable schema. The
implementation checkpoints above supersede that baseline. A Flutter UI project,
installer and live-shop configuration still do not exist. Handoff validation is
not application/backend/Windows/device evidence.

| Milestone | Status | Evidence |
| --- | --- | --- |
| M0 Engineering/schema | IN PROGRESS | Implementation checkpoints and m0_* evidence above |
| M1 Foundation/recovery | NOT STARTED | None |
| M2 Catalogue/stock/purchase | NOT STARTED | None |
| M3 Sales/accounts | NOT STARTED | None |
| M4 Money/reports/UI | NOT STARTED | None |
| M5 Release/device | NOT STARTED | None |
| M6 Real-shop pilot | NOT STARTED | Owner approval required later |

## Original handoff next action (superseded by implementation checkpoints)

When instructed to implement: inspect repository/environment; read AGENTS.md and PLAN.md; begin M0. Create the executable schema and financial tests, resolve engineering details, and prepare focused policy examples for DECISIONS.md E-02/E-03/E-04/E-06 as necessary. Do not ask again about settled rules. Continue independent work while a question waits.

## Session checkpoint template

- Date and milestone:
- Completed code/files:
- Requirement and acceptance IDs:
- Commands actually run and results:
- Evidence paths:
- Failed/blocked/unrun checks:
- Decisions and actual approval evidence:
- Next exact action:
- Repository state/user work to preserve:

## Current next action

Complete remaining E-05 linked-exchange/correction and negative-stock-return cases,
then implement production authority/one-use approvals and tested backup/restore.
The cash/collection and full-shop-day database slice is now implemented below.
E-04 eligibility stays blocked pending the owner reply.
M0 is not complete; no claim of completed M1–M6 or real-device qualification.

Slice 2 verification (historical): `./tools/check.ps1` from workspace root exited 0; all seven
recorded checks passed. A subsequent receipt-fragment rounding regression was
added to `financial_test.dart` (one receipt split across three deficits conserves
100 paisa as 33/34/33). `dart test/financial_test.dart` and `dart analyze` in
pos_core passed again, exit 0. Slice 3 adds the data-layer work documented above.

Current slice verification: `./tools/check.ps1` from workspace root completed
with exit 0. All eight recorded checks passed: domain, financial fixtures,
pos_core analyzer, 11 direct SQLite/upgrade tests, 36 opening assertions,
114 positive-stock assertions, 21 actual process-crash cases and pos_data analyzer.
Evidence logs include exact commands/working directories and exit codes. Full
shop-day remains domain-only; device/UI/production recovery gates remain unrun.

## Implementation checkpoint — M0 slice 4

- Added `../packages/pos_data/sql/003_returns.sql`: additive v2→v3 sale-return,
  refund-obligation and refund-payment tables; cumulative SQL over-return/refund
  guards, immutable triggers and return/refund reconciliation views.
- Updated `lib/database.dart` for explicitly supplied sequential v3 migration and
  `lib/positive_stock.dart` for original-linked partial returns, original net/COGS
  cumulative residues, separate saleable/quarantine stock, current-dues-first
  reduction, excess refund obligation and confirmed named electronic refunds.
  Receiving Off still allows settlement. Original documents remain immutable.
- Requirements/acceptance: LG-03/04/08, STOCK-01, MONEY-01, UNIT-01, E-01/05;
  AC-LG-11, relevant AC-P-07/11 and historical regressions 6/9/10. Contract and
  supported boundaries: `../docs/RETURNS_SLICE.md`.
- `test/returns_test.dart` passed 68 Drift/SQLite assertions: allocation residues,
  current dues versus refund, later-bill separation, condition destination,
  original v2 sale migration, denied test cashier, over-return/refund/direct SQL
  mutation rejection, before-commit rollback, lost return response/reopen and
  eight simultaneous duplicate refund submissions. Test authority callbacks are
  not production login/PIN/cap enforcement.
- `test/returns_crash_test.dart` plus expanded `crash_worker.dart` passed 13 actual
  child-process exit/reopen/retry boundaries for returns/refunds; row counts,
  canonical money, stock reconciliation and residual obligations match once.
  Existing opening/receipt/sale process suite remains part of the full runner.
- Commands run from pos_data: explicit C: Dart `format lib test/returns_test.dart`,
  `run test/returns_test.dart`, `run test/returns_crash_test.dart`, `analyze`:
  exit 0, analyzer no issues. `../tools/check.ps1` now includes recorded return
  and return-crash checks in `evidence/m0_returns.txt` and `m0_returns_crash.txt`.
  Direct migration suite additionally tests v3 preservation and DDL interruption.
- Remaining: M0 IN PROGRESS; E-04 dependent expiry eligibility BLOCKED. No linked
  exchange, missing-bill return, negative-stock settlement return, cash refund,
  closed-shift correction, full auth/one-use approval, UI or physical devices.
  Full shop-day remains domain-only until remaining commands are persisted.
  No real-shop data used or cutover performed.
- Exact next action: implement cash shifts/collections and their attribution,
  then the remaining full-shop-day postings, keeping those acceptance gates open.

Slice 4 final verification: `./tools/check.ps1` completed with exit 0. All ten
recorded checks passed, including 68 return/refund assertions, 13 direct SQLite
schema/upgrade tests, 13 actual return/refund process crashes plus the previous
21 opening/receipt/sale crashes, domain fixtures and both analyzers. Evidence:
`evidence/m0_returns.txt`, `m0_returns_crash.txt`, `m0_database.txt`, `m0_crash.txt`
and the other runner logs.

Review also fixed a request-identity defect in `positive_stock.dart`: sale lines
are copied into an unmodifiable list before any asynchronous work so a caller's
draft edits cannot change effects after canonical payload capture. Added an
in-flight cart-edit regression in `positive_stock_test.dart`. Its first ad-hoc run
collided with the running suite's loaded Windows SQLite DLL and did not execute;
after the suite completed it was rerun serially and passed all 115 receipt/sale
assertions, exit 0 (`evidence/m0_positive_stock.txt`). Analyzer passed on the final
source. No assertions were removed or weakened. Production auth/approvals, UI,
cash workflows and physical hardware remain unimplemented/unqualified as above.

## Implementation checkpoint — M0 slices 5–6

- Added `../packages/pos_data/sql/004_cash_collections.sql`: transactional v3→v4
  upgrade preserving existing refunds while permitting collection-sourced excess;
  immutable shifts/closes/collections, cash shift FK/guards, tender snapshots,
  cutover stock, controlled money sources, paid expenses, transfer/loss tables,
  reconciliation and narrow recorded-earnings view. No existing migration edited.
- Updated `lib/database.dart` and `lib/positive_stock.dart`: open/count/close shifts,
  cash checkout, running collections, actual change versus retained excess,
  opening stock/account balances, supplier advances/payments, paid expenses,
  owner drawings, completed paired transfers/fee and stock loss. All source effects,
  canonical money, ledgers, snapshots, audit and request commit atomically.
  Variance authority is rechecked against the live exact difference inside commit.
- References: LG-01/02/03/05/06/08/09, ACCOUNT-01, CASH-01/02, STOCK-01, LOSS-01,
  MONEY-01/UNIT-01, REPORT-01; AC-LG-01–07/11 (supported portions), AC-P-02/04/05/11
  and all 11 shop-day checkpoints. Detailed map: `../docs/CASH_SHOP_DAY_SLICE.md`.
- Actual checks: `run test/shop_day_test.dart` passed 749 database assertions,
  including all 11 JSON checkpoints, per-logical-write rollback with no partial
  rows and lost-response/reopen/retry for every event. Closing/profit agree with
  independent fixture: inventory 729,386 paisa, cash 329,000, wallet 60,000,
  customer dues 310,000, supplier payable 360,000; operating loss 31,614 paisa.
  This is now actual application/database evidence, beyond earlier domain math.
- `cash_test.dart` passed 78 assertions before the final variance-denial addition;
  `money_ops_test.dart` passed 31, including per-transfer-leg rollback and exact
  fee allocation. `returns_test.dart` passed 73, preserving existing refund rows
  through v4. `cash_crash_test.dart` passed 19 real process-termination/reopen/retry
  cases (shift/collection/close), additional to prior 34 cases. Analyzer: no issues.
  Final recorded suite below supersedes these intermediate counts.
- Commands: explicit C: Dart `format lib test/...`, `run test/cash_test.dart`,
  `run test/shop_day_test.dart`, `run test/money_ops_test.dart`,
  `run test/returns_test.dart`, `run test/cash_crash_test.dart`, `analyze`:
  completed commands above exited 0. `../tools/check.ps1` now records these plus
  all prior checks as `evidence/m0_cash*.txt`, `m0_shop_day.txt`, `m0_money_ops.txt`
  and prior logs. Python upgrade suite tests v4 interruption with FK enabled.
- Remaining: M0 IN PROGRESS; E-04 dependent lot eligibility BLOCKED. Production
  login/caps/action-bound approval, original-linked exchange/correction, negative
  stock settlement/returns, counts/claims, date-filtered complete reports, backup/
  restore swap, Flutter UI and device qualification remain unfinished. Cash refund,
  checkout excess, walk-in and split tender are not yet supported. No live data.
- Exact next action: complete linked-exchange/correction financial contracts and
  database tests, then production approval/authentication and restore fault tests.

Slices 5–6 final verification: `./tools/check.ps1` from workspace root exited 0;
all 14 recorded checks passed. Results: 72,551 numeric assertions; financial
domain fixtures; both analyzers clean; 15 direct SQLite/schema/upgrade tests;
36 opening, 115 receipt/sale, 73 return/refund, 81 cash/collection/close,
749 full-shop-day and 31 money-operation database assertions; plus 19 cash,
13 return/refund and 21 opening/receipt/sale actual process-crash/retry cases
(53 total). Exact commands, working directories and exit codes are in the
`evidence/m0_*.txt` logs. No code changes followed the completed suite.

The preliminary format command used a package-relative path from workspace root
and found no file; the correct `dart format packages/pos_data/test/cash_test.dart`
was then run successfully. This did not skip or weaken a test. No live accounts,
real customers, real-shop stock or external financial services were accessed.

## Implementation checkpoint — M0 slice 7

- Added `../packages/pos_data/sql/005_equal_exchange.sql` and optional v5 migration
  in `lib/database.dart`. Existing v1–v4 migrations are unchanged. Immutable linked
  return/replacement and explicit zero settlement have a direct SQL guard and
  reconciliation view.
- Added `PositiveStockWriter.equalExchange` in `lib/positive_stock.dart`: atomic
  original-linked partial return plus equal-price replacement for different
  products. Customer derives from original; submitted replacement list is frozen.
  Original net/COGS shares and replacement live average are distinct. No money
  movement, dues change or consumption of an existing refund obligation. Nested
  child savepoints never emit a false after-commit signal.
- References: SPEC LG-04/LG-08, STOCK-01, MONEY-01, UNIT-01; E-01/E-05; AC-P-11,
  historical regressions 3/6/8. Contract/scope: `../docs/EXCHANGE_SLICE.md`.
- `test/exchange_test.dart`: 87 actual Drift/SQLite assertions passed, including
  all-table comparisons after each of 17 injected write occurrences, lost
  response/reopen/retry, eight duplicate submits, historical immutability,
  partial/quarantine returns, over-return, changed payload and denied test actor.
  Final review also rejects pre-existing internal child request IDs, preventing a
  separately posted sale from being silently adopted as an atomic exchange side.
  Rs100 original cost Rs60 exchanged for Rs100 replacement cost Rs80 reduces
  recorded margin Rs20; actual money and pre-existing Rs5 refund stay unchanged.
- `test/exchange_crash_test.dart` with expanded `test/crash_worker.dart`: 18 actual
  process-exit/reopen/retry cases passed, covering every repeated logical write
  and outer commit. A crash after either child savepoint leaves no partial side.
  `test_upgrade.py` adds v4→v5 history preservation and connection interruption
  at each DDL boundary; Python suite passed 16 tests. Connection interruption is
  distinguished from actual process posting crashes.
- Commands from pos_data: explicit C: Dart `format lib test/exchange_test.dart
  test/exchange_crash_test.dart test/crash_worker.dart`, `analyze` (exit 0, clean).
  Workspace `./tools/check.ps1` records exact commands/results in
  `evidence/m0_exchange.txt`, `m0_exchange_crash.txt`, `m0_database.txt` and the
  existing regression logs. Full regression final result follows when complete.
- Remaining: M0 IN PROGRESS; E-04 eligibility still pending owner approval.
  Unequal-price/same-product exchanges, missing-bill valuation, negative-stock
  returns, bookkeeping corrections, production login/caps/one-use approvals,
  restore swap, Flutter UI and physical printer/scanner/drawer qualification
  are unfinished. Synthetic test authority is not production security evidence.
  No real data, migration or deployment was authorised/performed.
- Exact next action: implement original-linked wrong-customer collection
  correction without a second physical-money movement, preserving the original
  money event and closed-shift count; test live target-dues eligibility, duplicate
  correction, rollback, process recovery and explicit closed-shift authority.

Slice 7 final verification: workspace `./tools/check.ps1` exited 0 with all
16 recorded checks passing: 72,551 numeric assertions, financial domain fixtures,
16 direct SQLite/schema/upgrade tests, the existing opening/sale/return/cash/
shop-day/money-operation database suites, 84 initial exchange assertions, both
analyzers and 71 actual process-crash/retry cases (18 new + 53 existing).
The subsequent internal-child-ID collision guard was checked with targeted
`dart run test/exchange_test.dart` (87 assertions),
`dart run test/exchange_crash_test.dart` (all 18 process cases again) and
`dart analyze` (no issues); all exited 0. These targeted final runs supersede
the exchange/analyzer logs in `evidence/`; other regression code paths were not
changed. No test assertions were removed or weakened. No Flutter build or
physical device qualification was performed; application UI and production
permissions remain open gates. No real-shop records were accessed.

## Implementation checkpoint — M0 slice 8

- Added `../packages/pos_data/sql/006_collection_corrections.sql` and optional v6
  migration in `lib/database.dart`; v1–v5 migrations remain unchanged. Immutable
  original-linked correction source, exact ledger/source reconciliation, effective
  collection attribution and separately listed post-close correction queries.
- `PositiveStockWriter.correctCollectionCustomer` in `lib/positive_stock.dart`
  reattributes a fully applied standalone collection through opposite customer
  entries. It preserves the canonical money event, original date/account/shift,
  tender/change and original close. The target must have enough live dues; excess
  refund cases are rejected. An already closed shift requires a separate exact
  authority check; the close ID at approval is saved. Reviewed names are snapshots.
- References: SPEC LG-08/09, LG-03, MONEY-01; E-05; AC-LG-09, AC-P-11 and the
  tested callback boundary of AC-P-07. Contract: `../docs/CORRECTIONS_SLICE.md`.
- `test/correction_test.dart`: 111 actual Drift/SQLite assertions passed, including
  complete populated v5 history preservation, all-table rollback after each of
  seven write occurrences, independent dues/money expectations, stale preview,
  denied cashier/closed-shift authority, exact approval payload, loss of response,
  reopen/eight concurrent retries, original rows and dates, SQL mutation/value
  guards, receiving Off and no retrospective post-close relabelling.
- `test/correction_crash_test.dart`, shared `test/crash_support.dart` and expanded
  `test/crash_worker.dart`: eight actual child-process termination/reopen/retry
  cases passed. No partial correction or duplicate physical movement survives.
  `test_upgrade.py` adds each-DDL interruption for v5→v6; all 17 Python tests pass.
- Commands: explicit C: Dart `format lib test/correction_test.dart
  test/correction_crash_test.dart test/crash_worker.dart test/crash_support.dart`;
  `run test/correction_test.dart` exit 0. Initial analyzer found a nullable-return
  warning in a test callback; fixed it with explicit `transaction<void>` without
  changing assertions. Workspace `./tools/check.ps1` is recording all checks;
  final full-run outcome follows. Evidence: `evidence/m0_correction.txt`,
  `m0_correction_crash.txt`, `m0_database.txt` and the existing regression logs.
- Remaining: M0 IN PROGRESS; E-04 expiry eligibility still pending. Wrong amount/
  account, excess-collection and checkout corrections, correction chains, waivers,
  broader exchanges and negative-stock returns remain unfinished. Production
  auth/caps/one-use approval, restore swap, Flutter UI and device qualification
  remain open. No real shop data or deployment used.
- Exact next action: implement LG-09's distinct noncash waiver and AC-LG-10
  (Rs5,000 dues, Rs4,500 actual receipt, Rs500 write-off), with live dues and
  authority, once-only earnings recognition and atomic/recovery database tests.

Slice 8 final verification: `./tools/check.ps1` completed with exit 0. All 18
recorded checks passed, including 111 correction database assertions, eight new
actual correction process-crash cases and the 71 previous cases (79 total).
Numeric/domain fixtures, all 11 persisted shop-day checkpoints, existing financial
database suites and both analyzers passed. The waiver addition below was developed
while existing isolated crash workers finished; its new v7 paths are verified by
the separately recorded targeted checks below. Existing v1–v6 migration files
and existing financial command effects were not changed by the waiver addition.

## Implementation checkpoint — M0 slice 9

- Added `../packages/pos_data/sql/007_customer_waivers.sql` and optional v7
  migration in `lib/database.dart`; earlier migrations remain unchanged. Immutable
  waiver sources, exact ledger reconciliation, direct SQL guards against negative
  dues/extra entries/money/stock/refunds, and once-only `waiver_loss_paisa` in the
  existing narrow all-time earnings query.
- `PositiveStockWriter.waiveCustomerDues` in `lib/positive_stock.dart` requires
  live authority, positive exact amount, reviewed reason and sufficient current
  customer dues. The source snapshot, negative waiver entry, document, audit and
  request commit atomically. Actual collection is separate and remains recorded
  if waiver approval fails. No fake receipt or physical-money adjustment.
- References: SPEC LG-09/LG-03, REPORT-01, MONEY-01; E-05; AC-LG-10, AC-P-11 and
  posting authority boundary of AC-P-07. Contract: `../docs/WAIVER_SLICE.md`.
- `test/waiver_test.dart` passed 94 actual Drift/SQLite assertions: populated v6
  history preservation, all-table rollback at six logical write occurrences,
  denied/invalid/over-dues posting, loss of response/reopen, eight concurrent
  retries, original close, reviewed-name snapshot, direct SQL invariants and
  exact AC-LG-10. Rs5,000 opening dues − Rs4,500 actual receipt − Rs500 waiver
  leaves zero dues. Actual money is Rs4,500; the Rs500 loss is recognised once.
- `test/waiver_crash_test.dart` and expanded `crash_worker.dart` cover actual
  child-process termination/reopen/retry. Python `test_upgrade.py` adds v6→v7 DDL
  interruption; all 18 Python tests passed. The latter is connection interruption,
  not actual process-crash posting evidence. Final crash/analyzer results follow.
- Commands: explicit C: Dart `format lib test/waiver_test.dart
  test/waiver_crash_test.dart test/crash_worker.dart` exit 0. Workspace
  `./tools/check.ps1 -Only @('m0_database','m0_waiver','m0_waiver_crash','m0_data_analyze')`
  records exact commands/results in `evidence/m0_database.txt`, `m0_waiver.txt`,
  `m0_waiver_crash.txt`, `m0_data_analyze.txt`. Runner now supports optional named
  checks and rejects unknown check names; no argument still runs every check.
- Remaining: M0 IN PROGRESS; E-04 expiry eligibility pending. Wider corrections,
  exchanges, negative-stock/freight integration, lots/counts/claims, production
  login/caps/one-use approval, complete period reports/exports, restore swap,
  Flutter UI and physical device qualification remain unfinished. No test
  callback is represented as production permissions; no live data/cutover.
- Exact next action: implement consistent backup validation and recoverable
  restore swap, with safety snapshot and real process termination/reopen tests
  at each replacement phase, before wiring persistent Flutter application setup.

Slice 9 final verification: the recorded selective command above exited 0.
All four selected checks passed: 18 direct SQLite/schema/upgrade tests, 94 waiver
database assertions, seven actual waiver process-crash/reopen/retry cases and
final pos_data analysis (no issues). Together with the completed slice 8 full
regression run this provides 86 distinct real process-crash cases (71 existing,
eight correction, seven waiver). These counts are application/database evidence;
the separate domain/JSON fixture checks are not called backend tests. The full
runner now contains 20 checks; the waiver addition was verified selectively,
not represented as a second complete 20-check run. No source changed after this
verification, apart from checkpoint/documentation edits. Test assertions were
preserved. Synthetic test directories were cleaned after database handles closed.
Windows Flutter build/UI, real printer/scanner/drawer tests and real-shop deployment
remain unperformed; none is claimed as passed or approved.

## Implementation checkpoint — slice 10, recovery foundation

- Added `../packages/pos_data/lib/recovery.dart`: SQLite online backup, standalone
  snapshot/manifest publication, exact current-schema fingerprint, SHA-256 file
  and full logical-content validation, integrity/FKs, all 11 posting/stock views,
  request/audit provenance and balance checks. No SQL migration/history edited.
- Restore validates the approved preview hash, authority and staged candidate;
  closes application connections; creates a verified safety snapshot; publishes
  intent before generation renames; and commits only after actual app reopen and
  content/reconciliation verification. OS lock serializes maintenance. Retained
  originals/rejected generations and repeatable rollback protect interrupted
  swaps. Immutable request IDs prevent repeated restore from erasing later posts.
- References: SPEC OPS-01, ARCHITECTURE backups/migration, PLAN M0 recovery
  contracts and partial M1 implementation, AC-P-11. Full contract and limits:
  `../docs/RECOVERY_SLICE.md`. This is not a completed M1 or deployment gate.
- `test/recovery_test.dart` passed 125 actual database/filesystem assertions:
  live committed WAL snapshot/uncommitted exclusion, later writes excluded,
  independent financial/stock expectations, corrupt bytes/schema/cache/FK/ledger/
  request rejection, all 12 restore exception phases, denied/stale/reused request,
  preservation of unrelated files, real OS lock, actual reader/writer close,
  failed app reopen, twice-interrupted rollback and torn unpublished metadata.
- `test/recovery_crash_test.dart` / `recovery_worker.dart` / `recovery_fixture.dart`
  passed 22 scenarios: 26 actual child-process exits at 21 distinct backup,
  cutover and rollback boundaries, plus corrupt committed-candidate recovery.
  Every completed backup is actually restored; financial balances, stock and
  once-only posting request identity are queried through Drift afterward.
- `test/crash_support.dart` now accepts an optional worker and fixture files.
  Existing correction/waiver crash suites reran and passed eight/seven cases.
  All native tests ran serially to avoid Windows loaded SQLite DLL replacement.
- Dependency: `crypto: 3.0.8` (BSD-3-Clause) promoted from the existing transitive
  lock to a pinned direct checksum dependency. No runtime dependency version
  upgraded. Official sources and installed API were inspected; offline resolution
  succeeded. Provenance: `evidence/m1_recovery_dependencies.txt` and recovery doc.
- Commands: explicit C: Dart `pub get --offline`, `format lib/recovery.dart
  test/recovery_fixture.dart test/recovery_test.dart test/recovery_worker.dart
  test/recovery_crash_test.dart test/crash_support.dart`, and `analyze` (clean).
  From root `./tools/check.ps1 -Only @('m0_correction_crash','m0_waiver_crash',
  'm1_recovery','m1_recovery_crash','m0_data_analyze')` exited 0; all five passed.
  Exact commands/results: `evidence/m1_recovery.txt`, `m1_recovery_crash.txt`,
  `m0_correction_crash.txt`, `m0_waiver_crash.txt`, `m0_data_analyze.txt`.
- Remaining: only current v7/healthy original restore supported. Initially corrupt
  or missing active DB repair, old-version migration/restore, automatic retention,
  daily external copy/last-success UI, production authority, external-drive and
  power-loss qualification remain unfinished. No claim of actual power-cut testing.
- Exact next action at this checkpoint: integrate the recovery service into an
  application-owned serial database lifecycle, before opening a lazy Drift DB.
  Completed by slice 11 below.

## Implementation checkpoint — slice 11, application database ownership

- Added `../packages/pos_data/lib/application_database.dart`: explicit data-home
  generation layout; lifetime application OS lease; owned persistent Drift
  connection; queued access/posting, backup, restore and disposal; startup recovery
  before any DB create/open; initialized marker; missing-DB refusal; verified
  reopened connection after maintenance. Mandatory restore authority has no
  permissive production default. UI must use managed callbacks without retaining
  database handles/subscriptions; production login and tokens are not implemented.
- `test/application_database_test.dart` passed 24 lifecycle assertions: real
  first-run empty schema, second-owner refusal, live queued posting after restore,
  actual backup, denial/retry, preservation of later financial postings, restart
  persistence, missing-DB refusal, disposed-owner refusal, and one additional real
  process exit after the old generation moved. Startup recovers original financial
  history before Drift can accidentally create an empty replacement.
- References: ARCHITECTURE one writer/recovery/persistent data, PLAN M1, SPEC OPS-01,
  AC-P-11. Contract and scope: `../docs/RECOVERY_SLICE.md`.
- Commands: explicit C: Dart `format lib/application_database.dart
  test/application_database_test.dart`; root
  `./tools/check.ps1 -Only @('m1_application_database','m0_data_analyze')` exited 0;
  both passed, final analyzer no issues. Exact evidence:
  `evidence/m1_application_database.txt`, `m0_data_analyze.txt`.
- Remaining: M0 IN PROGRESS (including pending E-04 eligibility); M1 partial.
  This is a data-layer application owner, not a Flutter executable. Windows UI,
  system user-data path/setup, production login/caps/one-use approval, versioned
  application upgrades, full reports and device qualification remain incomplete.
  No Windows app build, real printer/scanner/drawer, external drive or power-loss
  qualification was performed. Synthetic records only; no real-shop cutover.
- Exact next action: add explicit repair from a verified backup when an already
  initialized active DB is missing/corrupt, preserving damaged originals and
  testing restart through that repair; then wire Windows/bootstrap and production
  authentication. Do not silently create an empty DB or pretend the current
  healthy-source restore path handles this repair case.

Final verification for slices 10–11: all seven selected recorded checks across
the two commands above passed. The runner now contains 23 available checks; this
was targeted validation of the new services/shared helper, not a claimed full
23-check run. Existing financial command source and SQL versions 1–7 were not
modified. The recovery tests use actual synthetic application/SQLite data,
not handoff-validation output. All synthetic recovery directories were removed
after handles closed and their resolved workspace locations were checked. No
assertions were weakened; no source changes followed final passing verification.

## Implementation checkpoint — slice 12, explicit repair (current)

- Extended `../packages/pos_data/lib/recovery.dart`: explicit repair request mode
  bound to ID/actor/reason/preview file hash; separate repair entry point and
  phase hooks; retained validated candidate; original file/absence forensic
  inventory; byte-preserving generation move; durable repair intent and repeatable
  finish-forward recovery. Before intent, an aborted repair leaves posting blocked;
  afterward it completes the selected backup because no known-valid old database
  exists. It never describes corrupt original files as a validated safety backup.
- Extended `lib/application_database.dart`: repair after failed startup under the
  application lease/serial queue, explicit mode check, unavailable-state gating,
  missing initialized-generation refusal before directory creation, and reopen
  only when recovery establishes valid contents. A persistent repair-required
  marker prevents accidental empty-database creation after early interruption.
- Added detached closed-generation diagnostics. Initial repair testing exposed
  a real preservation defect: read-only SQLite inspection created WAL/SHM files
  on a failed-startup original. Startup/repair now inspect a closed main/WAL/SHM/
  journal copy in a private checked scratch directory; original bytes stay intact.
  Cleanup is shallow, regular-file/allowlist guarded and resolved beneath the
  explicit data home. The original preservation assertions were not relaxed.
- Positive old/future schema versions are refused via `UnsupportedRecoveryVersion`,
  rather than labelled corruption. Empty/version-zero current files can be repaired.
  Existing normal request JSON remains unchanged unless repair is explicitly true;
  ordinary restore rejects repair-mode requests. No SQL migration, financial
  posting implementation, dependency version or approved business policy changed.
- References: SPEC OPS-01, ARCHITECTURE restore/migration/one-writer contracts,
  PLAN M1 and AC-P-11. Contract, limits and SQLite read-only/WAL references:
  `../docs/REPAIR_SLICE.md`; R-02 records engineering provenance without attributing
  a policy/deployment approval to the owner.
- `test/repair_test.dart` / `repair_fixture.dart`: final 189 actual database/
  lifecycle assertions passed. Missing file/folder, empty, corrupt, stock-invalid
  and sidecar originals; raw byte preservation, reviewed payload/authority,
  stale preview, healthy/old/future refusal; all ten repair exception phases;
  abort versus durable intent; failed app reopen; damaged retained copy; torn
  metadata/copy; duplicate retries and preservation of later actual receipts.
- `test/repair_crash_test.dart` / expanded `recovery_worker.dart`: 27 scenarios,
  32 real process exits at fifteen distinct repair/recovery boundaries passed.
  Both absent generation and corrupt main/WAL/SHM/journal are tested. Restart
  queries real Drift financial/stock history and posting request identity; retry
  never duplicates a receipt or erases later postings. A healthy database left
  with committed WAL starts with its correct dues and is refused as repair.
- Existing suites rerun: 125 backup/ordinary-restore assertions; 22 ordinary
  recovery scenarios/26 actual child exits; 24 database-owner assertions including
  its cutover process exit. No handoff validator output is counted as backend tests.
- Commands from pos_data, explicit C: Dart `format lib/recovery.dart
  lib/application_database.dart test/repair_fixture.dart test/repair_test.dart
  test/repair_crash_test.dart test/recovery_worker.dart`; ad-hoc `run
  test/repair_test.dart` initially exposed the diagnostic defect above, then
  passed 176 assertions after the fix. Additional torn-copy and version-refusal
  regressions raised the final count to 189 without removing/weaking assertions.
- Recorded workspace command:
  `./tools/check.ps1 -Only @('m1_recovery','m1_recovery_crash','m1_application_database','m1_repair','m1_repair_crash','m0_data_analyze')`
  exited 0; all six selected checks passed. It recorded the then-current 181
  repair assertions. The final version guard was verified with
  `./tools/check.ps1 -Only @('m1_repair','m0_data_analyze')`, exit 0: 189 assertions
  and analyzer no issues. Exact commands/working directories/exit codes are in
  `evidence/m1_repair.txt`, `m1_repair_crash.txt`, `m1_recovery.txt`,
  `m1_recovery_crash.txt`, `m1_application_database.txt`, `m0_data_analyze.txt`.
  This is targeted recovery validation, not a claimed full 25-check run.
- Remaining: M0 IN PROGRESS (E-04 still pending); M1 partial. Production login,
  reviewed role caps/one-use approval, old-schema backup/restore/upgrade adapters,
  scheduled retention/external copy/last-success UI, remaining financial exception
  contracts, complete reports and Windows UI are unfinished. Missing/invalid
  published recovery metadata or damaged retained material must fail closed for
  verified recovery, not fabricate success. External-drive/power-loss and physical
  printer/scanner/drawer qualification remain unperformed. No Windows executable
  build is claimed; bootstrap/UI is not yet implemented. No live records accessed.
- Exact next action: implement a safety-backed schema-upgrade path for the next
  authentication schema, then production credential/role and action-bound one-use
  approval storage/tests and the first protected Windows bootstrap. Keep current
  backups/version adapters explicit and avoid unsupported automatic downgrades.

Slice 12 final verification: all recorded selected checks above exited 0. Financial
SQL/schema v1–v7 and prior posting rules remain unchanged. No source edits followed
the final passing repair/analyzer command. Synthetic recovery directories were
removed after all database/reader handles closed and cleanup targets were checked
against their resolved workspace prefix. New files, diagnostics and operations
used synthetic data only; no real-shop deployment or record migration occurred.

## Implementation checkpoint — slices 13–14, upgrade and protected authentication

- Added `sql/008_authentication.sql` (under `../packages/pos_data/`): empty locked
  users/grants, salted credential records, sessions, one-use approvals, security
  audit/requests, last-Admin protection and revision counters/reconciliation.
  Added `lib/schema_upgrade.dart`; versioned recovery adapters in `recovery.dart`;
  v8 adapter in `database.dart` and staged startup upgrade in `application_database.dart`.
  It snapshots v7, migrates a copy, validates all existing rows unchanged, retains
  the v7 backup and uses recoverable cross-version cutover. No v1–v7 SQL edited.
- Added `lib/credentials.dart` and `lib/authentication.dart`: supported library
  Argon2id at m=19 MiB/t=2/p=1, per-account persistent throttling, monotonic/high-water
  expiry, process/connection-bound idle sessions, Admin user/policy management and
  an actual approved-waiver vertical slice. No financial caps are pre-granted.
  Approvals bind request/actor session/effect and financial/security revisions;
  consumption, waiver, audit and request commit together. Other financial actions
  are not yet exposed by this protected facade. There is no production UI yet.
- Actual recorded checks: 19 direct schema/DDL-interruption tests; 99 upgrade
  assertions; 104 real-hash authentication/waiver assertions; 20 real upgrade
  process crashes including an open DDL transaction; seven real credential/
  approval-to-waiver process crashes. Legacy recovery also passed 125 assertions,
  22 scenarios/26 process exits; application lifecycle 24; repair 189 and 27
  scenarios/32 exits. Final analyzer clean; all 11 selected checks exited 0.
- Command: `./tools/check.ps1 -Only @('m0_database','m1_schema_upgrade',
  'm1_authentication','m1_schema_upgrade_crash','m1_authentication_crash',
  'm1_recovery','m1_recovery_crash','m1_application_database','m1_repair',
  'm1_repair_crash','m0_data_analyze')`. Exact logs are `evidence/m1_schema_upgrade.txt`,
  `m1_authentication.txt`, corresponding `_crash.txt`, and existing recovery logs.
  The runner has 29 checks; this was not a claimed full 29-check run.
- Initial analysis found a security-clock numeric inference issue and two unused
  test imports; fixed without changing assertions. An initial formatter path from
  workspace root missed its file; the correct package-prefixed command succeeded.
- M0/M1 remain incomplete; E-04 expiry pending, other protected actions/financial
  exceptions, Windows UI/bootstrap, backup scheduling and device qualification
  remain open. Tests use real application/SQLite data, not handoff validation.
- Exact next action: implement the just-approved E-07 offline one-time Admin
  recovery code, then rerun affected v8 authentication/upgrade tests. Owner approval
  is recorded in DECISIONS.md; no reset bypass was implemented before that reply.

## Implementation checkpoint — slice 15, offline Admin recovery

- Implemented approved E-07/E-08 in `../packages/pos_data/lib/admin_recovery.dart`,
  `security_generation.dart`, `credentials.dart`, `authentication.dart`,
  `recovery.dart` and additive `sql/008_authentication.sql`. First Admin setup
  returns a random offline code once; only its hash is stored. Fresh-PIN Admin
  rotation replaces it. Active-Admin PIN reset, session revocation, approval
  invalidation, code consumption, audit and request commit together. Duplicate
  retries cannot reset again or redisplay the code. No financial SQL 001–007 changed.
- Restore/repair invalidates pre-existing codes using local security records
  outside database backups, before the installed database becomes available.
  Missing security records fail closed for unauthenticated recovery. A code
  cannot reactivate an account or restore former Admin privileges. This covers
  app-managed database restore, not malicious whole-home filesystem rollback.
- Source/acceptance: approved E-07/E-08, SPEC LG-09, LG-11/LG-12, OPS-01;
  ARCHITECTURE credential/approval/migration contracts, DATA_MODEL users/roles,
  AC-LG-10 and scoped AC-P-07/11. Detailed contract and unfinished coverage:
  `../docs/AUTHENTICATION_SLICE.md`. Dependency provenance:
  `evidence/m1_credential_dependency.md` (provenance, not backend tests).
- Added actual database tests `test/admin_recovery_test.dart`,
  `recovery_code_restore_test.dart`, plus `admin_recovery_crash_test.dart` and
  its isolated worker. Codes cross worker stdin, not plaintext files/arguments.
  Tests use synthetic records and actual library Argon2id parameters.
- Affected verification command:
  `./tools/check.ps1 -Only @('m0_database','m1_schema_upgrade','m1_authentication','m1_schema_upgrade_crash','m1_authentication_crash','m1_admin_recovery','m1_recovery_code_restore','m1_admin_recovery_crash','m0_data_analyze')`.
  The runner contains 32 checks; this selects nine, not the full suite.
- Final affected results: 19 direct schema tests, 99 upgrade assertions, 104 real-hash
  authentication/waiver assertions, 20 upgrade process exits, seven approval
  process exits, 83 Admin recovery assertions and ten restore/repair anti-replay
  assertions passed. The first native Admin recovery crash check failed before
  its first requested boundary because SQLite's hook download hit a TLS handshake
  failure. Preserved log: `evidence/m1_admin_recovery_crash_dependency_failure.txt`.
  The nine-check command exited 255 at that dependency failure and did not reach
  the analyzer. Retrying only `./tools/check.ps1 -Only
  @('m1_admin_recovery_crash','m0_data_analyze')` exited 0: all nine actual recovery
  process crashes passed and analyzer reported no issues. This retry's log is
  preserved as `evidence/m1_admin_recovery_crash_network_retry.txt`.
- Hardened isolated worker setup in `test/crash_support.dart`: optional Windows
  x64 cached binary must match sqlite3 3.8.0's published SHA-256 before/after
  private copy. Supported source/system file-URI hook avoids a fresh
  download and parent DLL lock. Other crash suites retain their existing default
  setup. The first option check exposed a drive-letter URI parsing error before
  any requested crash; log `evidence/m1_admin_recovery_crash_path_failure.txt`.
  Passing a proper file URI fixed it. Final exact rerun:
  `./tools/check.ps1 -Only @('m1_admin_recovery_crash','m0_data_analyze')`, exit 0;
  nine actual reset/restore process crashes passed and analyzer found no issues.
  Final logs: `evidence/m1_admin_recovery_crash.txt`, `m0_data_analyze.txt`.
  All nine selected checks now have passing evidence across the recorded runs:
  296 application/database assertions, 19 direct schema tests and 36 distinct
  selected process-crash cases. No assertions were weakened. No full 32-check
  run or handoff-validator-as-backend result is claimed.
- Remaining blockers: E-04 expiry decision pending; M0/M1 incomplete. Broader
  protected financial action facades, remaining exchanges/corrections and
  stock/claim contracts, backup scheduling/retention/external-copy visibility,
  selected old-backup conversion and Flutter UI remain unfinished. Windows
  toolchain exists, but no Windows application build is claimed. Physical
  printer/scanner/drawer, external-drive and power-loss certification are not run.
  No real-shop records, migration or deployment were used.
- Exact next action: create the Flutter Windows bootstrap with the existing
  application database owner, persistent data outside installation, first-Admin
  setup/code presentation, lock/login and explicit recovery. Read DESIGN S01–S04
  and reference pages 45/47 before UI work. Expose only protected workflows;
  retain separate Unit columns and omit `.00` for whole monetary amounts.

## Implementation checkpoint — slice 16, Windows authentication bootstrap

- Added `../apps/munshi_windows`: native Windows runner and Flutter/BLoC app.
  Source paths: `lib/main.dart` (persistent user data outside binaries),
  `access_repository.dart` (private session and serial database owner),
  `access_cubit.dart` (page/submission/lock state), `app.dart` (setup, unlock,
  code acknowledgement, recovery and authenticated rotation), `strings.dart`
  (English externalised strings), `windows/runner/main.cpp` (1366×768 startup).
  No seeded shop/customer/stock/money records or unprotected posting screens.
- Setup is idempotent; no duplicate Enter submission. Offline-code/PIN inputs
  are obscured and clear on submit/disposal; one-time display clears on lock.
  Focus loss and five-minute idle lock; background timer does not refresh the
  domain session. A late successful login cannot revive a locked UI. Admin-only
  rotation still requires a fresh PIN. Reset retry identity survives restart
  without a plaintext credential draft. Missing/corrupt data never becomes a
  new blank shop; unavailable state has no false saved-success strip.
- Added bundled canonical SQL assets with `../tools/sync_app_sql.ps1`; an actual
  Flutter test compares all eight assets with their canonical sources. No SQL
  001–008 content changed. Data remains `%LOCALAPPDATA%/MunshiPOS`; development
  builds accept an explicit absolute synthetic `--data-home=`, release rejects it.
- Actual Flutter resolution found sqlite3 3.8.0's hooks/meta requirements conflict
  with Flutter 3.44.4's SDK pin. Selected sqlite3 3.5.2 / hooks 2.0.2 in
  `../packages/pos_data/pubspec.yaml` and locks; no SDK overrides, same Drift
  2.35.3 / cryptography 2.9.0. Pinned UI flutter_bloc 9.1.1 / bloc 9.2.1.
  `test/crash_support.dart` now verifies the 3.5.2 upstream native DLL hash and
  uses its local-artifact test hook. Initial version-specific worker path failure
  was fixed without weakening tests; preserved log
  `evidence/m1_sqlite352_worker_path_failure.txt`. Dependency provenance:
  `evidence/m1_windows_dependencies.md`. The full `./tools/check.ps1` run now has
  all 32 recorded checks ending in exit code 0, including final data analysis.
  Verified on 1 November that each log belongs to this run (not older evidence).
  Financial fixtures, atomicity/retry, recovery/repair and native crash tests
  remain passing with the Flutter-compatible pin. No handoff validator was used
  as application evidence.
- Requirements: PLAN M1; SPEC SCOPE-01, LG-11/LG-12, LANGUAGE-01, OPS-01 and
  approved E-07/E-08; ARCHITECTURE use-case/BLoC, one writer, security/persistence;
  DESIGN S01–S04 / visual pages 45 and 47; relevant AC-P-07/11. Contract/limits:
  `../docs/WINDOWS_BOOTSTRAP_SLICE.md`. No claim of full M1 acceptance.
- Windows checks: `./tools/check_windows.ps1` exited 0 on final code: analyzer
  no issues, eleven Flutter tests passed (including actual SQLite/Argon2id app
  setup/reset/restart and two visual comparisons), Windows debug executable built
  at `../apps/munshi_windows/build/windows/x64/runner/Debug/munshi_pos.exe`.
  Exact logs: `evidence/m1_windows_analyze.txt`, `m1_windows_tests.txt`,
  `m1_windows_build.txt`. The initial widget failures (Material paint ancestry
  and test scroll timing) are retained in `m1_windows_tests_initial_failure.txt`.
  Analyzer-reported test API/import errors were fixed, not suppressed.
- Visual images generated with `flutter test --no-pub --update-goldens --reporter
  expanded test/access_visual_test.dart`; after inspection/refinement the normal
  final test run compared them without updating. `test/goldens/setup_light.png`,
  `setup_dark.png`, `unlock_light.png`, `unicode_workspace.png` use installed
  Segoe UI and Material icons. Initial setup clipping was fixed with compact
  spacing/48px controls. Widget tests cover 1366×768, 1920×1080 and actual 1.25
  DPR simulation, theme/input preservation, focus, role visibility and idle lock.
  UI doubles are not called backend tests. Font files are not redistributed.
  A measured 2.35:1 dark focus-ring contrast was fixed with the approved light
  accent (9.28:1 against the input); text/button/focus contrast regression passed.
- Native debug process initialized the explicit workspace synthetic v8 database;
  post-stop read-only inspection found integrity ok, FK violations 0, users 0,
  financial documents 0. See `evidence/m1_windows_native_startup.md` for commands
  and boundaries. Both native inspection runtimes failed to initialize; the hidden
  process had no targetable window. Interactive native UI/focus/OS-scaling is not
  certified. Review PNGs above are Flutter renders, not native-window captures.
- Remaining: M0/M1 incomplete, E-04 expiry pending. First-run shop/register,
  reviewed limits/account openings, financial UI and broader protected facades,
  remaining exception contracts/reports, persistent theme setting, scheduled
  local/separate-drive backups and restore UI are unfinished. Physical printer,
  scanner/drawer, external-drive and power-loss qualification remain unperformed.
  No release build/installer, live data migration or deployment was performed.
- Exact next action: implement versioned first-run shop/register identity and
  reviewed money-account/opening setup through authenticated Admin use cases,
  including atomic/idempotent posting, restart and safety-backed upgrade tests;
  then connect its Windows forms. Do not make the authentication page stand in
  for completed shop setup or expose prototype authority callbacks in UI.

## Implementation checkpoint — slice 17, authenticated shop/register identity

- Added `../packages/pos_data/sql/009_shop_setup.sql`, `lib/shop_setup.dart` and
  schema-v9 support in `database.dart`, `application_database.dart`, `recovery.dart`
  and `schema_upgrade.dart`. SQL 001–008 is unchanged. Initial identity is
  immutable, Admin-authenticated, request-bound and atomic with audit/provenance.
  A fresh default Cash drawer is an identity only: no opening, money event,
  financial document, stock or shift. Existing drawers require explicit selection;
  their identity/receiving configuration and balances are preserved.
- A strictly forward schema update retains offline-code scope only after exact
  preservation of all old rows, including credential/code/session/audit tables,
  is proved before intent and again before exposure after commit/recovery. This
  is verified from retained canonical safety material, not trusted request flags.
  Ordinary restore/repair still revoke codes under E-08; forged upgrades that
  would revive spent credentials fail before cutover. R-04 records this technical
  distinction without attributing a new business-policy approval to the owner.
- Connected the Windows first-run form after Admin unlock in
  `../apps/munshi_windows/lib/{access_repository,access_cubit,app,strings}.dart`.
  Saved merchant identity appears in the header; other roles receive an Admin
  setup notice. Input/role/drawer selection and duplicate Enter paths are tested.
  The workspace clearly says account openings still need separate review.
  Canonical SQL assets were synced; Flutter tests compare all nine with source.
- References: SPEC SCOPE-01, ACCOUNT-01, LG-11/LG-12, OPS-01; DATA_MODEL
  shop/settings/registers; ARCHITECTURE authority/atomicity/persistence/migration;
  DESIGN S01–S04/page 45; scoped AC-P-07/11 and PLAN M1. Detailed contract:
  `../docs/SHOP_SETUP_SLICE.md`.
- Actual checks: `./tools/check.ps1 -Only @('m0_database','m1_shop_setup',
  'm1_shop_upgrade','m1_shop_crash','m0_data_analyze')` completed all five selected
  checks with exit 0: 20 direct schema/DDL-interruption tests, then-current 179
  setup assertions, ten upgrade/code-scope assertions, 26 actual native process
  exits (six setup + twenty preparation/cutover), clean data analyzer. Logs:
  `evidence/m1_shop_setup.txt`, `m1_shop_upgrade.txt`, `m1_shop_crash.txt`,
  `m0_database.txt`, `m0_data_analyze.txt`. Two additional direct-SQL trigger
  regressions are included in the final affected rerun described below.
- Final legacy/affected command completed all eight selected checks with exit 0:
  `./tools/check.ps1 -Only @('m1_shop_setup','m1_schema_upgrade',
  'm1_schema_upgrade_crash','m1_recovery','m1_application_database',
  'm1_admin_recovery','m1_recovery_code_restore','m0_data_analyze')`.
  Final results: 181 setup assertions (including both direct-SQL trigger checks),
  99 legacy upgrade assertions, twenty real legacy upgrade process exits,
  125 backup/restore assertions, 24 lifecycle assertions, 83 Admin recovery
  assertions, ten restored-code anti-replay assertions and clean analysis.
  Runner now has 35 implementation checks; no full 35-check result is claimed.
  The prior full 32-check baseline is recorded under slice 16.
- `./tools/check_windows.ps1` passed analysis, fourteen Flutter tests and Windows
  debug compilation on the v9 app. The actual SQLite app test includes atomic
  shop setup, duplicate requests and restart alongside credential/recovery tests;
  UI doubles/golden renders are identified separately. New inspected images:
  `test/goldens/shop_setup_light.png`, `shop_workspace.png`; generated with the
  visual test's `--update-goldens` run, then compared normally in the final suite.
  Exact logs remain `evidence/m1_windows_{analyze,tests,build}.txt`.
- Remaining: reviewed account-opening policy/amount/date/note and wider
  protected financial commands, persistent appearance settings, backup scheduling/
  restore UI, operational screens and remaining domain exceptions. E-04 remains
  pending; M0/M1 incomplete. Interactive native UI/focus, physical scanner/printer/
  drawer, separate-drive and power-loss qualification remain unperformed. No
  real data, release installer, live deployment or real-record migration used.
- Exact next action: implement authenticated, explicitly reviewed opening limits
  and named-account openings, with integer-paisa amounts, fresh action-bound
  approval, atomic posting/audit/request/consumption and crash/retry tests; then
  wire the corresponding Windows review form. Never infer a zero opening from
  the newly created drawer identity or pre-grant illustrative role caps.
