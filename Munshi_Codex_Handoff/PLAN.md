# Build plan and exit gates

Do not implement the entire UI first. Develop tested vertical slices. Routine progression is autonomous once entry/exit criteria pass; update STATUS.md and evidence rather than asking "continue?". A blocked domain rule blocks only dependent work, but its milestone cannot be declared complete.

## M0 - Engineering and schema foundation

Entry: user instructs implementation; inspect actual environment/repository. Read every canonical file.

Deliver:
- Environment/toolchain report and verified dependency choices; retain Flutter Windows/SQLite direction.
- Approved business rule -> domain command -> schema constraint -> acceptance test mapping.
- Resolve E-01/E-05 engineering contracts; prepare evidence/choices for E-02/E-03/E-04/E-06. Ask only business-policy questions, not coding preferences.
- One executable versioned schema, indexes, direct-SQL integrity tests and reconciliation queries. No historical defective DDL reuse.
- Real domain fixture tests using the JSON expected outputs, including shop-day checkpoints and allocation boundaries.
- Transaction/idempotency/approval interfaces, fault-injection strategy, migration/restore design.

Exit: fresh schema builds; direct SQL rejects fractional money and posted history/date mutation; opening and missing-cache reconcile cases work; financial fixture contracts are explicit. Any unresolved M0 question is shown as blocked. Portable positive-stock prototype work may proceed independently but does not waive M0.

Human checkpoint: only concrete unresolved business policies. No live data access.

## M1 - Application foundation and recovery

Dependencies: relevant M0 contracts/schema.

Deliver Windows-capable project, core/data/UI separation, exact numeric types, themes, strings, settings, login/roles/one-use approval, one writer, request recovery, source numbering/audit, migrations and consistent backup/restore. First-run shop/register and original account opening setup. Keep data outside installation binaries.

Exit: unit/repository tests, crash-before/after-commit/retry, approval replay, authentication and restore interruption tests pass. Database persists after restart/update. Windows build runs where environment permits; otherwise explicitly blocked native gate. No dummy success for unavailable hardware.

## M2 - Catalogue, stock and purchasing

Dependencies: M1 posting and selected M0 valuation/expiry contracts.

Deliver products/categories/units/barcodes/templates, exact conversions, opening stock with costs, stock ledger/cache, small-group count locking, stock loss, selected expiry lots/unknown-date exception, purchase source -> accepted receipt -> pending/disputed claim, supplier signed accounts/advances and agreed claim resolutions. Price Keep/Update suggestion.

Exit: quantity/value conservation, partial receipts, supplier advance offset once, expiry and claim invariants, count recovery, loss cost, negative-stock exception settlement if enabled, last-unit supplier return and snapshots all tested. UI and domain permissions match. Unimplemented unresolved exceptions are not marked complete.

## M3 - Sales, customers and settlements

Dependencies: M2 inventory/lot and M1 money transaction foundation.

Deliver fast search/scan/cart, explicit Unit, one-bill price override vs saved-price update, discounts/rounding, held carts, configured named tender buttons/cash-only/split/udhaar, full customer charge+receipt, account collections, previous balances, refunds, returns/exchanges and audited correction/write-off/backdates.

Exit: AC-LG cases and relevant AC-P cases pass in application/domain tests; double submit and printer failure do not duplicate; physical lot selection/expiry policy survives checkout; limit warning/Manager exception correct; receipts retain history. Test cashier and owner roles separately.

## M4 - Money operations, reports and UI completion

Dependencies: M3 accounting events.

Deliver Accounts/Transactions/Expenses/Shifts, account receiving toggle, owner funding/drawings, transfers/fees, paid expenses, carry-forward counts/closing variance, per-account reconciliation, date-filtered reports/issued statements, import and configured backups. Quiet dashboard plus optional same-row dua preference; shipped dua remains off until verified content exists.

Exit: full shop-day fixture matches application postings/reports; opening not double-counted; checkout receipts not duplicated; account statements agree with shopping details; all quantity surfaces have Unit; PDFs paginate and wrap; light/dark and scaling/keyboard checks recorded. Owner outside spending never causes silent balance adjustment.

## M5 - Release candidate and real-device qualification

Dependencies: M0-M4 complete and no unresolved financial integrity failure.

Deliver Windows release build/installer, clean install/upgrade/restart/restore test, real scanner/printer/drawer checks, Urdu-name rendering and printing if required, realistic catalogue/history performance measurements and failure recovery. Verify external backup restores, not merely exists.

Exit: all automatic tests pass; required real-device checks evidenced; no critical/high financial-integrity defects; rollback/cutover checklist and known limitations are reviewable. Label untested components honestly.

Human checkpoint: owner reviews the real PC/printer workflow and confirmed setup policies/limits, not every code change.

## M6 - Controlled real-shop pilot

Dependencies: explicit owner approval of release candidate and real-data cutover.

Before live use: backup old records, confirm shop/account/customer/supplier/stock openings and cutoff date, identify rollback procedure, train operator on physical batches and reconciliation. No fabricated historical items.

Pilot: daily cash/account/stock reconciliation, rush-hour observations, returns/claims and backup restore drill, collect focused usability defects. Record sign-off and unresolved issues. Expand business profiles only after real evidence, not because mockups are done.

Exit: owner accepts core flows and reconciled balances; deployment sign-off is recorded. No claim of unattended production certification.

## Required checkpoint format

For each milestone in STATUS.md include: status, code paths, source rule/acceptance IDs, exact commands and results, evidence filenames, unresolved questions, actual environment limitations and next action. A passing package validator is baseline evidence only, never application completion.
