# Project Guardrails — Munshi POS

Repository-specific safety rules, protected paths, and manual approval gates for all agents operating in `munshi_pos`. Every agent MUST read this file alongside `PROJECT_CONTEXT.md` before planning or modifying files.

## PROTECTED_PATHS

Agents MUST NOT modify, delete, rename, or overwrite files matching these paths unless the user explicitly approves the exact path and scope in the current request:

### 1. Core Financial & Domain Arithmetic
- `packages/pos_core/lib/**` (`exact.dart`, `settlement.dart`, `posting.dart`, `saved_price.dart`, `product_templates.dart`)
  - *Why:* Governs exact integer-paisa math, largest-remainder allocation, rounding, unit conversions, and posting contracts.

### 2. Authentication, Credentials, Recovery & Authority
- `packages/pos_data/lib/credentials.dart` (Argon2id parameters, PIN rules, recovery code format)
- `packages/pos_data/lib/authentication.dart` (PIN verification, throttling, session locking, one-use approvals)
- `packages/pos_data/lib/admin_recovery.dart` (offline Admin recovery and code invalidation)
- `packages/pos_data/lib/user_management.dart` (role/status changes, last-Admin protection)
- `packages/pos_data/lib/security_generation.dart` (security epoch/revision fencing)

### 3. Database Engine, Migrations, Backup & Restore Cutover
- `packages/pos_data/sql/**` (`001_foundation.sql` through `012_saved_prices.sql`)
- `apps/munshi_windows/assets/sql/**` (bundled copy of canonical SQL migrations)
- `packages/pos_data/lib/database.dart` (`PRAGMA` setup, version enforcement)
- `packages/pos_data/lib/application_database.dart` (serial database owner and startup recovery)
- `packages/pos_data/lib/schema_upgrade.dart` (safety-backed version upgrades)
- `packages/pos_data/lib/recovery.dart`
- `packages/pos_data/lib/protected_restore.dart`
- `packages/pos_data/lib/local_backups.dart`
- `packages/pos_data/lib/external_backups.dart`
- `packages/pos_data/lib/backup_schedule.dart`
- `packages/pos_data/lib/retention_cleanup.dart`
- `packages/pos_data/lib/cleanup_cutover.dart`

### 4. Lockfiles & Pinned Dependency Manifests
- `packages/pos_data/pubspec.lock`
- `apps/munshi_windows/pubspec.lock`
- `packages/pos_core/pubspec.yaml`
- `packages/pos_data/pubspec.yaml`
- `apps/munshi_windows/pubspec.yaml`
  - *Why:* Offline crash workers rely on pinned dependency versions (`drift 2.35.3`, `sqlite3 3.5.2`, `cryptography 2.9.0`, etc.).

### 5. Native Windows Runner & Build/Release Configuration
- `apps/munshi_windows/windows/**` (`CMakeLists.txt`, C++ runner, manifests, generated plugin files)
- `apps/munshi_windows/.metadata`
- `apps/munshi_windows/lib/main.dart` (production `--data-home` guard, restore authority denial, crash-safe error boundary)

### 6. Golden Snapshot Masters & Canonical Evidence
- `apps/munshi_windows/test/goldens/**` (65 PNG golden masters)
- `Munshi_Codex_Handoff/evidence/**` (immutable recorded verification logs — never fabricate or alter historical logs)
- `Munshi_Codex_Handoff/SPEC.md`
- `Munshi_Codex_Handoff/DECISIONS.md`
- `Munshi_Codex_Handoff/DATA_MODEL.md`
- `Munshi_Codex_Handoff/ACCEPTANCE.md`
- `Munshi_Codex_Handoff/references/**`

---

## Hard Coding Rules

1. **No Floating-Point Business Math:** All monetary values use exact integer paisa (`int`/`BigInt`); all stock quantities use exact supported integer base units (`g`, `ml`, `pc`). Never use `double` for money, rates, taxes, discounts, COGS, or stock balances.
2. **Strict Layer Separation:** Flutter widgets (`apps/munshi_windows/lib/*_view.dart`, `app.dart`) must never perform ledger/stock/COGS calculations, mutate SQLite directly, or bypass `AccessCubit` / `AccessRepository`.
3. **Append-Only Financial History:** Never mutate or delete posted sales, stock movements, money events, customer/supplier entries, or audit records. Corrections must append linked reversal/replacement rows.
4. **Atomic & Idempotent Posting:** Every logical posting commits all financial, stock, audit, approval-consumption, and request-result rows in one transaction with a pre-created durable request ID. Commit happens before UI confirmation or device I/O.
5. **Revalidate Inside Transactions:** Authority, role caps, fresh single-use PIN approvals, receive-enabled flags, and live balances must be rechecked inside the write transaction—never trust stale UI previews.
6. **No Plaintext Secrets or Path Leaks:** Never log, persist, or render plaintext PINs, recovery codes, stack traces, or host filesystem paths in UI error screens (`main.dart` error boundary rule).
7. **Externalized UI Strings & Design System:** All UI copy belongs in `apps/munshi_windows/lib/strings.dart` (English pilot, Urdu/RTL-ready). Follow `Munshi_Codex_Handoff/DESIGN.md` semantic theme tokens (`munshiTheme`); no decorative KPI cards, gradients, or hardcoded color literals that break light/dark themes.
8. **Static Analysis Compliance:** Maintain zero warnings/errors under `dart analyze` and `flutter analyze --no-pub`, respecting `strict-casts: true`, `strict-inference: true`, `avoid_print`, and `use_build_context_synchronously`.
9. **SQL Asset Synchronization:** Never edit `apps/munshi_windows/assets/sql/` directly. Approved changes happen in `packages/pos_data/sql/` and are synced via `tools/sync_app_sql.ps1`.
10. **Honest Test & Hygiene Discipline:**
    - Never weaken assertions, skip failing tests silently, or run `--update-goldens` without explicit approval.
    - Never claim specification checks (`validate_handoff.py`) or widget mocks are backend/SQLite or native Windows hardware tests.
    - Note existing repo hygiene item: `apps/munshi_windows/test/failures/` currently contains 136 tracked golden-diff PNGs; do not add new failure PNGs and do not bulk-delete them unless tasked specifically with repo hygiene.
    - Use synthetic/demo data only. Never add cloud sync, telemetry, bank APIs, or non-kiryana modules.

---

## Manual Approval Gates

STOP and request explicit user approval before performing any of the following:

1. **Any edit to a `PROTECTED_PATHS` file** (including schema migrations, auth/PIN/crypto code, core math, lockfiles, Windows runner, or canonical handoff specs).
2. **Business policy or financial semantics changes** (anything affecting money owed, stock/cost recognition, role caps, override authority, or open decisions such as expiry `E-04`).
3. **Regenerating golden snapshot masters** (`flutter test --update-goldens`) or modifying existing golden PNGs.
4. **Adding, upgrading, or removing dependencies** or regenerating `pubspec.lock`.
5. **Git history or remote mutations:** pushing branches, force-pushing, merging into `main`, tagging releases, or deleting branches.
6. **Live deployment, installer publishing, or real-data migration:** building release installers for distribution, touching real shop databases, enabling shop-facing repair (`E-11` keeps it disabled), or certifying physical hardware/pilot readiness.
