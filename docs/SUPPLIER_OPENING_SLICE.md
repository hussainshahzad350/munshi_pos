# Original supplier balances — M2 slice 40

SPEC LG-06 permits an original payable or advance without new cash. LG-11/LG-12
requires authorised openings within configured limits. Owner E-16 resolves the
cutoff: an original opening is available only before any supplier account entry,
accepted receipt or payment. Later fixes require a separate reviewed correction.
An unaccepted purchase source is not activity because it recognises no liability.

`packages/pos_data/lib/supplier_opening.dart` owns exact input, durable review,
role limits, fresh PIN approval and atomic posting. Current Admins and Managers
may act within explicit per-role maxima reviewed by Admin. Cashiers cannot stage,
post or inspect pending opening reviews. There are no default production grants.
The maximum applies to amount magnitude in both payable and advance directions.

The operator chooses Payable, Advance / recoverable or No previous balance.
Payable/advance require a positive exact magnitude; the last choice explicitly
records zero. Blank input never becomes an opening. All choices require a valid
date and evidence note. The domain command derives the signed paisa; widgets do
not compute account arithmetic. Supplier ID/name is frozen in the reviewed input.

One actor-bound unresolved review is durable in existing immutable security
requests/audit. It never posts automatically. Review and PIN/save are separate.
PIN approval binds the full command, actor/session, financial/security revisions
and 30-second expiry. Live role, magnitude cap, unchanged supplier and E-16 activity
are checked again in the posting transaction, including intervening activity after
review. The cutoff also checks receipt/payment source records rather than assuming
a zero derived balance means no activity. A recorded zero opening is activity.

`PositiveStockWriter.supplierOpening` adds the exact `supplier_opening` document
kind and signed original party entry through the existing mandatory authority
callback. Existing writer routes and canonical payloads are unchanged. The narrow
protected facade constructs its callback; no generic writer is exposed to UI.
Approval consumption, document, party entry, financial request/audit, saved review
and cap/approval snapshot commit in one outer transaction. Canonical schema remains
v12; no migration or dependency change. Existing STRICT money, one-party-opening,
immutable-history and opening-no-money/stock guards remain authoritative.

Saved recovery checks original party, signed amount, source kind/date/note,
canonical request and consumed full-review approval. Duplicate saved commands
acknowledge the original result even after later receipts, without reapplying the
opening. Conflicting requests fail. Unposted cancellation and saved acknowledgement
are explicit; a stale cancel cannot discard an uncertain saved result. Restart
requires fresh authentication and a new approval for an unposted review.

The Windows account action supplies a position/amount/date/note form, explicit
review, fresh PIN/save and saved result. Admin limit configuration has its own
review/save. Whole money omits `.00`. Busy/error/theme state preserves the review;
lock clears it. After supplier activity the action explains why original entry
is unavailable. It does not expose an unrestricted adjustment fallback.

Actual SQLite/Argon2id tests cover payable/advance/explicit zero and a one-paisa
advance, inclusive absolute caps, invalid roles/directions/magnitudes, expiry,
stale policy/financial context, changed supplier, role revocation, rollback,
concurrent replay, lost response, immutable entries, original-only cutoff and
intervening payment. Rs2,000 opening advance plus Rs10,000 accepted goods yields
Rs8,000 payable once. Zero-cost accepted receipt and actual payment block a later
opening even without an earlier opening. Snapshot/restore preserves an unposted
review and requires fresh approval. Nine actual process exits recover one opening,
party entry, consumed approval and request with no money or stock movement.

The shared-writer change also passes the existing 115 positive-stock assertions
and all 749 actual shop-day assertions, including rollback/retry and recorded
earnings. Windows repository tests independently reopen before/after commit.
Widget doubles and inspected Flutter renders are separate presentation evidence.
An initial crash fixture's cap was too low for its explicit amount; the rejection
was retained, the fixture corrected, and all crash assertions rerun unchanged.

References: SPEC LG-06, LG-11/LG-12, MONEY-01, OPS-01; E-16; DATA_MODEL supplier
opening/atomic source contracts; ARCHITECTURE approval, one writer and recovery;
DESIGN S60–S62; partial AC-LG-07 and AC-P-05/07/11. No fabricated past purchases,
new cash, stock, supplier payment, revenue or profit is created by an opening.
Purchasing/payment UI, corrections/claims/returns, expiry E-04 and release/device
gates remain open. Synthetic records only; no real-record cutover is authorised.
