# Supplier review — M2 slice 38

Admin/Manager supplier review reads recorded signed accounts and the ordinary
purchase/accepted-receipt sources behind them. Cashiers are denied by the data
service as well as the workspace navigation. This slice grants no supplier
creation, opening, purchase acceptance or payment authority.

`packages/pos_data/lib/suppliers.dart` derives current balance from immutable
party entries through `party_balances`. Positive is payable, negative is advance
or recoverable, and zero is balanced among recorded entries. Amount magnitude
and position are shown separately; account movements retain their signed amount.
The view is not a verified external balance or an issued period statement.
Identity creation does not imply that an original opening was reviewed.

Search treats quotes, percent and underscore literally. List pages are bounded
to 50 (maximum 100) with stable identity cursors. Account entry, purchase-source
and accepted-receipt pages use business date, entered instant and immutable ID.
Each page revalidates current access and reads a fresh transactional view. Cursor
scope is checked against its supplier/source; independent history cursors preserve
the other page. Returning from detail retains the supplier-list filter/page.
These are current paged records, not a frozen multi-page issued statement.

Source reconciliation checks ordinary supplier entry roles, canonical request
and audit provenance, accepted receipt/stock/charge equality and supplier payment
money/account-entry equality. Even a zero-cost acceptance requires the matching
charge row; coalescing a missing row to zero is insufficient. Unsupported future
adjustment/claim roles fail closed until their source mapper exists. Read paths
never repair, post or infer a balance entry. Existing schema v12 is unchanged.

Purchase source quantity and total are distinct from accepted quantity/cost.
The residual is labelled Not yet accepted; it is neither a payable nor an
automatic pending/disputed claim classification. Source detail lists individual
dated accepted receipts with exact recorded quantities, cost, actor and reference.
No supplier advance is allocated to an invoice or subtracted twice.

The existing prototype source table retains product ID rather than a historical
display snapshot. Accordingly this view labels its unit as the current product's
base unit and makes no historical-name snapshot claim. Accepted stock protects
used base units through the existing SQL guard. Protected purchasing entry must
address source display snapshots before broad source-edit workflows are enabled.

Windows uses separate quantity/unit/cost columns and whole money without `.00`.
Large tables scroll; financial calculation stays outside widgets. Private sessions
remain in the repository's serial database lease. Busy/error/background copies
retain view context; lock removes supplier data and search context.

Actual SQLite tests post a Rs2,000 supplier advance, source 100 kg at Rs100/kg,
95 kg acceptance at Rs9,500 and the remaining 5 kg acceptance at Rs500. Recorded
positions are advance Rs2,000, payable Rs7,500, then payable Rs8,000. Unaccepted
sources create no charge. Tests cover paging, literal search, scope/role changes,
inconsistent source and missing zero-charge rejection, financial tables unchanged
by reads and reopen. A Windows repository test independently uses all twelve
migrations and verifies partial acceptance and private-session restart.
Widget doubles and inspected renders are separate presentation checks.

References: SPEC LG-05/06/07, STOCK-01, UNIT-01, MONEY-01, LG-11/LG-12;
DATA_MODEL signed supplier entries and source recognition; DESIGN S60–S62;
partial AC-LG-06/07 and AC-P-01/02/07/11. Creation approval E-15 and its subsequent
implementation are separate. Financial writes, claims, supplier returns, issued
statements, realistic-history performance and device/release qualification remain
open. Synthetic data only; no real-record migration or deployment.
