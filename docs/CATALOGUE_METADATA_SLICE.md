# Categories and exact barcode identities

2 November 2026. PRODUCT-01, UNIT-01, DATA_MODEL catalogue identities, DESIGN
S20–S24; partial AC-P-01/06/07/10/11 coverage. Owner E-13 approves Admin/Manager
catalogue access; Cashiers can read/search, with no mutation authority.

Canonical `011_catalogue.sql` adds empty category, initial product-category and
product-barcode tables. Existing products, units, costs, documents, balances,
postings and pending product requests are preserved. No categories or barcodes
are guessed from old names. The application owner, native connection and Flutter
asset list now support v11, including canonical recovery validation. Startup uses
the existing safety-backed exact-preservation upgrade rather than mutating an
active old database in place. Selected old-schema live restore conversion stays
unsupported; app repair remains disabled.

Category names are explicit, trimmed, 1–160 characters without controls. SQLite
NOCASE prevents duplicate ASCII-case names; Unicode case-folding is not claimed.
A product can receive an initial category. Category renaming, removal and product
reclassification are unavailable in this slice. Categories never mix inventory
valuation between products. No category-based measurement default is introduced.

Barcodes are exact binary text identities: 1–128 printable ASCII characters,
without spaces/control characters. Leading zeroes and case are retained.
`000123` and `123`, or `ABC` and `abc`, are distinct. No numeric conversion,
checksum assumption, symbology inference or price/weight parsing occurs.
One barcode identifies one product, enforced by the primary key at commit;
multiple unused barcodes may identify the same product. Reassignment/deletion
is unavailable and SQL guarded. A barcode identifies neither physical batch nor
expiry eligibility. Scanner hardware is not qualified by text-entry tests.

`CatalogueMetadata` authenticates inside each transaction. A durable actor-scoped
review freezes product identity/name/base unit and the exact category/code.
Current live product data and authority are rechecked before insertion.
Metadata row, unique saved request and immutable audit commit together. Foreign
keys, audit payload/actor/request reconciliation and startup validation catch
incomplete or inconsistent state. Concurrent conflicting links yield one winner;
neither a failure nor a retry replaces the first product's barcode identity.
Same-key/payload retries acknowledge the original save. Unknown/cancelled or
conflicting requests fail. Reviews require explicit confirmation after restart;
saved outcomes remain until acknowledged. Cancellation deletes no history and
cannot undo a saved link. No money, stock, price or grant is created.

Windows provides Categories and barcodes plus per-product Manage. It shows the
exact product/base unit, existing links, action and reviewed value, with separate
Save and acknowledgement/cancellation. Cashier actions stay hidden and are denied
by the data boundary. Theme changes retain draft text; lock clears the view.
The real repository restores a saved pending result after restart. UI doubles
and screenshot checks are presentation evidence, not financial backend tests.

Tests use synthetic SQLite/production Argon2id, competing barcode links, direct
SQL mutation/duplicate guards, mismatched audit payload reconciliation, rollback
at metadata/request/audit/precommit, lost response and six abrupt process exits.
v10→v11 tests retain actual stock-opening financial rows and pending product
state; interrupted upgrade preparation preserves the old database and can retry.
Actual v11 backup/restore retains barcode identity and stock value. Exact commands
and actual results are in STATUS slice 32. No full historical financial suite,
installer, physical scanner, power-loss or physical backup-media claim is made.

Remaining: category editing/reassignment policy, template defaults, saved pricing
and history, pack conversions, broader product editing/activation, operational
stock/purchasing/billing flows and expiry E-04. Setup-usability feedback remains
open for the complete-app review. No real-shop data/deployment was authorized.
