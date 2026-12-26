# Data contracts and posting matrix

This is not runnable SQL. M0 must produce one coherent executable schema/migration with constraints, indexes and reconciliation tests. Names below express ownership; internal names may change with a documented mapping.

## Entity groups

| Group | Required data/invariants |
| --- | --- |
| shop/settings | Merchant identity, zone, currency PKR, theme/appearance, policies, versioned audit; verified dua content ID separate from preference |
| users/roles/approvals | Credential hashes, active roles/caps, attempts/lock; action-bound one-use approval; last Admin protection |
| registers/shifts | One open shift per register; opening count distinct from money opening; immutable expected/count/variance close |
| categories/templates/profiles | Defaults and provenance; no mutation of saved items or postings from template updates |
| products/units/barcodes | Stable IDs, supported exact conversions, unique barcode identity rules, active status, saved price, tracking mode, reorder quantity |
| price history | Old/new price, actor/reason/effective time; bill override independent of saved-price update |
| source purchases/lines | Supplier reference, ordered/invoiced quantities/rates/discount/freight evidence; no stock/payable until acceptance |
| receipts/lines/lots | Unique accepted receipt and source links, delivered/accepted/disputed/pending counts, accepted value, dates, expiry and unknown-date authority |
| stock movements/balances | Immutable qty/value by item/location/bucket/lot as relevant; cache rebuildable; zero qty/zero value; no fabricated lot |
| count sessions/losses | Recoverable draft/active lock/post/cancel; blank uncounted; approved loss quantity/unit/reason/cost |
| claims/resolutions | Origin recognition state, custody, quoted value, residual quantities, agreed outcomes, follow-up; reminder has no financial posting |
| sales/lines | Document/request identity, customer/walk-in, original name/unit/conversion/price/net discount/tax/rounding/COGS snapshots |
| tenders/receipts | Exact account ID, tender/change/retained/applied/excess, source canonical money event; no duplicate receipt event |
| customer entries | Full bill charges, receipt reductions, opening, return reduction, waiver and correction/reversal; immutable provenance |
| refund obligations | Source/payee, created/settled/residual amount, method/account links; no spendable customer advance |
| supplier entries | Signed payable/advance, accepted receipt charge, payment, agreed credit/refund and corrections |
| money accounts/openings | Stable account ID/name/type/provider, currency, receive-enabled, one cutover opening source; used accounts cannot be deleted |
| money events/legs | Actual signed integer movement, exact account, source role/ID, effective/entered-at/actor/shift, confirmation/reference; immutable |
| paid expenses | Category/description/amount/account/date/optional attachment; one canonical money source, not separate duplicate cash posting |
| transfers/owner funds | Paired transfer legs conserve amount; fee separate; owner addition/drawing not operating expense |
| reconciliation/variance | Expected/count/observed/as-of, discrepancy/reason/approval; distinct at-most-once posted adjustment; immutable close |
| requests/audit/exports | Stable idempotency key+payload hash+result, source numbering, actor audit, issued export metadata/history |

Foreign keys and uniqueness must express posting relationships, not depend solely on UI validation. Every posted document stores the historical display snapshots needed for reprint. Prices, unit names and account labels edited later must not silently rewrite an old document.

## Atomic posting matrix

| Command | Effects that commit together |
| --- | --- |
| named sale + payment | Sale/lines, full customer charge, receipt reduction, retained money per account, stock/COGS, audit/number/request result |
| walk-in sale | Sale/tenders/money/stock/COGS once, no shared customer receivable |
| later customer receipt | Actual money, account reduction up to dues, excess refund obligation when applicable, confirmation/audit |
| customer opening | Authorised customer entry only; no money/inventory/revenue |
| supplier opening | Signed authorised opening only; no new cash/stock |
| account opening | Authorised money-account starting position, distinguished from revenue/shift count |
| accepted receipt | Accepted stock/lot/value and supplier charge; optional actual payment once; residual pending/claim state |
| return/exchange | Eligible original allocations, condition stock movement, current-dues reduction/refund obligation, linked replacement and explicit settlement, no double credit |
| supplier return | Stock removal value, separately agreed supplier credit/refund/replacement and explicit variance; zero-quantity drain |
| claim settlement | Agreed accepted/liability/credit/custody/stock/loss effects with residual claim updated once; respect prior recognition |
| expense | Paid expense plus exact account outflow once |
| transfer | Equal transfer amount out/in, optional separately linked fee expense/outflow, idempotency/audit |
| owner add/withdraw | Actual account movement with owner-funding/drawing classification, not income/expense |
| stock count/loss | Approved qty/value change and source/audit; lock/version validated |
| cash close adjustment | Immutable count/expected snapshot and separately authorised variance posting at most once |
| correction | Linked reversal/replacement of incorrect records; actual money effect only when correcting actual movement, never assumed physical refund |

Revalidate actor/approval, account receive-enabled state, customer dues/refund residual, item/lot balances, return eligibility and claim residual inside the write transaction. Concurrent stale previews cannot grant authority or overspend an obligation.

## Derived balances and queries

- Customer receivable = opening + full bill charges - applied receipts - return reductions - write-offs + signed corrections. Refund obligations are separate; do not hide dues/refunds with a generic negative "advance".
- Supplier signed balance = opening + accepted charges + agreed liability adjustments - payments - agreed credits, with refund directions explicitly tested. Negative signed balance is supplier advance/recoverable amount, clearly labelled.
- Money account = original opening + immutable signed movements. Never add shift opening counts again. Sum across accounts is not drawer cash.
- Inventory cache = sum movements over every stock key, including keys absent from cache. Compare union of movement/cache keys, not a query driven only by existing balance rows.
- Statement Previous balance is before range; stable in-range events and selected-end closing. Bill Amount line rows must not be summed again as bill charges. Returns/waivers/refunds have labelled reconciliation components.
- Core earnings use immutable original COGS plus separately dated settlements; latest purchase price never rewrites historic profit. Distinguish actual money movement from revenue/expense.

## Mutation and type guards

Reject fractional paisa/base quantities, out-of-range values, invalid conversion/discount allocation and inconsistent totals. Guard posted ledger/payment/stock rows against update/delete, including date changes disguised as reversal status updates. Enforce unique source-role posting, idempotency key, reversal relationship and one-time approval consumption. Trigger design must be tested directly with SQL bypassing UI.

The exact SQLite strictness strategy and runtime support must be verified. No assumption that `INTEGER` affinity rejects12.5. Preserve valid signed reversals and provisional negative-stock semantics rather than applying simplistic positivity checks everywhere.

## Future serial data

IMEI is deferred, but a future model must enforce uniqueness across ALL identifier slots (one physical unit may have two identifiers). Separate per-column uniqueness failed previously. Do not build this module in the kiryana pilot merely to complete a historical test.

## Migration contract

Legacy unpaid-only ledger cannot coexist unchanged with full-charge-plus-receipt posting. A future migration must reconstruct from evidence or use an authorised cutover opening; never invent past purchases/items. Full-invoice supplier charges must be reconciled against accepted/pending/disputed receipts and actual payments. Old customer credits require classification, not automatic rebranding.

No runnable legacy schema is bundled or approved. Deliver fresh schema first; if real legacy data is later supplied, prepare a read-only assessment and concrete dry run before requesting live migration approval.

## Required M0 outputs

1. Executable versioned schema and constraint/index map.
2. Posting service interfaces and transaction ownership map.
3. Reconciliation SQL including missing-cache/opening cases.
4. Fresh-create/migration test runner, independent expected fixtures and failure-injection plan.
5. Approved/resolved engineering ADRs for DECISIONS.md blockers, with explicit remaining user questions.
6. Evidence that direct SQL cannot reproduce the historical mutation/type defects.

Do not label this contract "backend complete" before those outputs exist and tests run.
