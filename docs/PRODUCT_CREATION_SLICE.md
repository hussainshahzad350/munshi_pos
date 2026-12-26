# Product identity creation

2 November 2026. Owner E-12 permits active Admins and Managers to create
products. Cashiers retain search/sale access without creation permission.
This implements PRODUCT-01/UNIT-01 with partial AC-P-01/06/07/10/11 coverage.

`packages/pos_data/lib/product_creation.dart` owns validation and database
operations. Explicit supported measurements map pieces to `pc`, weight to `g`,
and volume to `ml`; kg/g and L/ml are exactly 1,000 base units. A sealed rice bag
can remain a piece product regardless of its name. Names are trimmed, limited
to 160 Dart characters and reject control characters. No saved price, cost,
stock, lot, barcode, brand or supplier value is guessed. Duplicate names are
allowed: stable IDs identify products; names are not invented unique barcodes.

The caller generates one random product request key before review. Immutable
`auth_requests` and `auth_events` store a nonsecret reviewed draft, scoped to its
actor. One unresolved draft per actor prevents a second ambiguous creation.
Only the current actor with current creation authority can resume it. Draft
storage is inside the selected database generation; it never automatically
replays after startup or restore. No external newer draft is replayed into an
older backup. Existing v10 schema supports these nonfinancial audit actions.

Creation authenticates again and checks the exact reviewed fingerprint inside
one transaction. Product identity, saved request and immutable audit commit
together. Same-key retries return the original identity without inserting or
editing anything, including after result acknowledgement or later products.
Different payload/actor collisions fail. Current role/session checks precede
retry acknowledgement. Removing Manager authority invalidates its live session
and blocks the reviewed save. Creation does not grant inventory/pricing powers.

Unacknowledged saved outcomes remain visible after restart. Explicit Done closes
their draft; cancelling an unposted draft closes it without deleting evidence.
A cancelled request cannot create a product. A saved product cannot be cancelled
away. If an uncertain save committed, the UI checks it before treating Cancel as
draft cancellation, and presents the saved outcome for acknowledgement instead.

The Windows product form starts without a measurement choice and separates
review from Save. Draft text/unit survive theme and validation errors; the
existing lock boundary clears the view. Successful outcomes require explicit
acknowledgement. Catalogue navigation exposes Add product only to Admin/Manager;
the data service independently enforces that permission. No financial arithmetic
runs in widgets. Backend tests use actual SQLite and production Argon2id.

Evidence covers rollback at product/request/audit/before-commit boundaries,
concurrent first save and replay, lost result, cancelled requests, another actor,
role revocation, restart, existing used-base-unit SQL protection, six actual
process exits, and real Windows repository recovery before/after commit.
The separate synthetic stock-opening fixture uses the established posting
command and must pass ledger/cache reconciliation. UI doubles and screenshots
are explicitly presentation evidence. No new financial policy or full financial
suite certification is claimed. See STATUS slice 31 for actual commands/results.

Remaining catalogue work includes categories/templates, barcodes and duplicate
barcode protection, saved price history, conversions/packs, editing/activation,
opening-stock UI and expiry-dependent tracking. This is not complete M2 or pilot
qualification. Setup-usability feedback from slice 30 remains open.
