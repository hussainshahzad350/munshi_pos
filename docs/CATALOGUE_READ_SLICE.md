# Authenticated catalogue read slice

2 November 2026. PRODUCT-01, UNIT-01, DATA_MODEL products/units,
DESIGN S20–S24; partial AC-P-01, AC-P-06 and AC-P-10 coverage.

`packages/pos_data/lib/catalogue.dart` reads existing stable product identities
under current-session authentication in one Drift transaction. Any active shop
role can read names/base units needed for product selection; no cost, valuation,
owner balances or management operation is exposed. Search is literal substring
matching of name/ID, ASCII case-insensitive names and exact Unicode text.
Unicode case folding and barcode resolution are not claimed. Identity order and
exclusive cursor provide bounded pages (50 default, 100 maximum). A live catalogue
can change between pages; this is not an issued historical snapshot.

Windows repository keeps bearer credentials private. Catalogue state follows
existing busy/error/background copies and is discarded on lock. Search draft
survives theme changes; ended sessions cannot read through the data service.
The view has dedicated base-unit cells. `Oil 1 L` can remain a piece product;
loose rice uses grams. No quantity, monetary amount or derived stock is invented.

At slice 30 this was a deliberately read-only first catalogue slice. Slice 31
adds owner-approved product identity creation; see `PRODUCT_CREATION_SLICE.md`.
The following limitations describe the original slice. Empty fresh databases
have no products; no sample catalogue is silently installed. Creation, categories,
templates, saved prices, barcodes, conversion editing and inventory are unfinished.
It does not certify the full M2 or AC-P requirements, financial posting, device
performance, native 125% scaling, or future mutation permissions. No schema upgrade.

Tests include actual SQLite/Argon2id authentication, role reads, logout/runtime
rejection, pagination, Unicode, literal wildcard/injection-shaped text, and absence
of financial rows. UI doubles cover list/search/theme/lock, with light/dark renders;
these doubles are not backend financial tests. See STATUS slice 30 for commands.

Owner feedback: the running Admin setup is difficult to complete. On 2 November
the owner asked to continue development and defer the complete-app review. Keep
this as an open usability issue: simplify first-run sequencing and distinguish
required setup from advanced recovery/backup administration before pilot review.
This feedback does not waive fresh-PIN, review, permission or recovery controls.
