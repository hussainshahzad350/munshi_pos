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
- [ ] **T06: Slice 42 — Protected Accepted Receiving (data layer)** — In `packages/pos_data`, add/verify atomic accepted-receipt posting against saved purchase sources (revalidating residual qty, unit cost, and supplier payable inside the commit transaction). Apply E-03 (freight stays separate in `paid_expenses`). Add unit tests.
- [ ] **T07: Slice 42 — Protected Accepted Receiving (feature-scoped UI)** — Create `apps/munshi_windows/lib/features/receiving/` with its own Cubit and repository adapter. Wire into the desktop sidebar.
- [ ] **T08: Supplier payments UI (feature-scoped)** — Create `apps/munshi_windows/lib/features/supplier_payments/` over existing `PositiveStockWriter` backend logic. Wire into the desktop sidebar.
- [ ] **T09: Negative-stock provisional cost (E-02)** — Implement approved E-02 policy in `packages/pos_data` with unit tests.

## Phase D — M3 Core POS (Minimum Viable Shop)
- [ ] **T10: Feature-scoped Sales/POS cart & checkout (S10–S14)** — Create `apps/munshi_windows/lib/features/sales/` wired to `PositiveStockWriter` (cash, partial/udhaar, barcode search, saved prices). Include E-04 non-blocking month/year expiry warning badge in Owner Mode.
- [ ] **T11: Feature-scoped Returns & Equal Exchanges (S15–S16)** — Create `apps/munshi_windows/lib/features/returns/` over existing return/exchange backend tables.
- [ ] **T12: Feature-scoped Customers & Udhaar Ledger (S50–S53)** — Create `apps/munshi_windows/lib/features/customers/` for balances, collections, and waivers.

## Phase E — M4 Shifts & Reports
- [ ] **T13: Cash Shifts, Close & Paid Expenses UI (S70–S79)** — Create `apps/munshi_windows/lib/features/shifts/` over existing shift/close/expense tables (including E-03 separate freight expense entry).
- [ ] **T14: Core Daily Reports & Statements (S80–S87)** — Create `apps/munshi_windows/lib/features/reports/` reading from existing SQLite reconciliation views.

## Last Session Notes
- **2026-12-27:** Phase A (`T01`–`T03`) and Phase B (`T04`–`T05`) complete: Single-User Owner Mode flag (`kEnableMultiUserUi = false`) and persistent Windows desktop shell (`apps/munshi_windows/lib/features/shell/desktop_shell.dart`) with top status strip, collapsible left sidebar, and main content area wired to existing screens without growing `AccessCubit` or `SqliteAccessRepository`. Paused for owner shell inspection before Phase C (`T06`).
