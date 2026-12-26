# Acceptance and regression tests

Expected results must come from independent fixtures, not the implementation under test. Use integer paisa/base quantities. The package validator is deliberately separate from future Dart/SQLite application tests. Passing reference math does not prove storage, permissions, UI or recovery.

## Customer/supplier ledger fixtures

| Test | Input | Expected / rule |
| --- | --- | --- |
| AC-LG-01 | Opening customer dues2,000 | Dues2,000; no sale/cash/stock/profit. LG-01 |
| AC-LG-02 | Named bill1,000, paid500 | Full charge1,000 plus receipt500; dues500, one actual money receipt. LG-02 |
| AC-LG-03 | Previous dues10,000, receipt5,000 | Dues5,000, no invoice allocation/month reset. LG-02 |
| AC-LG-04 | Dues5,000, tender6,000, actual change1,000 | Cash retained5,000, dues0, refund due0. LG-03 |
| AC-LG-05 | Dues5,000, confirmed bank receipt6,000 | Account+6,000, dues0, refund due1,000; actual refund clears once. LG-03 |
| AC-LG-06 | Order100 at100, accept95 | Stock95, charge9,500, five pending no payable. LG-05 |
| AC-LG-07 | Supplier advance2,000 then accept10,000 | Net payable8,000, no second advance subtraction. LG-06 |
| AC-LG-08 | Deliver100, accept95, dispute5 | Saleable95/payable9,500; claim5. Reminder changes no finances. Partial agreed outcome leaves residual. LG-07 |
| AC-LG-09 | Collection assigned wrong customer | Reverse/replace attribution, actual cash unchanged, audit/source retained. LG-08 |
| AC-LG-10 | Dues5,000, receipt4,500, waiver500 | Cash4,500, write-off500, dues0; no double loss. LG-09 |
| AC-LG-11 | Return1,000 against current dues600 | Dues0, refund due400; original net price/eligible COGS restored appropriately. LG-04 |
| AC-LG-12 | Three-month statement with late backdate | Pre-range previous + in-range net movements = selected-end closing; generation time/audit and original shift close preserved. LG-09/10 |

## Pilot scenarios

| Test | Required evidence |
| --- | --- |
| AC-P-01 | Separate Unit on all quantity surfaces, quantity/rate consistency, long names, both themes and historical units |
| AC-P-02 |10kg@250 +20kg@280 =>30kg/value8,100/average270; Keep/Update explicit; bill-only override doesn't change saved price |
| AC-P-03 | Fresh/expired/unknown lots; default Block; authorised setting/confirmation; no automatic expiry loss; same barcode doesn't identify batch |
| AC-P-04 | Cash-only hides bank/wallet; exact IDs for multiple same-provider accounts; receive-Off account unavailable at commit; split entries reconcile |
| AC-P-05 | No second opening inflow; paid expense once; transfer1,000+fee20 ->source-1,020,destination+1,000,expense20; close variance once |
| AC-P-06 | English UI and early Urdu name/shaping/search; dua same row/settings-only/narrow hidden/off until verified; no full Urdu claim |
| AC-P-07 | Manager pilot returns/waivers/openings/claims/overrides; permitted routine cashier tasks; inclusive caps and approval replay/stale context rejected |
| AC-P-08 | Optional credit warning/Manager exception; no overdue without agreed terms; previous/end-date balance correct |
| AC-P-09 | Count lock/version/recovery, blank uncounted, loss once at cost, claim custody excluded, provisional negative-cost settlement separately dated |
| AC-P-10 | Template safe defaults, no fabricated price/stock, preserve edited draft and used units, profile switch preserves history, no training/telemetry |
| AC-P-11 | Crash/retry/idempotency, mutation/type guards, missing-cache reconciliation, migrations and actual backup restore |
| AC-P-12 | Shared/dedicated owner choice, one setup note, Expected balance label, unconfirmed transfer not receipt, unpaid expense feature absent |

## Worked day - exact checkpoints

Machine-readable sequence: [fixtures/shop_day.json](fixtures/shop_day.json). Starting rice10kg/value2,500; cash5,000; JazzCash0; customer previous4,000; supplier0. No opening profit.

| Step | Stock kg | Stock value Rs | Cash Rs | JazzCash Rs | Customer dues Rs | Supplier net Rs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Opening |10|2,500|5,000|0|4,000|0|
| Advance cash2,000 |10|2,500|3,000|0|4,000|-2,000|
| Accept15 of20kg@280 |25|6,700|3,000|0|4,000|2,200|
| Sell3kg@300; cash500 |22|5,896|3,500|0|4,400|2,200|
| Collect1,000 JazzCash |22|5,896|3,500|1,000|3,400|2,200|
| Accept remaining5kg |27|7,296|3,500|1,000|3,400|3,600|
| Return1kg from sale |28|7,564|3,500|1,000|3,100|3,600|
| Lose1kg at average |27|7,293.86|3,500|1,000|3,100|3,600|
| Paid expense100 cash |27|7,293.86|3,400|1,000|3,100|3,600|
| Owner withdraws500 |27|7,293.86|2,900|1,000|3,100|3,600|
| Transfer400 to cash |27|7,293.86|3,300|600|3,100|3,600|
| Count3,290; approved shortage10 |27|7,293.86|3,290|600|3,100|3,600|

Net sales600; net COGS536; gross profit64; stock loss270.14; paid expense100; shortage10; recorded operating result **loss316.14**. Owner drawings and supplier advance are not expenses. Next shift observes cash3,290 without adding it again.

## Statement and historical snapshot fixture

Previous4,000; four bills1,000 +1,200 +850.50 +650 =3,700.50; three receipts500 +1,000 +500 =2,000; closing5,700.50. Item data is in reference_cases.json and matching PDFs. Receipt dates5/10/15 October are account receipts, not allocations to adjacent bills. Rename product/unit/account after posting and verify original exports still reflect original snapshots.

Add returns/waivers/refunds/corrections, nonzero pre-period history, end-date boundaries, same-time events, backdates, long names and multipage bills. The single-page supplied sample does not validate pagination or refund layouts. Arithmetic must not sum both line Amount and bill Billed as revenue.

## Historical audit regressions - must be executed against the NEW database

1. Bind12.5 to a paisa field through direct SQL: reject, not SQLite REAL storage.
2. UPDATE/DELETE posted customer entry and payment directly: reject.
3. Change original business date while reversing a posted sale: reject; correction preserves original.
4. Opening-only customer account: reconciliation passes, not falsely mismatched with sales-only sources.
5. Stock movement exists but cache row is missing: reconciliation detects it; orphan cache is detected too.
6. Discount2 paisa over4 equal eligible lines =>1,1,0,0 with stable order; never1,1,1,-1. Test capacities/zero weights/partial reversals.
7. Two units costs100 and200; sell one at150 cost; return remaining for credit100: stock/value0; settlement variance loss50.
8. Equal-price exchange with different replacement COGS: actual margin change visible.
9. Duplicate requests, stale approval, refund twice, duplicate receipt and claim oversettlement fail safely.
10. Later product/unit/price change cannot rewrite posted item names/rates/costs on reprint.
11. Future IMEI module: cross-slot duplicate identifier rejected. Deferred, do not treat as pilot functionality.

## Failure, permission and device matrix

Fault-inject each write boundary for sale/payment/receipt/return/loss/transfer/correction. Before commit: no partial effect; after commit/lost response: exactly one result on retry. Crash/restart preserves durable request identity. Test concurrent submissions/stale balance preview and busy handling. Printing failure after commit leaves sale saved and retry print does not post.

Direct SQL bypass tests complement domain/UI tests; neither substitutes for the other. Approval tokens bound to exact action/value/current object version, one-use and expiry; attempt limits and last-Admin protection tested. Restore validates temporary candidate, safety copy and recovery after each interrupted swap phase.

Actual Windows: clean install, upgrade with saved data, restart recovery, keyboard scanner focus, 58/80mm prints, drawer if used, theme/scaling and Unicode names. Performance measured on declared hardware with actual history. Do not mock these and report physical qualification.

## Evidence and release interpretation

Record command, runtime versions, exit code, actual result and evidence path per test suite. Categories: reference-only / unit-domain / database / integration / UI / real-device / owner-pilot. Mark blocked/skipped separately. No fabricated test counts or retrospective approval. Financial integrity, reconciliation or restore failure blocks live pilot regardless of how polished the UI looks.
