# Optional kiryana measurement templates

2 November 2026. PRODUCT-01, UNIT-01; partial AC-P-01/06/10/11 coverage.
No new policy, permission, schema or dependency change. E-12 creation authority
still applies. Schema remains v11.

`pos_core/product_templates.dart` provides three immutable versioned references:
sealed item (`pc`), loose weight (`g`), loose volume (`ml`). These are measurement
suggestions rather than a seeded item catalogue. They have no brand, name, cost,
price, quantity, barcode, expiry, supplier or tracking defaults. Kiryana is the
only supplied profile; profile switching and other business types remain absent.

The optional form section starts collapsed, with Custom item selected. Choosing
a template previews its measurement and leaves the edited name/current unit
unchanged. The user explicitly uses the suggestion, keeps their own measurement,
or dismisses it. Review waits for that choice. A loose-weight reference can
therefore accompany a sealed rice bag sold in pieces. Manual measurement remains
available, and the confirmed unit is the saved product's authority. Template
selection never parses a size from a name or changes an existing product.

The core apply operation returns an immutable draft and preserves its name.
The UI retains controller text and measurement through selection, dismissal,
validation and theme changes. Lock uses the existing privacy boundary. A pending
product review freezes the confirmed name/unit and optional template ID/revision.
The final review presents both measurement and template reference.

`ProductCommand` appends a template ID/revision only when present. Historical
three-string payloads retain their exact serialization/fingerprint; new
five-string payloads include the immutable reference in actor-bound request and
audit evidence. Unsupported/incomplete references fail closed. Published template
IDs/revisions must remain readable in future releases. No existing audit or
posted rows are rewritten. Retry and restart retain the exact confirmed unit,
even when it differs from the suggestion. Changing/removing provenance on an
already reviewed request conflicts. References supply provenance, not an editing
link: templates cannot mutate saved products or rebase used units.

Actual SQLite tests retain an existing stocked piece product, verify the
unchanged stock ledger and used-unit SQL guard, and create a separate explicitly
confirmed piece product from a weight template without inferring stock, money,
categories or barcodes. Original product request tests cover older payloads;
six actual process exits now also retain template ID/revision. Real Windows
repository before/after-commit restart tests carry new provenance. UI doubles,
core suggestion checks and renders are identified separately from backend tests.
Commands and results are in STATUS slice 33.

Remaining: richer reusable settings, profile switching, tracking/expiry E-04,
saved prices/history, pack conversions and operational stock/purchasing/billing
UI. Full AC-P-10 and M2 are not complete. No financial arithmetic, installer,
physical-device or complete-app usability qualification is claimed by this slice.
