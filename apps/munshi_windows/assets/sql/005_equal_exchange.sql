-- Restricted equal-price, different-product linked exchange. No physical money.
BEGIN IMMEDIATE;
CREATE TABLE equal_exchanges (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 return_id TEXT NOT NULL UNIQUE REFERENCES sale_returns(document_id),
 replacement_id TEXT NOT NULL UNIQUE REFERENCES sales(document_id),
 settlement_paisa INTEGER NOT NULL CHECK(settlement_paisa=0),
 reason TEXT NOT NULL CHECK(length(trim(reason))>0)
) STRICT;
CREATE VIEW exchange_reconciliation AS
 SELECT x.document_id FROM equal_exchanges x
 JOIN sale_returns r ON r.document_id=x.return_id
 JOIN sales original ON original.document_id=r.sale_id
 JOIN sales replacement ON replacement.document_id=x.replacement_id
 WHERE original.customer_id<>replacement.customer_id
 OR r.credit_paisa<>replacement.total_paisa OR r.applied_paisa<>r.credit_paisa
 OR replacement.paid_paisa<>0
 OR EXISTS(SELECT 1 FROM money_events WHERE document_id IN (x.document_id,x.return_id,x.replacement_id))
 OR EXISTS(SELECT 1 FROM refund_obligations WHERE document_id=x.return_id)
 OR EXISTS(SELECT 1 FROM sale_lines l JOIN sale_lines o ON o.document_id=r.sale_id AND o.line_number=r.line_number
           WHERE l.document_id=x.replacement_id AND l.product_id=o.product_id);
CREATE TRIGGER exchange_guard AFTER INSERT ON equal_exchanges
 WHEN EXISTS(SELECT 1 FROM exchange_reconciliation WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Invalid equal exchange settlement'); END;
CREATE TRIGGER exchange_no_update BEFORE UPDATE ON equal_exchanges BEGIN SELECT RAISE(ABORT,'Exchange immutable'); END;
CREATE TRIGGER exchange_no_delete BEFORE DELETE ON equal_exchanges BEGIN SELECT RAISE(ABORT,'Exchange immutable'); END;
PRAGMA user_version=5;
COMMIT;
