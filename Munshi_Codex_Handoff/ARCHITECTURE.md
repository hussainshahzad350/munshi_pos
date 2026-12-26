# Engineering architecture

## Stack and environment

Approved direction: Flutter/Dart Windows desktop, SQLite through Drift, BLoC/use-case UI boundary. Verify compatible current versions and licences from official sources at implementation, record SDK/runtime versions and pin dependencies. No versions are asserted current by this package.

Initial inspection must record OS, Flutter/Dart availability, Windows desktop support, SQLite/Drift strategy, toolchain and repository state. If Windows native build/testing is unavailable, perform portable domain/schema tests and label Windows gates blocked. Do not switch to React/web or claim printer tests passed under a mock.

Proposed separation (internal naming is changeable):
- `pos_core`: exact numeric types, units, allocations, domain policies, commands/events and use cases.
- `pos_data`: Drift/SQLite schema/migrations, repositories, transaction coordinator, backup/restore and durable request recovery.
- `pos_ui`: BLoC/state, navigation, shared components, themes/localisation and feature screens.
- `pos_devices`: printing/scanner/drawer adapters and independently testable interfaces.

Widgets never perform ledger/stock arithmetic. Domain validates permissions and rules again at commit. Repository methods do not create hidden financial side effects independently of the posting transaction.

## Transactions and idempotency

One controlled writer, one transaction for a logical posting and every related stock/account/money/audit/idempotency/number effect. Enable foreign keys on each connection; WAL and synchronous FULL; bounded busy timeout. Measure actual configuration, do not assume PRAGMA persisted across every connection.

Create stable UUID logical request key before submission and keep through retry/uncertain result. Persist payload fingerprint and committed result. Same key/same payload returns same document; same key/different payload fails. On crash after commit before response, resolve request before offering a new post. Failure before commit leaves no partial changes. Real retry tests must interrupt at write boundaries.

Commit before UI success, printing or drawer side effects. Printing failure cannot roll back a sale. Reprint uses saved snapshots and duplicate label. Keep enough durable draft/request state for recovery without storing credentials/PINs.

## Exact arithmetic

Use integer paisa and exact supported integer base quantities. Reject noninteger storage at database boundaries; declaring an SQLite column INTEGER alone was insufficient in the historical schema. Use STRICT tables where supported or proven typeof/range constraints; validate bindings too. Protect intermediates against overflow before multiplication (BigInt/rational strategies where needed) and declare supported input maxima. Test signed rounding explicitly; reversals should negate original allocated amounts, not recompute drifting rounded values.

Deterministic largest-remainder allocation: floor exact eligible shares, distribute remaining paisa by largest fractional remainder with stable line-order tie break. Validate capacity/eligibility; total discount cannot exceed eligible value. Cumulative partial allocations must conserve originals and remain bounded. The included7,140 cases only test positive-weight basic shares; domain tests must add caps, zero weights, signed corrections, overflow and partial reversals.

Track stock total value rather than repeatedly rounding average. Last-unit removal drains residual value. Return eligible original sale-cost share; do not recalculate original profit from current purchase price. Negative-stock settlement and partial freight require M0 contracts before implementation is considered complete.

## Integrity and auditing

Financial history append-only at the database/domain boundary. Narrow audited lifecycle fields cannot become a loophole to edit original dates/amounts. Stable unique source posting roles prevent duplication. Reversals/corrections retain provenance. Audit actor, approver, reason, time and relevant original/replacement values. An in-file hash chain is not protection against a user rewriting the whole DB; OS filesystem protection remains important.

Approval is bound to action, actor, object/version and effect/value, short-lived, consumed once in the transaction. PINs use salted slow hashes, attempt throttling and auto-lock; no plaintext PIN/logging. Protect last active Admin. Choose a supported security library after current official-document review; do not invent custom crypto.

## Time and historical reports

Store entered-at instant, business/effective timestamp/date, local zone and actual movement shift when applicable. Default shop zone Asia/Karachi, configurable through controlled setup. Stable order for same-time events. Avoid relying only on device calendar date for elapsed-time security controls. Store issued export metadata if preserving historical exports is required.

As-of query: pre-period events create Previous balance; selected-period events form detail; end-date closing excludes later business events. Display generation/as-of information when backdated entries can change a regenerated statement. Closed-shift snapshot remains immutable; adjustment has its own audit/source and time attribution.

## Backups and migration

Use SQLite-supported consistent snapshot, not a raw copy of a live WAL DB. Manifest/version/checksum, retention and last successful backup. Separate-drive copy is part of operational setup; don't block sales solely because removable media is absent, but expose failure honestly.

Restore: validate candidate in temporary location, integrity/schema/reconcile, safety backup, close connections, atomic/recoverable swap, verify on reopen and recover old database if failed. Fault-inject each phase. Never certify restore from file existence alone.

Migrations are versioned and fixture-tested. Preserve backup and audit. Do not run historical defective DDL as a starter. No live data source has been provided. Fresh-install schema is required; migration from any actual old shop app requires discovery of its real data model. Do not invent historical rows. Upgrade tests from Munshi's implemented prior versions become mandatory as soon as versions exist.

## Performance and deployment evidence

Provisional targets: search under100 ms at2,000 products, post under300 ms, startup under4 sec on agreed hardware. Also stress a20,000-item catalogue and realistic transaction history; report hardware/data sizes. These are measurement targets, not claims or permission to remove integrity.

Build Windows release installer only after relevant milestones. Validate clean install/update/uninstall policy, persistent user-data location, startup recovery and target printer/scanner. Do not store the live database inside a replaced installation directory. Physical-device and owner pilot acceptance remain human checkpoints. No remote telemetry, bank integration or online dependency for core shop work.
