# Source map and consolidation notes

Prepared 27 October 2026 from the latest saved v4.0 document set. Source storage version numbers below differ from the printed specification revision v4.0; they are not contradictory. The two samples have no separate v4 title but are the matching current examples.

| Bundled source | Saved version | SHA-256 prefix |
| --- | ---: | --- |
| [01_Munshi_POS_PRD.pdf](references/01_Munshi_POS_PRD.pdf) | 3 | 2d1d569fb24b... |
| [02_Munshi_POS_TRD.pdf](references/02_Munshi_POS_TRD.pdf) | 3 | 89d570c5397f... |
| [03_Munshi_POS_App_Flow.pdf](references/03_Munshi_POS_App_Flow.pdf) | 3 | 32b5829dd5fc... |
| [04_Munshi_POS_UI_UX_Design.pdf](references/04_Munshi_POS_UI_UX_Design.pdf) | 4 | 41c519b5195b... |
| [05_Munshi_POS_Backend_Schema.pdf](references/05_Munshi_POS_Backend_Schema.pdf) | 3 | 7a9cc5d79494... |
| [06_Munshi_POS_Implementation_Plan_for_AI.pdf](references/06_Munshi_POS_Implementation_Plan_for_AI.pdf) | 3 | ec48f32ba5aa... |
| [07_Munshi_POS_Visual_Mockups.pdf](references/07_Munshi_POS_Visual_Mockups.pdf) | 6 | dec1754a6594... |
| [Munshi_Sample_Customer_Account_Statement.pdf](references/Munshi_Sample_Customer_Account_Statement.pdf) | 3 | da3bf0f1a0e2... |
| [Munshi_Sample_Detailed_Shopping_History.pdf](references/Munshi_Sample_Detailed_Shopping_History.pdf) | 3 | 95a249b631cc... |

Full identities/version/hash provenance is in [references/sources.json](references/sources.json). Source bytes are unchanged. PNG files are rendered pages of the visual PDF, not generated app screenshots. The original source PDFs have not been overwritten by this handoff.

## Canonical ownership

- SPEC.md consolidates01,03 and the approved discussion; no dependency on chat memory.
- ARCHITECTURE.md and DATA_MODEL.md consolidate02/05 and explicit engineering gates.
- DESIGN.md consolidates04/07, with actual page references and deferred-profile boundaries.
- ACCEPTANCE.md and PLAN.md consolidate06, corrected rule mappings and independent fixtures.
- DECISIONS.md separates approved policy from proposals and engineering choices.
- AGENTS.md and STATUS.md supply implementation workflow/context recovery, not extra product features.

## Conflicts normalised rather than copied

1. Generic Bank/Cash-only mockup choices are examples of a configured shop; implementation uses exact named account IDs, only enabled receiving accounts.
2. Cash sidebar becomes Money; cash flow remains a specific account/shift concern.
3. Qty/unit text in older explanatory prose is displayed in separate fields/columns. Product pack size stays in item name where appropriate.
4. Statement Opening label becomes Previous balance; manual opening is cutover, later statements derive carry-forward.
5. S15 is return/exchange; older S45-S49 reference is erroneous. S44 supplier return, S36 expiry, S76-S79 money workspace.
6. AC-LG fixture suffixes do not imply one-to-one mapping to LG rules; ACCEPTANCE.md states actual coverage.
7. Older "open" exchange/expiry/count policies were settled: Manager returns, default expired Block with Admin override, small-group active-count locking.
8. Full Urdu layouts and non-kiryana examples are backlog; early Unicode/Urdu-name capability remains foundation. Dua Arabic content needs verification/shaping separately.
9. Document05 is a data contract, not executable DDL. Historical schema defects were reproduced in the earlier audit, not repaired by prose changes.
10. Ordinary supplier return separates current-average stock removal and agreed credit, with explicit variance; partial/negative edge cases still need executable tests.
11. Role limits are configurable reviewed setup inputs; illustrative PDF values are not blanket fixed authority.
12. Default dua OFF, cashier start at Sales and internal file/table names are recorded reversible engineering choices, not invented owner approvals.

## Retained audit status

Historical 55-table SQL compiled but allowed fractional paisa, posted-ledger/payment edits and original-date mutation during reversal; opening-only customer reconciliation failed and missing stock-cache rows escaped detection. Cross-slot IMEI duplication is deferred with that future module. Independent rounding and supplier-return arithmetic exposed additional defects. The new application must prevent these failures through direct-SQL/domain tests; this package does not claim backend repair.

## Scope of handoff verification

Package validation checks links, source hashes, 13 rendered reference images, expected statement totals, worked-day checkpoints and 7,140 bounded positive-weight allocation examples. It does not test a Flutter app, permissions, migrations, actual printers, OS crash recovery or restore. Evidence is [evidence/handoff_validation.txt](evidence/handoff_validation.txt).
