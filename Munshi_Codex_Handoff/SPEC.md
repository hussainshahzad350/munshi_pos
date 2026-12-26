# Munshi product specification

Canonical approved business baseline / 27 October 2026. Rule IDs here are stable. Cross-cutting policy changes must update tests and relevant companion files.

## SCOPE-01 - First pilot

Offline Windows desktop, Flutter/Dart, SQLite; one shop, one PC/register, one open shift. Fast keyboard/scanner billing; pieces, weight and volume; stock/purchases, selected expiry lots, customer/supplier accounts, money accounts, paid expenses, returns/exchanges, core reports, backup/restore and import. English interface first, usable by the actual shopkeeper.

Defer mobile IMEI/warranty, general-store variants/tiers, medical workflows, hardware-specific sales features, branches, sync, Android, paid catalogues, automatic learning/telemetry, full Urdu menus/RTL screen set/translated templates, unpaid expenses, automatic bank verification, advanced account closure and personal-finance modules. Preserve extensible identities/capabilities without building these workflows.

## PRODUCT-01 - Shared item model

Category groups products. Business profile supplies defaults. Template suggests reusable item settings. Saved product owns confirmed measurement/unit, tracking and future variant capabilities. Templates do not create stock or invent brand, cost, price, barcode, expiry or supplier balances. Do not overwrite an edited draft without review. Switching profiles cannot erase history or disable tracking needed by existing stock. Used units cannot be silently re-based.

Different rice grades/varieties are different products even in one category. Mix and average costs only within the same product. Sealed bags may be sold as pieces; the pack size remains part of the product identity. A template saying "rice" must not force every rice SKU to be loose weight.

## UNIT-01 - Measurement and display

Every item quantity gets a dedicated Unit column or labelled field, including selling, receiving, stock, counts, movement history, losses, receipts and PDFs. Multiple quantity columns in one row may share a clearly labelled Unit only if all use that same unit. If units differ, show separate unit fields or explicit conversions.

Quantity and rate refer to the displayed unit: `0.5 | kg | 265 | 132.50`. `Oil 1 L | 2 | pc | 350 | 700`: product size is not the sale quantity. Use consistent `pc`, `kg`, `g`, `L`, `ml`. Pack conversion is explicit, e.g. 1 bag = 25 kg. No unit suffix hidden inside a numeric cell. Keep extra supported quantity precision; do not apply money rounding to quantity.

Store exact integer base units (g/ml/pieces for the approved supported scale). Unsupported precision/conversion is rejected, never silently truncated. Additional scales require a recorded engineering contract.

## MONEY-01 - Exact values and rounding

Store currency as integer paisa. Whole amounts display without .00; nonzero paisa display two digits: 1,250; 1,250.50; 1,250.51. Currency context in header/totals rather than every cell. Digit grouping is configurable; never group identifiers.

Use exact intermediates and half-up line rounding. Explicit optional whole-rupee checkout rounding is a separate visible adjustment. Discounts support fixed/percentage values within role caps and are allocated so shares conserve the exact total, stay nonnegative and cannot exceed eligible line value. Use deterministic tie-breaking. Tax is off by default; do not invent statutory compliance or enable a jurisdiction-specific tax regime without a confirmed requirement.

## STOCK-01 - Cost and price

Ordinary goods use per-product weighted-average inventory value and exact quantities. Keep individual receipts and their costs. Stock quantity and total value are authoritative; average is derived. Last-unit removal drains remaining value. Zero quantity must have zero value. Historical sale COGS and prices remain snapshots.

10 kg at 250 plus 20 kg at 280 = 30 kg, value 8,100, average 270/kg. Accepted receipt may suggest a new selling price; user explicitly keeps or updates it. Optional suggestion is based on a labelled markup, not confused with margin. No silent saved-price change.

Checkout manual price change defaults to this bill only. Updating saved product price is a separate authorised action. Record old/new prices, actor and reason; below-cost sale warns and follows configured permission. Held bills do not reserve stock and must revalidate changed prices/availability visibly on resume.

## STOCK-02 - Negative stock and counts

Insufficient stock warns; continuing requires an authorised exception. Flag cost/profit provisional until a dated cost-settlement adjustment resolves it; never rewrite historical bill/COGS snapshots. The exact fallback and receipt settlement rules are M0 work in DECISIONS.md. Never fabricate a physical expiry lot or bypass tracking to allow a negative sale.

Count a small product/shelf group at a time. Lock movements for that active count group during final counting/posting; preserve a recoverable draft and explicit cancel. Blank means uncounted, not zero. Post approved differences once with source/actor/reason. Missing costs and provisional values remain visible.

## EXPIRY-01 - Lots, expired sales and unknown expiry

Expiry belongs to identifiable received lots, not the entire product. Five expired milk cartons do not block ten fresh ones. Suggest earliest expiry and support shelf rotation, but allow correcting the suggested lot to match the actual goods. A shared barcode does not prove which batch was picked. Mixed loose goods cannot claim physical batch traceability after mixing.

Expired-item sales default to Block. Admin may choose Warn and allow; require explicit expired warning confirmation and audit at sale. Receiving an expiry-tracked item requires a date unless Manager authorises an unknown-date exception; show Expiry unknown, never Fresh. Date granularity/boundary rules require M0 fixtures before implementing eligibility.

Expiry alone never removes stock or records a loss. Record actual sale, approved disposal, supplier return or settlement. Keep expired stock visible until then.

## LOSS-01 - Loss and disputed stock

Record stock loss: product/lot, numeric quantity, separate Unit, reason (expired, damaged, spoiled, missing), cost preview and approval. Reduce inventory and recognise a cost-based loss once, not lost selling revenue. Customer-return condition determines saleable/quarantine destination. A supplier reimbursement is not assumed.

Unaccepted disputed goods are claim custody, not saleable inventory or automatically recognised payable/loss. Previously accepted goods retain their prior recognition state; classify their later impairment/claim outcome explicitly, without duplicate cost or liability.

## SALE-01 - Counter flow

Search/scan; choose product; edit supported quantity/unit; review price; select named customer for any udhaar; pay and save atomically, then print. Normal scan adds without a modal. Focus returns to search. Preserve inputs on validation/permission/print errors. Split tender identifies each real account. Unconfirmed electronic money cannot be posted as received; hold or explicitly finish as named-customer udhaar.

Walk-in cannot carry shared udhaar. Save idempotently with one logical request ID; repeated Enter/retry cannot duplicate sale or stock effects. Reprint reads original snapshots, has DUPLICATE marker and never reposts. Record tender/change and actual retained money separately.

## LG-01 - Customer opening and statements

At cutover an authorised user enters customer previous dues as an amount/date/note, no fabricated items or historic bills. This creates no cash, stock, revenue or profit. Avoid importing historical sales already included in the opening.

For later date-filtered statements, calculate Previous balance automatically from all effective activity before the period. List only in-period detail; closing is as of the selected end, not today's balance. Show generation/as-of timestamp; backdated entries may change a regenerated statement. Preserve issued exports when reproducibility is required. Months never reset an account.

## LG-02 - Running customer account

Post a named customer's full bill charge plus a separate account receipt. Bill 1,000, paid 500 => +1,000 and -500, dues +500; never another +500 debt entry. Checkout receipt is one canonical money source, not duplicated in standalone collections.

Later receipts reduce the total account over one, two or three months. No FIFO invoice allocations or per-bill paid/unpaid statuses. A bill may retain payment/residual-at-checkout snapshots for historical explanation, not a live settlement status. Three-month "bill" means statement, not a new sale.

## LG-03 - Excess payments and refunds

No intentional customer advances. Dues 5,000, cash tender 6,000, actual change 1,000 => retained cash/account reduction 5,000. If excess has not actually been returned, track the refund obligation rather than pretend it was change.

Verified bank/wallet receipt 6,000 against dues 5,000 => account money +6,000, receivable -5,000, refund due +1,000. Track refund due separately; do not label it spendable advance. Actual refund clears available obligation and reduces the named account once. No silent application to a later bill. Explicit linked exchange is distinct.

## LG-04 - Customer return and exchange

Prefer original sale; cumulative returned quantity cannot exceed eligible sold quantity. Use original net sale value after allocated discount, and original allocated COGS for returned stock. Good versus defective condition determines saleable/quarantine destination.

Standalone return reduces current total customer dues first; excess becomes refund due. A linked exchange records return, replacement and explicit settlement once. Equal selling prices do not imply unchanged profit when replacement COGS differs. Manager approval for pilot returns/exchanges. Missing-bill return needs reason and explicit reviewed valuation; do not guess historical cost or bypass eligibility.

## LG-05 - Supplier recognition

Saving a purchase order/source invoice creates neither payable nor stock. Confirmed accepted receipt creates owned saleable stock at recognised cost and supplier charge. Example 100 at 100, accept 95 => 9,500 charge; five missing remain pending. If 100 arrive but five are disputed, still only 95 accepted; five enter claim custody.

Delivered = accepted + disputed; missing pending delivery is distinct. Later receipt links to original source and posts only newly accepted quantity/value. Do not create another purchase source or recharge prior quantities. Partial freight/discount cost recognition is an M0 contract, not a reason to charge a full invoice.

## LG-06 - Supplier advances and returns

Supplier payments are on account, not mandatory invoice allocations. Pay advance 2,000 then accept 10,000 => signed net payable 8,000. Offset advance once through the balance. Opening supplier balance can be payable or advance without creating new cash.

For return of previously accepted goods, supplier agreed credit/refund/replacement value is separate from inventory cost removed. Use current weighted-average removal with exact last-unit exhaustion for ordinary goods, and explicit settlement variance where credit differs; preserve original links. Reference: stock remaining value150, supplier credit100 => remove150 and show variance loss50, leave zero stock/value. Implement and test partial/negative-stock cases before shipping.

## LG-07 - Claims

Claim has source recognition state, custody, disputed quantity, quoted value, reason/evidence, follow-up date and partial outcomes. Quoted value is not a confirmed payable. Resolution requires mutual agreement: replacement acceptance, uncharged return, discounted/full-cost acceptance, agreed credit/refund or explicitly approved loss treatment.

Never issue a supplier credit for goods never charged. Never charge already accepted stock again merely because replaced. Partial settlements conserve quantities and retain residual claims. Seven days is a configurable follow-up default, not a deadline that automatically changes costs, payable, stock, cash or profit. Local list reminders work on next app start; do not interrupt checkout with routine claim popups.

## LG-08 - Corrections

Posted records are not editable/deletable. Authorised reasoned reversal/replacement links to the original. Wrong-customer collection reattributes the account movement without changing actual cash. Wrong recorded amount/account corrects the bookkeeping to actual movement. Reversing a duplicate record is not a second physical refund. Distinguish financial correction from actual goods return or refund.

## LG-09 - Waivers and dates

Dues5,000, received4,500, waived500 => money4,500 and noncash approved write-off500. Never report receipt5,000. Count write-off loss once.

Store business/effective time and entered-at time, plus actual movement shift. Backdated changes affecting a closed shift need authority; preserve original closing snapshot and show subsequent corrections separately. Never mutate the original date when changing lifecycle state.

## LG-10 - Customer PDFs

Merchant identity, period, customer, generation date and quiet top summary: Previous balance, Total billed, Total paid, Closing dues. Show returns/write-offs/adjustments/refund due separately when present so the reconciliation is explicit; never hide them in Paid.

Detailed landscape A4 table: Date | Reference | Item / Details | Qty | Unit | Rate | Amount | Billed | Paid. Each item its own row/cells. Line Amount explains bill, not an extra charge; Billed contains the bill total once. Receipts are standalone dated account rows. No per-row remaining or per-bill remaining/allocation notes. Repeat column headers and source identity at page continuation. White paper in both themes. Account statement can use Date/Reference/Details/Billed/Paid with the same summary.

Sample: Previous balance4,000 + bills3,700.50 - receipts2,000 =5,700.50. Earlier items are not fabricated.

## LG-11 / LG-12 - Roles, credit and aging

Cashier handles routine sales/collections and permitted expenses. Manager/Admin handle sensitive openings, reversals, waivers, claims, returns, losses and overrides within configured limits. One owner may hold all roles. Admin controls accounts/users/policies. Protect last active Admin. No ordinary in-limit udhaar approval popup.

Optional per-customer credit limit: warn when new outstanding exceeds it; Manager exception to proceed. Optional agreed due date/collection schedule determines overdue. Without terms show age only, not automatically overdue. Credit limit is separate from aging.

Role caps are setup-configurable; historical illustrative caps are not unreviewed universal policy. Offer reviewed defaults at setup, record chosen limits, then enforce inclusive boundaries server/domain-side. PIN approval is action-bound and single-use.

## ACCOUNT-01 - Named money accounts

Money navigation has Accounts (default), Transactions, Expenses and Shifts. Admin Manage accounts adds actual shop cash/bank/wallet identities, type/provider, name, opening amount/date and Accept customer payments flag. Cash drawer exists by default. Only receive-enabled accounts appear at checkout: cash-only selects Cash automatically; hide unused options, not disabled clutter.

Every inflow/outflow identifies the exact account. Two JazzCash accounts are separate IDs/names. Each split tender specifies its account. Udhaar is a receivable, not a money account. Cash4,000 + JazzCash6,000 + Easypaisa2,000 + Bank6,000 = total18,000 across accounts; drawer cash is only4,000.

Display Expected balance and as-of time; it is opening plus recorded movements, not a verified external bank balance. Owner decides dedicated/shared account use. One setup note recommends dedicated shop accounts or recording personal additions/withdrawals. No forced separate-account requirement or repeated nagging. Actual electronic receipt needs independent manual confirmation; reference text is not proof.

Receiving Off hides checkout choice while retaining settlement/refund/transfer/reconciliation and history. Used accounts cannot be deleted or have balance erased. Advanced closure is deferred.

## CASH-01 - Generated book, paid expenses and owner money

Transactions are generated from controlled source actions, not directly editable cash-book rows. Add expense posts a paid expense and one linked outflow atomically: date/category/amount/paid-from account/description, optional receipt. Start categories Rent, Electricity, Salaries, Repairs, Cleaning, Shop transport, Other; Other needs description. Unpaid expenses/accruals are deferred.

Customer collection is not another sale; supplier payment is not another expense; owner funding/drawings are not sales/operating expenses. Purchase-attributable freight belongs in stock cost, not duplicated as ordinary expense. Transfer names distinct source/destination accounts; paired legs conserve amount. Fee is a separate linked expense. Do not assert instant receipt for a real-world pending transfer; timing semantics belong in M0.

## CASH-02 - Opening, closing and reconciliation

Account opening is a one-time cutover source. Shift opening count observes carried cash; it is not another inflow. Overnight removals/additions need real withdrawal/deposit/transfer entries. One open shift/register; cash movement requires an open shift. Other account movements still have actor/time/source and must be reflected in reconciliation.

Close captures expected, actual counted, difference, reason and approval. Preserve original snapshot. Approved distinct variance adjustment aligns cash once; never alter sales or hide difference as ordinary expense. Expected8,500, count8,300 => shortage200. Reconcile electronic accounts individually; investigate discrepancies and correct actual sources rather than automatically inventing balance entries.

## REPORT-01 - Recorded earnings

Net sales minus historical COGS = gross profit. Show paid operating expenses, stock losses, waivers, cash variances and settlement adjustments separately, counted once, yielding Recorded operating profit. Flag provisional/missing costs. Owner drawings, supplier payments, account openings and internal transfers are not operating expenses. This is not a statutory-accounting/tax certification or a guarantee that outside spending was recorded.

Provide date-filtered sales, earnings, inventory/movements, low/negative/expired stock, pending receipts/claims, customer/supplier statements, money-account movements, shifts and audit with source drill-down and supported export. No obligatory graphs or top-customer cards.

## OPS-01 - Backup, import and hardware

Automatic local consistent backups plus daily separate-drive copy and last-success visibility. Never promise data safe solely because a job ran. Test actual restore with integrity and reconciliation before pilot. Import maps/validates/previews and commits atomically; explicit duplicate handling, opening-stock cost required and no silent partial import. User data survives upgrade and rollback/recovery.

Keyboard-wedge scanner, actual 58/80 mm thermal printer and drawer if used must be tested on target Windows hardware. Physical printing failure leaves saved sale intact. No live data cutover without owner approval and verified opening balances.

## LANGUAGE-01 / HEADER-01

English pilot with externalised strings, Unicode names/search, direction-aware layouts and early long Urdu-name/mixed-number tests. Full Urdu interface and print translations are deferred; if the actual cashier cannot use English, revisit pilot scope before deployment. Verify font licence/shaping and Urdu printing only when required for pilot. No claim that Urdu UI is complete.

Optional static dua in the same dashboard header row beside shop name, never under it or increasing header height. Settings > Appearance > Show dua on dashboard only; no dashboard toggle. Initial OFF is a reversible implementation default. Hide when narrow, do not truncate sacred text. Verify exact wording/translation/attribution before shipping content. A labelled layout placeholder is not a shipped dua. Arabic shaping is needed if enabled even before full Urdu UI.
