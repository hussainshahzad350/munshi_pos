# Munshi POS — Approved Pre-Handoff Decisions

Status: **APPROVED & LOCKED** (Effective: 2026-12-27)

## Business Policies (M0 / M2 Gates)
- **E-04 (Expiry Dates & FEFO):** Track expiry at **month/year granularity** (interpreted as the last day of that month). At checkout, display a **non-blocking warning badge** for items expiring within 30 days or already expired. In Owner Mode, allow checkout to proceed with an automatic audit note instead of a secondary PIN prompt.
- **E-03 (Freight / Discount on Partial Receipts):** Record third-party freight and delivery fees separately using the existing `paid_expenses` table. Do NOT allocate freight into per-item landed cost on partial receipts.
- **E-02 (Negative-Stock Provisional Cost):** Policy approved. Implement in `packages/pos_data` after Protected Accepted Receiving (Slice 42), reconciling provisional cost automatically when positive stock arrives.
- **E-11 (Shop-Facing Repair):** Remains **disabled**.

## Operator Mode & Auth
- **Single-User Owner Mode (UI Only):** Add `const bool kEnableMultiUserUi = false;` in `apps/munshi_windows`. Hide *User Management* from navigation when `false`.
- **Backend Preserved:** Keep `008_authentication.sql`, `auth_users`, `user_management.dart`, and all append-only audit/approval triggers completely untouched. Automatically stamp the active Owner's `user_id` into all `auth_approvals` and `audit_events` writes.

## Localization & Platform Scope
- **Language:** English-first for M2–M4 (`apps/munshi_windows/lib/strings.dart`). Defer `intl`/`.arb`/Urdu RTL until after M4 UI is complete.
- **Hardware:** Defer `pos_devices`, ESC/POS printing, and scanner hardware adapters until after M3/M4 UI works with standard keyboard input.
- **Target Platform:** Windows desktop only (`apps/munshi_windows`).

## Autonomous Swarm Workflow
- One task per branch (`task/TXX-...`), PR required, checks required before merge to `main`.
- New UI modules go under `apps/munshi_windows/lib/features/<name>/` (no new code in `AccessCubit` or `SqliteAccessRepository`).
- Existing SQLite migrations `001`–`012` and triggers are immutable.

---

# Decisions and bounded uncertainties

Status legend: APPROVED = user-approved product behaviour; NORMALISED = faithful consolidation/correction of source wording; ENGINEERING = agent may resolve with tests without new business policy; PROPOSAL = not approved; BLOCKED = relevant implementation cannot be completed until resolved.

Record future decisions with ID, status, date, evidence/approver, chosen rule, alternatives rejected, affected files/tests and superseded rule. Do not invent approval dates or attribute your own choices to the owner.

## Settled - do not reopen routinely

E-17 — APPROVED, 12 November 2026. The owner selected “Allow Admins and
Managers” for saving a purchase source. The example was 10 kg of rice at
Rs2,500. Source entry records the order or invoice. Inventory and supplier
liability follow acceptance under the separate receiving rules.


R-23 — ENGINEERING, 7 November 2026: signed supplier opening uses explicit
Payable/Advance/No previous balance selection, exact amount/date/note and
Admin-reviewed per-role magnitude caps. Current Admin/Manager authority, fresh
same-user PIN and one-use full-review approval are rechecked atomically with
E-16 activity cutoff. An unaccepted source alone is not supplier activity; a
recorded zero opening or zero-cost acceptance is. Original position creates one
party entry and no cash/stock/revenue. Durable actor-bound reviews resolve saved
results rather than replay automatically; source/approval/request/audit and cap
snapshot commit together. Existing schema v12 is unchanged; the shared writer
adds only the exact supplier-opening route. See STATUS slice 40 and
`../docs/SUPPLIER_OPENING_SLICE.md`. This records implementation of approved
SPEC/E-16, not a new owner financial-policy approval.


E-16 — APPROVED, 7 November 2026: owner explicitly answered “Approve opening
before activity only” to the supplier cutoff question in this chat. Original
supplier opening is allowed only before any supplier account entry, accepted
receipt or payment. The example was Rs9,500 accepted goods and Rs2,000 payment;
adding old debt afterward risks duplicate recognition. Later fixes require a
separate reviewed correction. This permits no real-data migration/deployment
and does not grant automatic balances or bypass configured limits/approval.


R-22 — ENGINEERING, 7 November 2026: E-15 supplier creation uses stable request-
bound identities, current Admin/Manager authority and an explicit durable review.
Identity/request/audit commit atomically; restart resolves the saved result and
never automatically posts an unconfirmed draft. Creation returns identity only;
current financial position requires a ledger read. Equal names may have distinct
IDs and are never silently merged. Customer ID collision cannot convert that
party. Saved acknowledgement and unposted cancellation are distinct. No schema,
financial cap or money/stock/opening effect is added. See STATUS slice 39 and
`../docs/SUPPLIER_CREATION_SLICE.md`.

R-21 — ENGINEERING, 7 November 2026: supplier read views derive signed current
balances from recorded entries and distinguish advance/recoverable from payable.
Bounded scoped source/receipt/history pages recheck authority and ordinary source
provenance. Missing zero-cost charge evidence is rejected, not inferred from a
coalesced zero. Unaccepted quantity is labelled without inventing a claim or a
liability. Current prototype product units are labelled honestly; protected source
entry must preserve historical display snapshots before editing workflows grow.
See STATUS slice 38 and `../docs/SUPPLIERS_SLICE.md`. This grants no write authority.


E-15 — APPROVED, 7 November 2026: owner explicitly answered “Approve Admin and
Manager creation” to the supplier permission question in this chat. Active
Admins and Managers may create a supplier identity; Cashiers cannot create it.
Creation establishes no payable, advance, stock or payment. Supplier opening
balances and financial posting remain separately protected. This grants no
real-record migration/deployment or new financial cap. Implementation/evidence
is recorded in the supplier checkpoints below.


R-20 — ENGINEERING, 7 November 2026: protected non-expiry saleable stock loss
implements SPEC LOSS-01 and LG-11/LG-12 within explicit Admin-reviewed per-role
loss-cost caps. The service derives cost from the recorded quantity/total value;
no operator-entered replacement cost or selling price is used. Durable review
freezes product/units, stock quantity/value and immutable movement count, so any
intervening movement, including an ABA return to equal balances, needs a new
review. Fresh PIN approval and loss source/stock/cache/audit/request/consumption
commit atomically. Last-unit removal drains residual value; earnings recognise
the loss cost once, with no money, sale or supplier reimbursement inferred.
Existing schema v12 is unchanged. Damaged/spoiled/missing ordinary saleable goods
are supported; expiry lots, quarantine and claims remain separate work.
See STATUS slice 37 and `../docs/STOCK_LOSS_SLICE.md`. No new owner policy
approval, deployment or real-record authority is claimed.


R-19 — ENGINEERING, 7 November 2026: original-stock entry implements existing
SPEC LG-11/LG-12 Manager/Admin permission within explicit per-role Admin-reviewed
maximum cost, with no production default grant. Durable actor-bound reviews use
existing immutable security requests/events, plus canonical original-stock
sources and single-use approvals. Entire unit/quantity/cost/date/note review is
PIN-bound; financial and security revisions invalidate stale approval. Source,
stock/cache, request/audit, policy snapshot and consumption commit together.
Saved outcomes require acknowledgement; stale cancellation cannot discard one.
No schema/dependency change or new business-policy approval is claimed. Existing
nonnegative stock valuation supports an explicitly evidenced zero; blank cost
never becomes zero and E-14 positive saved selling prices are unaffected.
See STATUS slice 36 and `../docs/STOCK_OPENING_SLICE.md`.


R-18 — ENGINEERING, 7 November 2026: stock review checks union-key ledger/cache
reconciliation before showing recorded valuation. The bounded Manager/Admin
cost view follows DESIGN S30 and supplied page 17; it grants no posting authority
or financial cap. History uses business date, entered instant and immutable ID
for stable keyset paging, with fresh positions on each review and explicit
refresh. No missing-cache repair, inferred opening or physical lot is introduced.
See STATUS slice 35 and `../docs/STOCK_REVIEW_SLICE.md`. This read-side slice
prepares protected original-stock entry; it does not certify that posting UI.


R-17 — ENGINEERING, 2 November 2026: additive v12 price history starts empty;
current price is derived from immutable per-product revisions. Rate/unit and
exact conversions are preserved without rounding through base-unit price.
Actor-bound durable review includes expected revision and previous price source;
price/request/audit commit atomically. Current authority/product/revision checks
reject stale and ABA reviews; committed retries never rewind later prices.
Initial price is Not set rather than zero or inferred history. Snapshot/source
tests and exact-preservation upgrade/restore are recorded in STATUS slice 34 and
`../docs/SAVED_PRICES_SLICE.md`. This implements E-14, not new financial authority.

E-14 — APPROVED, 2 November 2026: owner answered “Approve Admin and Manager
changes” to the saved-price policy question in this chat. Active Admin/Manager
may save a positive price with an explicit unit and reason; Cashiers cannot
change saved prices. Zero/free saved prices stay disabled and bill-only overrides
remain separate. Example: rice Rs250/kg→Rs265/kg affects future bills, with
old/new/actor/reason history. No stock valuation, historical sale, financial cap,
real-data migration or deployment permission is added.

R-16 — ENGINEERING, 2 November 2026: optional immutable kiryana templates suggest
piece/weight/volume measurement only. Selection previews; applying or retaining
an edited measurement requires an explicit choice. Names/stock/price/cost/brand/
barcode/expiry/supplier/tracking data are never supplied. Product request/audit
payloads optionally retain template ID/revision, with old three-field payloads
unchanged and still readable. Templates do not edit saved products or used units.
No profile switching or new permission is added. See
`../docs/PRODUCT_TEMPLATES_SLICE.md` and STATUS slice 33.

E-13 — APPROVED, 2 November 2026: owner answered “Approve Admin and Manager
access” to the catalogue permission question in this chat. Admins/Managers may
create product categories and link unused barcodes; Cashiers are read-only.
The example adds Rice and links its scanned code to Rice premium. An already
assigned barcode must be blocked and reassignment remains unavailable. No money,
stock, valuation or real deployment/migration permission is added.

E-12 — APPROVED, 2 November 2026: owner answered “Approve Admin and Manager
creation” to the product permission question in this chat. Active Admins and
Managers may create a product identity with an explicit piece/weight/volume
measurement. Cashiers may search and sell existing products, and cannot create
them. The example adds “Rice premium” without stock, cost or selling price.
This does not grant price changes, stock openings, unit rebasing or expiry
exceptions, and does not authorize real data/deployment.

R-13 — ENGINEERING, 2 November 2026: begin catalogue integration with authenticated
read-only stable product identities and explicit base units, available to active
roles for product selection. No cost/valuation, financial balance or catalogue
mutation permission is exposed. Literal substring search is bounded and paged by
stable ID; no barcode identity or Unicode case-folding claim. No inferred seed
products, quantities, costs or prices. See `../docs/CATALOGUE_READ_SLICE.md` and
STATUS slice 30. Owner setup-usability feedback is recorded there for full-app
review; it does not waive authentication or protected financial/recovery controls.

R-14 — ENGINEERING, 2 November 2026: product creation uses one actor-scoped durable
review draft with a stable random key. Existing immutable nonfinancial request/
audit tables hold stage, save and explicit dismissal; they grant no money/stock
authority and require no schema change. Product/request/audit save atomically.
Restart exposes the unposted review or saved outcome without automatic creation.
Names are not unique identities/barcodes; no name-based stock or price defaults.
Existing used-base-unit database guard remains unchanged. See
`../docs/PRODUCT_CREATION_SLICE.md`, E-12 and STATUS slice 31.

R-15 — ENGINEERING, 2 November 2026: additive v11 catalogue tables start empty.
Initial category grouping and exact-text barcode links use durable actor-scoped
review, atomic metadata/request/audit save and current authority/product checks.
Barcodes retain leading zeroes/case and accept printable ASCII without spaces;
one code cannot map to two products. No checksum, batch, price or quantity is
inferred. Initial grouping is supported; category edits/reclassification and
barcode deletion/reassignment remain unavailable. Exact-preservation upgrade and
canonical reconciliation include the new rows; older selected restore conversion
is not enabled. See `../docs/CATALOGUE_METADATA_SLICE.md`, E-13, STATUS slice 32.

| ID | Status | Decision |
| --- | --- | --- |
| D-01 | APPROVED | Kiryana first; English-interface pilot; full Urdu later, with Unicode/localisation foundation now |
| D-02 | APPROVED | Unit separate everywhere; statement Previous balance derives before period |
| D-03 | APPROVED | Weighted-average cost per product; user keeps/updates selling price; bill-only override by default |
| D-04 | APPROVED | Expiry per identifiable lot; Block default; Admin Warn-and-allow with confirmation/audit; unknown-date Manager exception |
| D-05 | APPROVED | Paid expenses only; source-generated cash book; specific configured payment accounts; cash-only fast path |
| D-06 | APPROVED | Owner chooses shared/dedicated financial account; Expected balance is recorded activity, no forced dedicated-account requirement |
| D-07 | APPROVED | No customer advances; excess is returned change or refund obligation; supplier advances allowed |
| D-08 | APPROVED | Customer payments against running account, never forced FIFO invoice allocation; supplier charge after accepted receipt |
| D-09 | APPROVED | Claims require mutual settlement, reminders do not change finances; stock loss costs tracked separately |
| D-10 | APPROVED | Cash carry-forward, immutable close and separately approved variance; transfer fee distinct expense |
| D-11 | APPROVED | Manager approval for pilot returns/exchanges; missing-bill return has reason and explicit valuation |
| D-12 | APPROVED | Optional dashboard dua beside shop name in same row; toggle only in Appearance; compact header |
| D-13 | NORMALISED | S15 returns, S44 supplier return, S36 expiry, S76-S79 money workspace; older S45-S49 return label is erroneous |
| D-14 | NORMALISED | AC-LG numeric suffix is a fixture ID, not automatic rule mapping; use ACCEPTANCE.md |
| D-15 | NORMALISED | Later approved policy wins over older "still open" text in UI/dialog references |
| D-16 | ENGINEERING default | Dua initial OFF pending verified content; hide on narrow view. Reversible implementation default, not a claim owner selected a specific prayer |
| D-17 | ENGINEERING baseline | Deterministic largest-remainder allocation implements conserved, bounded approved totals; test caps/partial cases before use |
| D-18 | NORMALISED | Ordinary supplier return removes current average stock value; supplier credit remains separate with explicit variance; test final-unit zero residual |

## M0 work - do not ask the owner to design tables

### E-01: Exact numeric limits and rounding (ENGINEERING)

Choose supported scale/range, overflow-safe intermediates and signed rounding, unit conversion, stable allocation order, partial-return cumulative residues. Must preserve approved paisa/quantity semantics. Test capacities, zero weights, tiny values, last item, reversal and input maxima. Reject unsupported precision visibly. Ask only if a desired real shop unit/precision cannot be represented by the agreed scope.

### E-02: Negative-stock provisional cost (PROPOSAL -> BLOCKED for this exception until resolved)

Approved: warn, authorised exception, provisional cost and later separately dated settlement, immutable prior sale. Unresolved: which reference cost is used when value/quantity are exhausted or no cost exists, and how receipts settle previously oversold quantities.

Agent action: prepare fixtures for zero-cost-known, oversell2, receive1 then2 at changed costs, and return before/after settlement. Recommend a deterministic cost-source and settlement method with explicit profit impact. Seek owner approval if choosing it changes estimated/settled earnings beyond the approved general rule. Continue normal positive-stock posting independently. Do not mark negative-stock workflow or M0 gate complete with this unresolved.

### E-03: Partial receipt freight and discount (ENGINEERING plus policy question where needed)

Approved: include attributable purchase costs, accepted quantities only, deterministic conserved allocation, no duplicate ordinary expense/payable. Unresolved: third-party delivery paid now for partly accepted/missing/disputed goods, allocation basis and final responsibility for unrecovered freight.

Agent action: specify supplier versus carrier payee, actual payment source, accepted inventory allocation, residual/claim treatment and cumulative rounding. Test complete, partial, missing, rejected and subsequent settlement cases. Source-only invoice charges must not accidentally create liability. If the agreement does not establish who bears a cost, propose choices using one concrete example and ask; do not silently expense or capitalise it. Basic zero-freight receipts can proceed independently.

### E-04: Expiry date granularity/boundary (PROPOSAL -> BLOCKED for final eligibility until resolved)

Approved: expired Block default with optional confirmed override, visible unknown date. Unresolved: exact expiry-day boundary and products labelled only month/year.

Agent action: represent precision explicitly, use shop-local date, and propose full-date/month-only rules with examples. Do not invent a day or silently claim legal/food-safety validity. Ask a focused question if adopting a business eligibility boundary. Lot storage/UI can proceed. Missing dates stay Unknown under approved Manager exception.

### E-05: Corrections and exchange settlement (ENGINEERING)

Implement original allocation reversal, current-dues-first standalone return, explicit linked exchange and actual cash attribution with closed-shift audit. Test wrong customer, wrong account, duplicate, partial returns, refund twice, equal-price/different-cost exchange, waiver and backdated change. Missing-bill return cannot fabricate original cost; capture authorised reviewed valuation and provenance. Ask only for a materially new settlement outcome.

### E-06: Transfer timing and balances (ENGINEERING plus bounded policy question)

For confirmed actual completed transfer, paired legs and fee are agreed. Do not record an incoming transfer before it happened. For real partial/pending external transfers, either defer posting until complete if operationally acceptable or propose an explicit in-transit treatment; do not invent it silently. An unexpected account discrepancy must not be automatically corrected to make a screen balance. Bank overdraft products are outside pilot scope; don't infer support from a negative cache.

## Setup inputs - do not block portable development

- Actual Windows PC, printer/scanner/drawer models; device test evidence is a pilot gate.
- Chosen font and licence; real Urdu shaping test. Full Urdu UI is deferred.
- Role caps confirmed through setup. Historical illustrations: cashier discount5%, Manager15%, cashier expense2,000, Manager20,000, Manager refund10,000. They are editable reviewed defaults, not hardcoded blanket authorisation.
- Verified dua text/attribution; keep feature off until supplied/verified. No arbitrary religious quote in a shipping UI.
- Dedicated/shared account choice is owner preference at setup, not a pending compulsory question.

## Implementation decisions — 28 October 2026

- E-01 — ENGINEERING: implemented integer pc/g/ml; kg/L three decimals;
  ±1,000,000,000 base quantity and ±1,000,000,000,000 paisa per amount;
  BigInt intermediate products, signed half-up away from zero, stable bounded
  largest remainder and cumulative original-allocation return shares.
  See `../docs/M0_CONTRACTS.md` and `../packages/pos_core/lib/exact.dart`.
- E-02 — APPROVED policy, implementation pending: owner explicitly selected
  “Approve recommended policy” in this chat on 28 October 2026. Last-known cost
  supplies provisional negative-stock COGS; receipts settle oldest oversold
  quantities with separate dated cost adjustments. Example: oversell two at Rs100,
  receive one at Rs120 and another at Rs130 → Rs200 original COGS plus Rs20/Rs30
  settlements. No known cost → block until Manager enters evidenced provisional
  cost. This supersedes E-02's unresolved cost-source/settlement proposal only;
  fixtures and return/reversal implementation still required before enabling it.
- E-03 — APPROVED policy, full posting pending: owner selected “Require reviewed
  allocation” in this chat on 28 October 2026. Carrier freight paid for partly
  accepted goods must be explicitly reviewed across accepted inventory, recoverable
  claim and agreed loss, conserving actual payment. Example Rs1,000 for 100 ordered,
  80 accepted cannot silently assign the residual Rs200. Supplier and carrier
  payees remain distinct. Domain conservation validation implemented; receipt,
  custody and payment integration tests remain required.
- E-04 — PROPOSAL, not approved: focused expiry-boundary question sent in this
  chat; no response recorded at this checkpoint. See M0 contracts.
- E-05 — ENGINEERING contract: preserve original net/COGS allocations; cumulative
  returns conserve residues, linked reversal/replacement preserves dates and
  physical-money attribution. Original-linked partial return and separate refund
  posting are now implemented/tested in schema v3; broader exchange, missing-bill
  reviewed valuation, negative-stock settlement returns and bookkeeping corrections
  remain unfinished. No claim that E-05 acceptance is complete.
- E-05 — ENGINEERING, 29 October 2026: schema v5 adds the restricted equal-price,
  different-product linked exchange. Replacement charge and original-allocation
  return commit together with explicit zero settlement and no physical money;
  existing dues/refund obligations are unchanged. Own replacement COGS determines
  margin impact. Same-product/unequal-price and the other E-05 cases remain open.
  See `../docs/EXCHANGE_SLICE.md`. This is a bounded implementation of LG-04,
  not a new owner-approved settlement policy or completion of E-05.
- E-06 — ENGINEERING scope: only confirmed completed transfers may post paired
  legs; pending external transfers are deferred and never shown as received.
  Implemented in v4 with paired canonical money legs and a separately linked
  paid fee, per-leg rollback and conservation tests. No in-transit financial
  policy is assumed or approved.
- E-05 — ENGINEERING, 29 October 2026: schema v6 adds original-linked,
  full-value wrong-customer standalone collection correction. Exact opposite
  customer entries reattribute the original receipt; cash/account/shift/count
  and original dates remain unchanged. Target live dues must cover the amount;
  collections with original excess/refund obligations remain unsupported.
  Closed-shift corrections require a separate exact-effect authority callback.
  See `../docs/CORRECTIONS_SLICE.md`. This implements LG-08/AC-LG-09 within the
  stated boundary and does not resolve or enable other correction cases.
- E-05 — ENGINEERING, 29 October 2026: schema v7 implements LG-09/AC-LG-10's
  standalone approved waiver as a noncash customer reduction and a separate
  once-only loss. Live dues bound the amount; it cannot become a receipt,
  refund obligation or customer advance. An actual collection remains recorded
  if the separate waiver is denied. See `../docs/WAIVER_SLICE.md`. No new money
  policy, default role cap or production approval is inferred.

## Recovery engineering decision

R-01 — ENGINEERING, 29 October 2026: recovery format 1 uses SQLite online
snapshots, canonical schema plus file/logical SHA-256 validation, retained safety
backup and a generation-directory cutover. Intent precedes renames; commit follows
actual application reopen/reconciliation. Startup recovers before lazy Drift can
create a missing DB. Restore request IDs recover terminal outcomes and prevent
a retry from reverting later postings. Initial support is exact current schema v7;
old-version restore and initially corrupt active DB repair are not silently
approximated. Application-owned serial queue/lifetime OS lease governs database
access; production authentication/approval, retention, external-drive and power-loss
qualification remain gates. This is an agent engineering decision under
ARCHITECTURE/AC-P-11, not owner deployment approval. Source, commands and evidence:
`../docs/RECOVERY_SLICE.md`, `../packages/pos_data/lib/recovery.dart`,
`../packages/pos_data/lib/application_database.dart`.

R-02 — ENGINEERING, 29 October 2026: explicit current-schema repair has a separate
request flag bound to ID/actor/reason/backup hash. Before durable intent it aborts
without exposing an unavailable DB; after intent recovery finishes the selected
retained backup. Raw originals/absence, forensic hashes and immutable candidate
are retained; invalid originals are not called valid safety snapshots. A healthy
source or different positive schema version is refused for this path. Detached
diagnostics avoid read-only SQLite's WAL/SHM modifications to failed-startup
originals. This extends R-01's initially unsupported missing/corrupt source case;
ordinary restore policy is unchanged. Source and evidence:
`../docs/REPAIR_SLICE.md`. No role permission/default cap or live restore approval
is inferred from synthetic authority tests.

R-03 — ENGINEERING, 30 October 2026: actual Flutter resolution exposed that the
standalone sqlite3 3.8.0 pin requires a meta version incompatible with the
installed Flutter 3.44.4 SDK. Shared persistence now pins sqlite3 3.5.2 and hooks
2.0.2 without SDK overrides; Drift remains 2.35.3. Native crash workers verify
the pinned upstream DLL hash and use that version's local-artifact test hook.
Full implementation regression is required for this dependency change. The new
Windows BLoC/use-case bootstrap initially exposes authentication/account security;
shop/register/opening setup and operational Sales routing remain subsequent work.
Details and exact resolution evidence: `../docs/WINDOWS_BOOTSTRAP_SLICE.md`,
`evidence/m1_windows_dependencies.md`. No new financial permission or deployment
approval is inferred.

R-04 — ENGINEERING, 1 November 2026: additive v8→v9 shop identity upgrade must
preserve every old table/row, including code-consumption state. A source-version
marker alone is insufficient: verify preservation before intent and again before
exposing a committed generation, against the retained canonical safety snapshot.
Only proven strictly forward schema updates retain the external security fence;
ordinary restore/repair still invalidate codes under approved E-08. This avoids
introducing code revocation during a record-preserving software update. It does
not approve a new recovery permission or weaken restored-code replay protection.
Initial shop setup requires Admin and creates/selects a drawer identity with no
money opening or movement. See `../docs/SHOP_SETUP_SLICE.md` and slice 17 evidence.

## Subsequent approvals and engineering decisions

R-12 — ENGINEERING, 2 November 2026: register light/dark appearance persists as
versioned immutable preference revisions outside executable files and the active
financial generation. Flush/rename and an exclusive file lock preserve a valid
published choice; unknown/damaged/future material is retained and the UI warns
that appearance may be session-only. Login/financial work is not blocked by this
nonfinancial preference failure. Optional dua remains off. This adds no money,
stock or role policy. Evidence: `../docs/APPEARANCE_SLICE.md`, STATUS slice 29.

R-11 — ENGINEERING, 2 November 2026: before healthy restore, completed cleanup
retirement is reconciled against immutable current plan/authorization/retirement/
completion requests and full audit details. A flushed shop-identity-bound receipt
outside the replaceable database preserves that historical filesystem fact.
Restored databases receive no fabricated newer audit or users. Receipt provenance
supports backup inventory only, never renewed cleanup/restore authority; unknown,
unfinished, conflicting or tampered material blocks cutover. See
`../docs/RETIREMENT_RESTORE_SLICE.md` and STATUS slice 26. E-10 protected restore
facade remains separate; E-11 app repair stays disabled. No new business-policy
approval or live-data permission is inferred.

E-10 — APPROVED, 2 November 2026: owner answered “Approve Admin-only, fresh-PIN
restore” after the concrete example that yesterday's restore removes today's
sales from the active database. Healthy-database restore requires active Admin,
fresh PIN, exact backup review, reason and retained safety copy. Manager/Cashier
are denied. This authorizes implementation, not a real-shop restore or migration.

E-11 — APPROVED, 2 November 2026: owner answered “Keep app repair disabled for
now.” Missing/corrupt active data cannot supply trusted current users/PINs;
shop-facing repair remains disabled. Preserve technical repair tools and original
files. An old backup PIN or revoked recovery code is not current repair authority.

E-09 — APPROVED, 1 November 2026: owner answered “Approve Admin-only, fresh-PIN
cleanup” to the retention permission question in this chat. An active Admin may
apply the exact reviewed cleanup of old verified local backups after a fresh PIN
and file revalidation, preserving the reviewed newest-count and age protections.
Manager/Cashier application is denied. Automatic pruning stays off. The concrete
example used four local backups beyond newest-seven/30-day protection; those
numbers were an example, not an enabled universal policy. This approves the local
cleanup permission, not deletion of external destination copies, real-shop
deployment or real-record migration.

R-10 — ENGINEERING, 1 November 2026: retention work begins with an Admin-only
non-destructive preview, not deletion or enabled policy. Count/age inputs (initial
editor values 7/30) are hypothetical. Candidates require completed per-copy
provenance plus fresh canonical validation and must clear newest/current-schema/
pending/age/recovery protections. Unknown, corrupt or unproven material stays
protected. New external-copy proofs are written only after actual restore
verification; no historical proof is backfilled. See
`../docs/RETENTION_PREVIEW_SLICE.md` and STATUS slice 23. No retention proposal is
recorded as owner approval, no permission to delete real data is inferred, and
no financial/stock policy changes.

R-09 — ENGINEERING, 1 November 2026: destination copies require an explicit Admin
review of an existing absolute folder and a shop-bound random identity marker.
The app never recreates missing media or overwrites an invalid marker. Jobs run
at first due check and 24 hours after verified completion while the app is open;
caught failures retry after one minute. Durable pending keys survive interruption.
Copies are staged, checksum/canonical-validated and actually restored in isolation
before/after publication. No retained copy is pruned and no live restore authority
is added. A path or drive letter is not physical-disk qualification. Source and
limits: `../docs/EXTERNAL_BACKUPS_SLICE.md`, STATUS slice 22. This records engineering
behavior, not owner approval of a real destination, deployment or new money policy.

R-08 — ENGINEERING, 1 November 2026: automatic local backup configuration is
explicitly reviewed by Admin, disabled until saved, and supports 15/30/60/240
minute intervals. App-owned checks run at startup/every 30 seconds while open,
including locked state, without storing or refreshing a session. Durable pending
keys resume interrupted jobs; downtime yields one catch-up, caught errors retry
after one minute, and no retained snapshot is pruned. Execution is bounded to the
latest immutable review and pauses when its Admin authority or restore fence is
no longer valid. No Windows background service or live restore capability is
enabled. See `../docs/BACKUP_SCHEDULE_SLICE.md` and STATUS slice 21. These are
engineering defaults/contracts, not a claim that the owner approved an enabled
schedule or a new financial/recovery policy.

R-07 — ENGINEERING, 1 November 2026: manual local backup success requires an
actual isolated application restore and canonical verification, followed by
revalidation of the retained source. Operational request records live outside
the canonical two-file snapshot folder; retry reuses the original published
snapshot. Rechecked file validity controls last-success visibility. No snapshot
is pruned, no live restore authority is granted, and same-PC verification is
not separate-drive/power-loss qualification. See `../docs/LOCAL_BACKUPS_SLICE.md`
and STATUS slice 20. This adds no financial or recovery policy approval.

R-06 — ENGINEERING, 1 November 2026: Admin user-role/status edits carry the full
reviewed before/after state, a reason, security revision and stable request key.
The request/audit and existing authentication mutation commit together. Retry of
the original committed command acknowledges its saved result without reapplying
it after later changes. Security revision prevents stale reviews, including a
role changed away and back. This implements approved Admin configuration powers;
it grants no financial caps and adds no recovery permission. See
`../docs/USER_MANAGEMENT_SLICE.md` and STATUS slice 19.

R-05 — ENGINEERING, 1 November 2026: original account setup stages a durable,
nonsecret command before fresh approval. Restart resolves the committed request
before considering a new submission; unposted commands require fresh approval.
Only explicit, reasoned cancellation may discard an unposted intent, with the
database cancellation recorded before file archival. Saved openings cannot be
cancelled. This enforces approved idempotency/history requirements; it adds no
new financial permission. First-run Admin setup is bounded to explicitly reviewed
nonnegative amounts; broader Manager setup/account-edit workflows remain open.
See `../docs/ACCOUNT_SETUP_SLICE.md` and STATUS slice 18.

E-08 — APPROVED, 29 October 2026: owner explicitly answered “Revoke codes after
restore or repair” to the follow-up in this chat. A backup from before a recovery
code use must not resurrect that code as unused. App-managed restore/repair
invalidates pre-existing recovery codes; a signed-in Admin issues a fresh offline
code afterward. Owner was told the old code cannot rescue a forgotten PIN after
that restore. This is a recovery permission policy, not deployment approval.

E-07 — APPROVED, 29 October 2026: owner explicitly answered “Approve offline
one-time recovery code” to the focused question in this chat. Generate an offline
one-time recovery code at initial Admin setup. Using it resets that Admin's PIN,
revokes sessions and approvals and creates an audit entry. This is not a generic
support/backdoor reset or a grant to Cashier/Manager. Implementation and tests
are recorded in `../docs/AUTHENTICATION_SLICE.md`; approval does not constitute
live deployment or real-record access.

## Decision log template

```text
ID:
Status:
Date / evidence / approver (if applicable):
Trigger/example:
Chosen behaviour:
Alternatives and tradeoff:
Affected specification sections:
Affected acceptance IDs:
Implementation/evidence links:
Supersedes:
```
