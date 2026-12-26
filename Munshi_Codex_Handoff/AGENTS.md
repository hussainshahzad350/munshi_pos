# Agent instructions - Munshi POS

## Goal and authority

Build a reliable offline Windows POS for one kiryana shop, one PC/register, first. Optimise for rush-hour billing, correct udhaar, dependable stock/expiry and understandable recorded earnings. The owner is Zohaib Khalid; the target market is Pakistan. The initial UI is English with Urdu-ready foundations.

This package prepares implementation. The starting prompt in START_HERE.md is the instruction to begin building; possession of this package alone is not live deployment approval.

Precedence within this project:
1. Current explicit user instructions and recorded subsequent approvals.
2. SPEC.md for approved business behaviour; resolved entries in DECISIONS.md can amend it with traceable evidence.
3. DATA_MODEL.md, ARCHITECTURE.md, DESIGN.md, ACCEPTANCE.md and PLAN.md in their respective domains.
4. Bundled PDFs/PNG images as historical/supporting context. They do not override canonical text.

A proposed/open decision never overrides approved policy. If two canonical requirements conflict materially, record the conflict and ask a focused question; do not quietly choose the convenient rule. Preserve unrelated existing repository work and instructions. Apply system/developer instructions above this project file.

## Required reading and context recovery

At first entry read START_HERE.md, SPEC.md, DECISIONS.md, PLAN.md and STATUS.md; then the technical/design/acceptance files before their work. At each resumed session read this file and STATUS.md, inspect current code/git changes, and read the linked files for the active milestone. Verify progress against the repository instead of trusting old status notes.

Do not require the entire PDF set in every prompt. Use SOURCE_MAP.md to retrieve detail and DESIGN.md to find visual pages. Do not assume a previous chat, Windows path, credentials or runtime is present.

## Autonomous work loop

1. Identify the earliest unblocked milestone and its entry/exit criteria.
2. Inspect the relevant code and constraints. Choose routine naming, file structure and reversible implementation details yourself; record meaningful choices.
3. Implement a small coherent slice with domain rules outside widgets.
4. Run the required tests/checks. Fix failures within scope; do not weaken assertions to make them pass.
5. Add evidence: exact command, environment, exit code/result and relevant output in `evidence/`. Mark skipped/blocked tests explicitly.
6. Update STATUS.md: completed work, affected files, checks, unresolved issues and the exact next action.
7. Continue to the next unblocked slice/milestone when exit criteria pass. Do not ask permission after every file or routine test. Do not silently skip a failed milestone.

If work spans sessions, leave a checkpoint before stopping. Commit only to an appropriate existing/approved repository workflow; do not invent remotes, push, publish or erase user changes.

## What you may decide independently

Select compatible dependency versions using current official documentation and the actual environment; pin and record them. Choose internal class/table names, indexes, accessible component implementations and test infrastructure. Use approved arithmetic and invariants to resolve purely technical details. Add regression tests for defects. Do not ask the owner to choose engineering jargon or database column names.

## When a question is necessary

Ask only when an unresolved choice changes what money is owed, what stock/cost is recognised, who can override a rule, or what the shopkeeper is allowed to do. DECISIONS.md gives bounded examples and defaults versus proposals. Prepare the concrete alternatives and a recommendation first; continue independent tasks while waiting. No answer is not approval. Record actual user approval and date; never mark your own proposal accepted on their behalf.

Missing hardware blocks hardware certification, not domain/UI work. Missing verified dua wording means keep the optional feature off with no shipped placeholder quote, not stop billing development. A non-Windows environment does not justify switching the product to a web app.

## Financial and operational non-negotiables

- Integer paisa and exact supported base quantities. No binary floating-point business arithmetic.
- Atomic, idempotent document posting. Recheck policy, authority and live balances inside the transaction.
- Posted history is immutable; corrections append linked reversal/replacement evidence.
- A single actual money movement has one canonical event. No duplicate checkout receipts in accounts or cash reports.
- Full named-customer bill charge plus separate payment; later payments belong to the running account, not invoices.
- Supplier liability follows accepted receipt, not a source invoice or unaccepted disputed goods.
- Specific money-account IDs; no destinationless "Bank" payment. Udhaar is not a money account.
- No silent stock/price changes, automatic claim loss, automatic expiry disposal or fake balance adjustments.
- No incomplete rollback, ignored reconciliation difference, hidden failing test or invented test evidence.

## Scope and risk boundaries

Do not add non-kiryana workflows, cloud sync, bank APIs, AI training, telemetry, unpaid expenses or a full Urdu UI. Do not add decorative charts/cards. Do not turn every reported issue into a new module.

Use synthetic/demo data for development. Do not access a real financial account, collect banking credentials, send messages, use real customer data or run destructive migrations without explicit applicable authorisation. Human review is required for actual device/pilot acceptance and live cutover; it is not required for reversible local development/testing.

## Completion reporting

Report outcome, what changed, actual test evidence, remaining risks and next action in plain language. Never call specification arithmetic checks "backend tests passed." Never call a compiled executable "production ready" without PLAN.md release gates. A milestone is complete only when its acceptance evidence exists. Keep docs updated with the final implementation and preserve approval provenance.
