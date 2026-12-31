-- Additive security & performance hardening migration (v14).
-- Adds auth_sessions immutability/delete-protection triggers and missing FK indexes.
BEGIN IMMEDIATE;

-- P1-6: Protect auth_sessions from deletion, un-revocation, and identity mutation.
CREATE TRIGGER IF NOT EXISTS auth_sessions_no_delete
 BEFORE DELETE ON auth_sessions
 BEGIN SELECT RAISE(ABORT, 'Auth session immutable'); END;

CREATE TRIGGER IF NOT EXISTS auth_sessions_no_unrevoke
 BEFORE UPDATE OF revoked ON auth_sessions
 WHEN OLD.revoked = 1 AND NEW.revoked = 0
 BEGIN SELECT RAISE(ABORT, 'Revoked auth session cannot be reactivated'); END;

CREATE TRIGGER IF NOT EXISTS auth_sessions_immutable_fields
 BEFORE UPDATE OF token_hash, user_id, credential_revision, process_id, expires_ms ON auth_sessions
 BEGIN SELECT RAISE(ABORT, 'Auth session identity immutable'); END;

-- P1-7: Missing foreign-key indexes on hot ledger, return, cash, and negative-stock tables.
CREATE INDEX IF NOT EXISTS money_events_by_account ON money_events(account_id);
CREATE INDEX IF NOT EXISTS money_events_by_shift ON money_events(shift_id);
CREATE INDEX IF NOT EXISTS audit_events_by_document ON audit_events(document_id);
CREATE INDEX IF NOT EXISTS purchase_sources_by_supplier ON purchase_sources(supplier_id);
CREATE INDEX IF NOT EXISTS purchase_sources_by_product ON purchase_sources(product_id);
CREATE INDEX IF NOT EXISTS sales_by_customer ON sales(customer_id);
CREATE INDEX IF NOT EXISTS sale_lines_by_product ON sale_lines(product_id);
CREATE INDEX IF NOT EXISTS refund_obligations_by_customer ON refund_obligations(customer_id);
CREATE INDEX IF NOT EXISTS refund_payments_by_obligation ON refund_payments(obligation_id);
CREATE INDEX IF NOT EXISTS customer_collections_by_customer ON customer_collections(customer_id);
CREATE INDEX IF NOT EXISTS paid_expenses_by_document ON paid_expenses(document_id);
CREATE INDEX IF NOT EXISTS collection_reattributions_from_customer ON collection_reattributions(from_customer_id);
CREATE INDEX IF NOT EXISTS collection_reattributions_to_customer ON collection_reattributions(to_customer_id);
CREATE INDEX IF NOT EXISTS collection_reattributions_closed_shift ON collection_reattributions(closed_shift_id);
CREATE INDEX IF NOT EXISTS customer_waivers_by_customer ON customer_waivers(customer_id);
CREATE INDEX IF NOT EXISTS stock_deficits_by_sale_doc ON stock_deficits(sale_document_id);
CREATE INDEX IF NOT EXISTS stock_deficit_settlements_by_doc ON stock_deficit_settlements(settlement_document_id);
CREATE INDEX IF NOT EXISTS stock_deficit_settlements_by_product ON stock_deficit_settlements(product_id);

PRAGMA user_version=14;
COMMIT;
