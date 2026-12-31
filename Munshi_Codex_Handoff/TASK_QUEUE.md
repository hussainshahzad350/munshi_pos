# Munshi POS — Autonomous Task Queue

Legend: `[ ]` Pending | `[~]` In Progress | `[x]` Done | `[!]` Blocked

## Phase A — Hygiene & Baseline
- [x] **T01: Remove stale golden failure diffs** — Delete the 136 stale PNGs under `apps/munshi_windows/test/failures/` and ensure `test/failures/` is in `.gitignore`. Do NOT touch `test/goldens/`.
- [x] **T02: Monorepo analyzer & lockfile alignment** — Copy strict `analysis_options.yaml` rules to `packages/pos_core/` and `packages/pos_data/`. Run `dart pub get` / `flutter pub get` across all 3 packages and verify `analyze` passes.
- [x] **T03: Parameterize Windows check script** — Update `tools/check_windows.ps1` to support `MUNSHI_DART` / Flutter path environment overrides (matching `tools/check.ps1`) instead of hardcoded `C:\src\flutter\bin\...`.

## Phase B — Owner Mode & Desktop Shell
- [x] **T04: Single-User Owner Mode flag (UI only)** — Add `kEnableMultiUserUi = false` in `apps/munshi_windows`. Hide *User Management* from navigation when `false`. Do NOT alter `008_authentication.sql`, `auth_users`, or `user_management.dart`. Keep stamping active Owner `user_id` into audit/approval columns.
- [x] **T05: Desktop navigation shell scaffold** — Replace the centered button stack in `_Workspace` (`app.dart`) with a persistent Windows desktop shell: top status strip, left sidebar navigation, and main content area. Wire existing working screens into the sidebar without rewriting their internal logic.

## Phase C — Finish M2 (Inventory & Purchasing)
- [x] **T06: Slice 42 — Protected Accepted Receiving (data layer)** — In `packages/pos_data`, add/verify atomic accepted-receipt posting against saved purchase sources (revalidating residual qty, unit cost, and supplier payable inside the commit transaction). Apply E-03 (freight stays separate in `paid_expenses`). Add unit tests.
- [x] **T07: Slice 42 — Protected Accepted Receiving (feature-scoped UI)** — Create `apps/munshi_windows/lib/features/receiving/` with its own Cubit and repository adapter. Wire into the desktop sidebar.
- [x] **T08: Supplier payments UI (feature-scoped)** — Create `apps/munshi_windows/lib/features/supplier_payments/` over existing `PositiveStockWriter` backend logic. Wire into the desktop sidebar.
- [x] **T09: Negative-stock provisional cost (E-02)** — Implement approved E-02 policy in `packages/pos_data` with unit tests.

## Phase D — M3 Core POS (Minimum Viable Shop)
- [x] **T10: Feature-scoped Sales/POS cart & checkout (S10–S14)** — Create `apps/munshi_windows/lib/features/sales/` wired to `PositiveStockWriter` (cash, partial/udhaar, barcode search, saved prices). Include E-04 non-blocking month/year expiry warning badge in Owner Mode.
- [x] **T11: Feature-scoped Returns & Equal Exchanges (S15–S16)** — Create `apps/munshi_windows/lib/features/returns/` over existing return/exchange backend tables.
- [x] **T12: Feature-scoped Customers & Udhaar Ledger (S50–S53)** — Create `apps/munshi_windows/lib/features/customers/` for balances, collections, and waivers.

## Phase E — M4 Shifts & Reports
- [x] **T13: Cash Shifts, Close & Paid Expenses UI (S70–S79)** — Create `apps/munshi_windows/lib/features/shifts/` over existing shift/close/expense tables (including E-03 separate freight expense entry).
- [x] **T14: Core Daily Reports & Statements (S80–S87)** — Create `apps/munshi_windows/lib/features/reports/` reading from existing SQLite reconciliation views.

## Phase F — Hardening & Backup/Restore
- [x] **T15: Offline SQLite Backup, Restore & Integrity Verification** — Create `apps/munshi_windows/lib/features/backup/` (`backup_repository.dart`, `backup_cubit.dart`, `backup_view.dart`) reusing `ApplicationDatabase` (`VACUUM INTO` hot snapshots + `swapDatabaseFile` close/swap/reopen with rollback) and `packages/pos_data/lib/backup_inspection.dart`. Includes deterministic timestamped backups with `.sha256.json` sidecar manifests, `PRAGMA integrity_check`/`foreign_key_check`/reconciliation view verification, pre-restore safety snapshot + confirmation dialog, `audit_events` logging (`backup_created`/`backup_restored`), Owner Mode `nav-backup` sidebar entry, and `backup_feature_test.dart`.

## Phase G — Hardware, Printing & PDF Export
- [x] **T16: Receipt & Statement Printing/PDF (`packages/pos_devices`)** — Create a lightweight `packages/pos_devices/` package (or clean adapter) generating thermal receipt text/ESC-POS payloads (58mm/80mm) and printable PDF receipts/udhaar statements. Wire Print/Export triggers into `features/sales/` and `features/customers/` with unit tests.
- [x] **T17: USB Barcode Scanner Focus Routing & Keyboard Shortcuts** — Add clean Enter-terminated HID barcode wedge handling and global desktop shortcuts (e.g., F1–F9 / focus scan field) in `DesktopShell` and `features/sales/` without breaking normal text input fields. Add widget tests.

## Phase I — Remaining M2/M5 Operational Polish
- [x] **T18: Supplier Returns/Claims & Physical Stock-Count Adjustments** — Create feature-scoped UI under `apps/munshi_windows/lib/features/stock_adjustments/` (or separate slices) wired to existing `PositiveStockWriter` / `stock_loss.dart` backend logic for supplier returns/claims and physical stock-count reconciliation. Add widget + real SQLite integration tests.
- [x] **T19: Shop Dashboard (S05) Landing View** — Replace the static workspace overview panel in `app.dart` / `DesktopShell` with a read-only `apps/munshi_windows/lib/features/dashboard/` summary view (today's sales, cash drawer/shift status, low stock/expiry warnings, open udhaar, last backup timestamp). Add widget + real SQLite integration tests.

## Phase K — Audit Remediation (`T20`–`T23`)
- [ ] **T20: Backup/Restore Safety & Auth Hardening (P0-1, P0-2, P0-3, P0-4, P1-8, P1-14)** — Eliminate `liveFile.deleteSync()` before `rename()` with durable restore-pending marker and safe rename-swap/rollback; make `ChecksumStatus.missing` fail restore by default and verify all `.sha256.json` manifest fields + re-hash staged bytes (fix TOCTOU); add transient file-lock (`errno 32`) retry with backoff in `removeSqliteSidecars()` and `swapDatabaseFile()`; require active authenticated Admin session + PIN verification for `createBackup()` and `restoreFromBackup()` with session revocation/lock after swap; run `PRAGMA foreign_key_check` in `verifyReopen()` and add `followLinks: false` symlink/junction checks; add regression tests.
- [ ] **T21: Stock Adjustments Atomicity, Auth & E-02 Accounting Fixes (P0-5, P0-6, P0-7, P1-1, P1-2, P1-16)** — Wrap `writer.loseStock(...)` and `INSERT INTO audit_events` in one `db.transaction()` with real active-session + role/approval check and supplier-claim `party_entries` credit; fix `013_negative_stock.sql` migration contract (`BEGIN IMMEDIATE`, `COMMIT`, `PRAGMA user_version = 13`, `UNIQUE(request_id)`, `product_id` match trigger, non-empty `evidence_note` for `manager_evidenced`) mirrored to `apps/munshi_windows/assets/sql/`; include net `stock_deficit_settlements.settlement_adjustment_paisa` in `recorded_earnings` and `ReportsRepository.loadReport`; wire `NegativeStockService.recordOversellDeficit` into POS checkout (`sales_repository.dart`) and validate payload on `reconcileReceiptArrival` replay; add regression tests.
- [ ] **T22: Receipt Crash, UTF-8 Export, Scanner & Cubit Stability (P0-8, P1-3, P1-9, P1-11, P1-12, P1-13)** — Fix `ThermalReceiptFormatter._pair` `RangeError` when `right.length == width - 1`; fix `file_export.dart` (`utf8.encode(text)` and safe temp-file replace without deleting destination first); persist `requestId` per pending submission inside all feature Cubits; pass `onBarcodeScanned` to `DesktopShell` in `app.dart`; guard `F1–F9` shortcuts behind `isEditableTextFocused()`; add `if (isClosed) return;` guards before every post-await `emit()` in `dashboard_cubit`, `reports_cubit`, `backup_cubit`, `shifts_cubit`, and `stock_adjustments_cubit`; add regression tests.
- [ ] **T23: Security & Schema Hardening (P1-4, P1-6, P1-7)** — Make `_verifyActor()` fail closed if `auth_users` is empty on post-setup endpoints across feature repositories; add additive migration `014_audit_hardening.sql` (mirrored to `apps/munshi_windows/assets/sql/`) with immutability/delete-protection triggers on `auth_sessions` and missing FK indexes on hot tables; add `packages/pos_devices` to `tools/check.ps1`; verify `dart analyze` + tests pass across all 4 packages.

## Last Session Notes
- **2026-12-31:** Queued Phase K Audit Remediation (`T20`–`T23`) following hostile read-only audit (`FAIL`: 8 P0 blockers and high-risk P1 defects).
- **2026-12-31:** `T19` complete: Added read-only Shop Dashboard (S05) landing view (`features/dashboard/`) showing today's sales, cash/bank & open shifts, open udhaar, low-stock/reconciliation alerts, and last backup timestamp; verified with widget + real SQLite integration tests. Phase G (`T16`–`T17`) and Phase I (`T18`–`T19`) are now complete and merged to `main`.
- **2026-12-31:** `T18` complete: Added `features/stock_adjustments/` reusing `PositiveStockWriter.loseStock` for physical stock-count shortages (`missing`) and supplier claims (`damaged`/`expired`/`spoiled`) with `audit_events` stamping, wired via `nav-stock_adjustments`, and verified with widget + real SQLite integration tests (0 mismatches).
- **2026-12-31:** `T17` complete: Added `BarcodeWedgeBuffer` & `DesktopShortcutHost` (`features/shell/barcode_shortcuts.dart`) with F1–F9 navigation, Ctrl+B scan focus routing, and non-interference with editable text fields; added `shortcuts_scanner_test.dart`.
- **2026-12-31:** `T16` complete: Added zero-dependency `packages/pos_devices/` (58mm/80mm thermal text, ESC/POS bytes, PDF 1.4 receipts/udhaar statements, atomic file export) and wired `PrintPreviewDialog` into `features/sales/` and `features/customers/`.
- **2026-12-31:** Owner skipped Phase H (Urdu RTL) and Phase J (Multi-User UI unlock); keeping English-first and Owner Mode (`kEnableMultiUserUi = false`). Queued Phase G (`T16`–`T17`) and Phase I (`T18`–`T19`).
- **2026-12-31:** Phase F (`T15`) complete: Offline SQLite Backup, Restore & Integrity Verification (`features/backup/`) with `VACUUM INTO` snapshots, `.sha256.json` manifests, integrity & reconciliation checks, atomic restore with pre-restore safety snapshot and rollback, `audit_events` tracking, and `backup_feature_test.dart`.
- **2026-12-31:** Phase E (`T13`–`T14`) complete: Cash Shifts, Close & Paid Expenses UI with E-03 separate freight entry (`features/shifts/`), and read-only Core Daily Reports & Statements (`features/reports/`) reading from canonical SQLite reporting & reconciliation views (0 mismatches). Paused after `T14` merge for Phase E Completion Report & Owner inspection.
