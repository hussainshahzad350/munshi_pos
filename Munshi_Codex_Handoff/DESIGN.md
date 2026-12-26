# Design contract

Read SPEC.md for behaviour. The PNG/PDF mockups show visual direction, not an executable layout or authority to copy obsolete wording. Build reusable components, not one-off mockup replicas.

## Visual language

Quiet neutral surfaces, restrained forest green, charcoal text, straight table rows and thin dividers. No decorative cards/charts, gradients, emoji navigation, glowing borders or large shadows. Purposeful empty space, not oversized headings. Merchant owns receipt/PDF branding; optional Powered by Munshi is OFF. Munshi logo remains undecided; M is a placeholder.

| Token | Light | Dark |
| --- | --- | --- |
| workspace | #FFFFFF | #171C22 |
| chrome | #F5F7F8 | #12171D |
| input | #FFFFFF | #222A33 |
| text | #202A34 | #E8EDF2 |
| muted | #586777 | #B2BDC9 |
| outline | #D4DCE2 | #485462 |
| table header | #F1F4F6 | #202832 |
| primary | #0F5C4D | #226D5A |
| selection | #E6F2EE | #213B36 |
| warning | #875500 | #E9B65D |
| danger | #AA3434 | #F29B9B |
| link | #225F80 | #A7D9CA |

Use semantic theme tokens everywhere. Verify real contrast pairings; colour alone never communicates status. White paper outputs in either app theme.

Reference geometry, subject to responsive tests: top bar58 px; sidebar176 expanded/64 collapsed; content inset28; controls44-48 high with8 px radius; dialogs12 px radius; straight table rows44-48 high; body/table14-16; labels12-14; titles24-28; primary total30-34. Spacing4/8/12/16/24/32. Target1366x768 minimum and1920x1080, test125% scaling. PDF coordinates are not Flutter logical pixels.

## Shell and navigation

Sales, Products, Stock, Purchases, Customers, Suppliers, Money, Reports; Settings and Help lower. Role controls visibility, not just button enabled states. Backup status belongs in bottom strip. Do not duplicate headers or fill empty space with KPIs.

Sales is the operational cashier start; a quiet S05 dashboard can provide task links. Default routing by role is an implementation choice recorded in DECISIONS.md. Dashboard access may be a Home/shop-name action without forcing another sidebar item. Dua only on S05, same row beside shop name. Do not display it on billing or put its toggle in the header.

## Component rules

- One primary action per context; secondary outlined/text actions.
- Labels above fields, errors below, preserved input and focus on validation failure.
- Tabular figures; numbers right-aligned, units in narrow distinct column/field.
- Quantity/rate refer to one explicit unit. Product pack size may remain in name.
- Search and scanner routing scoped to active field/workspace; scans cannot hijack PIN/price/name inputs.
- Sticky table headers, visible keyboard selection, source drill-down. Use a detail panel/dialog; closing restores list position/filter.
- Dangerous confirmation shows exact consequences, required reason and authority; click-outside must not dismiss a money-moving dialog.
- Optional sections collapsed only when they do not hide required errors.
- Dark mode preserves workflow, drafts, filters and selections.
- English initial UI, Unicode names; all strings externalised. Future RTL mirrors directional layout, never barcodes/IDs/numeric content blindly.

## Key bindings

F1 search, F2 customer, F3 hold, F4 recall, F5 discount, F8 pay, F9 reprint; Enter confirms valid selected action, Esc returns safely, Delete removes selected cart line. Ctrl+S saves forms where indicated. Avoid shortcut collisions with text entry and scanner input. No double-Enter duplicate posting.

## Screen map

| ID | Screen/behaviour | Visual reference PDF page |
| --- | --- | --- |
| S01-S04 | First run, unlock, action approval, errors |45,47 |
| S05 | Quiet dashboard; optional same-row dua |58 |
| S10 | Flexible cart + checkout panel; separate Unit; explicit account options |7-8,57 |
| S11 | Cash/confirmed named electronic/split + udhaar; exact retained amounts |9-12 |
| S12-S14 | Held drafts, receipt/reprint, posted history |26,39 |
| S15 | Return/exchange with original eligibility, condition and settlement |27 |
| S16 | Authorised correction/cancel consequence review |specification, reuse dialog system |
| S20-S24 | Product list/form, categories/units, import preview |13-16,46 |
| S25-S26 | Variants/tiers |deferred, not pilot |
| S30-S34 | Stock, adjustment/loss, count, claims, movements |17-21,56 |
| S35 | Serial/IMEI |43, deferred |
| S36 | Expiry lots and actual physical lot selection |55 |
| S40-S43 | Purchase source/entry, accepted receipt, pending |22-25 |
| S44 | Supplier return with separate credit and stock valuation |specification, reuse source-line selection |
| S50-S53 | Customers, account history, collect payment, dues/age |28-30 |
| S60-S62 | Suppliers, signed account/advance, payment |31-32 |
| S70-S75 | Open shift, transactions, paid expenses, close, history/correction |33-35,53 |
| S76 | Money accounts, default tab |51 |
| S77 | Manage account, receive-enabled flag, opening |52 |
| S78 | Transfer with separate fee |54 |
| S79 | Per-account reconciliation |reuse quiet table/review pattern |
| S80-S87 | Core reports and audit/reconciliation |36-37 |
| S90-S97 | Shop, users, limits, policies, hardware, backup, Appearance, profiles |38,40-42,59 |

S15 is returns; do not reuse the older S45-S49 typo. S96 contains Appearance/language and dua preference. Future profile pages44/43 are visual context, not launch requirements. New screens without a mockup reuse the same components and must still pass acceptance tests; do not skip their domain flow.

## Billing and payments

Cart columns Item | Qty | Unit | Rate | Amount; maintain total/Pay visibility. At compact sizes prioritise item/quantity/unit and primary action before shrinking text. Search focus after successful sale. Small quick-weight controls may help; they must visibly set quantity, not silently change units.

Cash-only: automatically selected cash account, no Bank/Wallet buttons. Multi-account: actual named buttons (Cash drawer, JazzCash - Shop, Bank Al Habib - Shop). Overflow account selector is allowed without losing identity. Split has separate amount/account rows; udhaar is an explicit remainder for a named customer, never an account destination. Examples that show only Cash/JazzCash are that shop's configuration, not hardcoded global options.

Cash dialog shows tender, retained payment, change and resulting customer dues where applicable. Quick cash amounts replace tender. Electronic receipt requires explicit manual confirmation into the exact account. Show receipt saved before attempting print. Print failure: Retry print / Save PDF / Skip, never repost.

Price edit: bill-only by default, explicit saved-price action. Manager authority/role caps and below-cost warning. Entering money accepts at most2 decimal places and preserves in-progress decimal input; format on valid completion/blur, not every keystroke.

## Money and reporting

Accounts (default), Transactions, Expenses, Shifts. Simple table Account | Type | Expected balance | Receiving. Totals across accounts distinguished from drawer cash. Source rows open read-only details; no direct amount-edit cell. Admin-only Manage accounts; approved Transfer and Owner adds/withdraws actions. Cashier can receive to enabled accounts without necessarily viewing all owner balances.

Add paid expense: category/date/amount/account/description/optional receipt. Account labels are specific. Core reporting distinguishes net sales, COGS, gross profit, paid expenses, losses, variances and Recorded operating profit. No visual shortcut that duplicates cash or hides provisional cost.

## Print/PDF

Use exact shared formatter and historical name/unit/price/account snapshots. Thermal receipt lists every item with dedicated Qty/Unit/Rate/Amount; wrap names before shrinking to unreadable type. No "Other items" aggregation in real output. 58/80 mm physical fitting is a release test, not proven by PDF preview.

Detailed history: landscape A4 continuous nine-column table from LG-10; same merchant style, summary at top, repeat headers/source identity on continuation. No row-level remaining balance. Statement shows Previous balance even when zero. Returns/write-offs/refunds must have explicitly labelled rows/summary lines; test these beyond the supplied simple sample.

## Verification before UI completion

Test populated and empty states, long English/Urdu names, large values, zero/fractional values, keyboard-only, scanner focus, both themes,125% scaling, full cart, low/expired/unknown stock, read-only permissions and all recovery states. Capture actual rendered application evidence. Bundled mockup PNGs are not screenshots of a working app.
