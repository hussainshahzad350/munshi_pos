# Stock review — bounded M2 slice 35

The Windows product list now opens an authenticated Admin/Manager stock review.
This is the read side needed before original stock-opening entry. It does not
expose the prototype posting callback, configure financial caps or create an
opening. Cashiers cannot read inventory valuation through this service.
DESIGN S30 / supplied mockup page 17 reserve cost/value for Manager/Admin.

`packages/pos_data/lib/stock_review.dart` reads product identity, both saleable
and quarantine positions and retained movement sources in one authenticated
transaction. It checks the union-key `stock_reconciliation` view before using
the cache. Missing, orphan and mismatched cache rows fail; there is no silent
repair or zero substitution for inconsistent stock. A product with neither
movement nor cache is genuinely empty. No movement means no original opening
has yet been recorded; it is not permission to post one.

History pages are bounded to 50 rows (maximum 100), ordered descending by business
date, entered instant and immutable movement ID. The cursor must belong to the
same product. Each page is a fresh consistent review, not a frozen multi-page
statement: newer/backdated postings can change current balances. Refresh returns
to the latest page. Business dates, source document IDs and actor IDs are shown.
Entered instants remain in the returned model; the check time is labelled UTC.

All quantities use exact base units with a dedicated Unit column. Values are
recorded total cost, not selling price or rounded average cost. Whole rupees omit
`.00`. No physical lot identity, expiry eligibility, pending claim stock or
negative-stock valuation is invented. The ordinary two-bucket model is not full
M2 completion. Large-history query performance and source drill-down remain open.

The repository keeps bearer sessions private and acquires the serial database
lease. Cubit busy/error/background state retains the view; lock clears it.
Read authority is rechecked for every page, independently of hidden UI actions.

Tests use synthetic actual SQLite openings and losses to verify recorded cost,
movement quantities, paging, authority, inconsistent cache rejection, unchanged
financial rows and restart. The existing prototype writer is fixture preparation,
not a claim of a newly protected stock-opening posting service. No new atomic
posting or duplicate-submit protection is claimed by these read-only tests.
Flutter widget doubles/renders are presentation checks; the additional real
Windows repository test exercises private-session lock/restart and empty stock.

References: SPEC STOCK-01/STOCK-02, UNIT-01, MONEY-01, LG-11/LG-12;
DATA_MODEL stock movements/balances and union-key reconciliation;
ARCHITECTURE use-case/serial ownership; DESIGN S30/page 17; partial AC-P-01/02/07/11.
Native interactive scaling, scanner/printer/drawer, physical-drive/power-loss and
pilot/release gates remain unqualified. No real-shop data is used.
