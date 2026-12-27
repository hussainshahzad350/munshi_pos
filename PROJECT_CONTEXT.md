# Project Context — Munshi POS

Offline Windows desktop kiryana POS built with Dart, Flutter, BLoC/Cubit, and Drift/SQLite.
Current state: active engineering foundation (schema v12, M0/M1/M2 vertical slices in progress; **not** certified for live shop deployment).

> **Mandatory Guardrails:** Read [`.agents/PROJECT_GUARDRAILS.md`](.agents/PROJECT_GUARDRAILS.md) alongside this file before making any plan or edit. For canonical product specifications and owner decisions, see [`Munshi_Codex_Handoff/AGENTS.md`](Munshi_Codex_Handoff/AGENTS.md), [`Munshi_Codex_Handoff/SPEC.md`](Munshi_Codex_Handoff/SPEC.md), and [`Munshi_Codex_Handoff/STATUS.md`](Munshi_Codex_Handoff/STATUS.md).

## Stack

- **Language & SDK:** Dart (`>=3.12.0 <4.0.0`), Flutter Desktop (Windows primary target; portable Dart/SQLite tests also run on Linux).
- **UI & State Management:** Flutter Material 3 (`apps/munshi_windows`), `flutter_bloc` (`9.1.1`) / `bloc` (`9.2.1`) via `AccessCubit` + `AccessRepository`.
- **Persistence & Security:** Drift (`2.35.3`), native SQLite (`sqlite3: 3.5.2`, `hooks: 2.0.2`, WAL + `PRAGMA foreign_keys=ON` + `synchronous=FULL`), `crypto` (`3.0.8`), `cryptography` (`2.9.0`, Argon2id PIN hashing in isolates).
- **Tooling & Verification:** PowerShell check runners (`tools/check.ps1`, `tools/check_windows.ps1`), Python 3 (`unittest` direct SQLite schema/upgrade suites and `Munshi_Codex_Handoff/tools/validate_handoff.py`).

## Architecture

Layered local-first monorepo with strict boundary separation:

1. **`packages/pos_core/`** — Pure Dart domain primitives with zero external dependencies: integer-paisa exact arithmetic, largest-remainder allocation, unit conversions (`g`, `kg`, `ml`, `L`, `pc`), settlement rules, posting/approval interfaces, saved-price rules, and kiryana product templates.
2. **`packages/pos_data/`** — SQL-first Drift/SQLite persistence layer (`MunshiDatabase`, `ApplicationDatabase` serial owner), versioned SQL migrations (`001_foundation.sql` .. `012_saved_prices.sql`), Argon2id credential/recovery services, atomic transaction coordinators, durable idempotent request recovery, local/external backup & protected restore services, and process-crash test harnesses.
3. **`apps/munshi_windows/`** — Flutter Windows desktop shell: `munshiTheme` semantic tokens (light/dark), `AccessCubit` state orchestration, `SqliteAccessRepository`, externalized strings (`lib/strings.dart`), feature views (`*_view.dart`), bundled SQL assets (`assets/sql/`), native Windows runner (`windows/`), and widget/database/golden tests.

## Key Paths

| Path | Role |
| --- | --- |
| `packages/pos_core/lib/` | Exact integer-paisa math, allocations, settlement, posting contracts |
| `packages/pos_data/lib/` | Drift/SQLite repositories, auth/PIN/recovery, backup/restore, posting services |
| `packages/pos_data/sql/` | Canonical SQLite schema & migrations (`001`–`012`, v12) |
| `packages/pos_data/test/` | Dart SQLite/crash-worker suites & Python `unittest` schema/upgrade tests |
| `apps/munshi_windows/lib/` | Flutter UI, `app.dart`, `access_cubit.dart`, `access_repository.dart`, `strings.dart`, `*_view.dart` |
| `apps/munshi_windows/assets/sql/` | Bundled SQL migrations mirrored from `packages/pos_data/sql/` via `tools/sync_app_sql.ps1` |
| `apps/munshi_windows/test/` | Widget, database, and golden visual tests (`goldens/` = 65 masters; `failures/` = prior diff artifacts) |
| `apps/munshi_windows/windows/` | Native Windows C++/CMake runner & plugin registration |
| `tools/` | `check.ps1`, `check_windows.ps1`, `sync_app_sql.ps1` |
| `docs/` | Per-slice implementation contracts (`M0_CONTRACTS.md`, `*_SLICE.md`) |
| `Munshi_Codex_Handoff/` | Canonical specs, architecture, design, decisions, fixtures, status, and recorded evidence |
| `.agents/` | Multi-agent team kit, role definitions, and [`PROJECT_GUARDRAILS.md`](.agents/PROJECT_GUARDRAILS.md) |

## Coding Conventions

- **Exact Arithmetic Only:** Integer paisa and exact integer base quantities (`g`, `ml`, `pc`); never use binary `double`/floating-point for financial or stock calculations. Whole PKR amounts omit `.00`.
- **Clean Layer Boundaries:** Widgets never perform ledger, cost, or stock math and never talk directly to SQLite. Domain policy, authority, and live balances are always rechecked inside the write transaction.
- **Immutable History & Idempotency:** Posted ledger, stock, money, and audit rows are append-only; corrections append linked reversals/replacements. Logical postings require a durable request ID and payload fingerprint before submission.
- **UI & Localization:** Use semantic `ColorScheme` tokens in `munshiTheme` (quiet neutral surfaces, forest green primary, no decorative KPI cards/gradients). Keep all user-facing strings externalized in `apps/munshi_windows/lib/strings.dart` (English pilot, Urdu/RTL-ready foundations).
- **Static Analysis Rules:** `apps/munshi_windows/analysis_options.yaml` enforces `strict-casts: true`, `strict-inference: true`, `use_build_context_synchronously`, and `avoid_print`.
- **SQL Asset Parity:** Any approved change in `packages/pos_data/sql/` must be mirrored to `apps/munshi_windows/assets/sql/` using `tools/sync_app_sql.ps1`.
- **Synthetic Data Only:** Never use real customer/shop financial records, banking credentials, or unapproved live cutovers.

## Exact Commands

### Setup (new checkout)
```bash
# Install pinned Dart/Flutter dependencies (do not modify lockfiles without approval)
(cd packages/pos_data && dart pub get)
(cd apps/munshi_windows && flutter pub get)
```

### Lint & Type-Check (Static Analysis)
```bash
(cd packages/pos_core && dart analyze)
(cd packages/pos_data && dart analyze)
(cd apps/munshi_windows && flutter analyze --no-pub)
```

### Tests & Verification
```bash
# Pure Dart domain tests (zero external dependencies)
(cd packages/pos_core && dart test/exact_test.dart)
(cd packages/pos_core && dart test/financial_test.dart)
(cd packages/pos_core && dart test/saved_price_test.dart)
(cd packages/pos_core && dart test/product_templates_test.dart)

# Direct SQLite schema & migration regression tests (Python 3 stdlib)
python3 -m unittest discover -s packages/pos_data/test -v

# Canonical handoff fixture & arithmetic validator (reference check, not app tests)
python3 Munshi_Codex_Handoff/tools/validate_handoff.py

# Flutter widget, repository & golden tests (no golden overwrite)
(cd apps/munshi_windows && flutter test --no-pub --reporter expanded)

# Windows full recorded suites (PowerShell on Windows host)
./tools/check.ps1
./tools/check_windows.ps1
# Targeted Windows subset examples:
./tools/check.ps1 -Only @('m0_domain','m0_core_analyze','m0_data_analyze','m0_database')
./tools/check_windows.ps1 -Only @('analyze','tests')
```

> **Environment Note:** Native Windows debug builds (`flutter build windows --debug --no-pub`) and PowerShell runners require a Windows host (or `MUNSHI_DART` set). On Linux hosts, run portable Dart, Python `unittest`, and non-Windows Flutter analyze/test commands and report Windows-only gates explicitly as blocked/not run.

## PROTECTED_PATHS

Any edit to the paths below is **forbidden without explicit user approval** (see [`.agents/PROJECT_GUARDRAILS.md`](.agents/PROJECT_GUARDRAILS.md) for rationale and approval gates):

- **Core Financial Math & Contracts:** `packages/pos_core/lib/**`
- **Auth, Credentials, Approvals & Security:**
  - `packages/pos_data/lib/credentials.dart`
  - `packages/pos_data/lib/authentication.dart`
  - `packages/pos_data/lib/admin_recovery.dart`
  - `packages/pos_data/lib/user_management.dart`
  - `packages/pos_data/lib/security_generation.dart`
- **Database Owner, Migrations & Bundled SQL:**
  - `packages/pos_data/lib/database.dart`
  - `packages/pos_data/lib/application_database.dart`
  - `packages/pos_data/lib/schema_upgrade.dart`
  - `packages/pos_data/lib/recovery.dart`
  - `packages/pos_data/lib/protected_restore.dart`
  - `packages/pos_data/lib/local_backups.dart`
  - `packages/pos_data/lib/external_backups.dart`
  - `packages/pos_data/lib/backup_schedule.dart`
  - `packages/pos_data/lib/retention_cleanup.dart`
  - `packages/pos_data/lib/cleanup_cutover.dart`
  - `packages/pos_data/sql/**`
  - `apps/munshi_windows/assets/sql/**`
- **Dependency Lockfiles & Pinned Manifests:**
  - `packages/pos_data/pubspec.lock`
  - `apps/munshi_windows/pubspec.lock`
  - `packages/*/pubspec.yaml`
  - `apps/munshi_windows/pubspec.yaml`
- **Native Windows Runner & Release Configs:**
  - `apps/munshi_windows/windows/**`
  - `apps/munshi_windows/.metadata`
- **Golden Snapshot Masters:**
  - `apps/munshi_windows/test/goldens/**`
- **Canonical Specification & Evidence Records:**
  - `Munshi_Codex_Handoff/SPEC.md`
  - `Munshi_Codex_Handoff/DECISIONS.md`
  - `Munshi_Codex_Handoff/DATA_MODEL.md`
  - `Munshi_Codex_Handoff/ACCEPTANCE.md`
  - `Munshi_Codex_Handoff/references/**`
  - `Munshi_Codex_Handoff/evidence/**`
