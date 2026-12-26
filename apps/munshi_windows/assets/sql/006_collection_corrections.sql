-- Append-only, full-value wrong-customer reattribution. Actual money stays put.
BEGIN IMMEDIATE;
CREATE TABLE collection_reattributions (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 collection_id TEXT NOT NULL UNIQUE REFERENCES customer_collections(document_id),
 from_customer_id TEXT NOT NULL REFERENCES parties(id),
 to_customer_id TEXT NOT NULL REFERENCES parties(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 reason TEXT NOT NULL CHECK(length(trim(reason))>0),
 from_customer_name TEXT NOT NULL,
 to_customer_name TEXT NOT NULL,
 closed_shift_id TEXT REFERENCES shift_closes(document_id),
 CHECK(from_customer_id<>to_customer_id)
) STRICT;
CREATE VIEW collection_correction_reconciliation AS
 SELECT x.document_id FROM collection_reattributions x
 JOIN customer_collections c ON c.document_id=x.collection_id
 JOIN documents d ON d.id=x.document_id
 JOIN money_events m ON m.id=x.money_event_id
 WHERE x.from_customer_id<>c.customer_id OR x.money_event_id<>c.money_event_id
 OR x.amount_paisa<>c.retained_paisa OR c.applied_paisa<>c.retained_paisa
 OR m.document_id<>c.document_id OR m.amount_paisa<>x.amount_paisa
 OR m.role<>'customer_collection'
 OR (x.closed_shift_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM shift_closes sc WHERE sc.document_id=x.closed_shift_id AND sc.shift_id=m.shift_id))
 OR d.kind<>'correction' OR d.reverses_id IS NOT c.document_id OR d.reason<>x.reason
 OR (SELECT kind FROM parties WHERE id=x.from_customer_id)<>'customer'
 OR (SELECT kind FROM parties WHERE id=x.to_customer_id)<>'customer'
 OR (SELECT balance_paisa FROM party_balances WHERE party_id=x.to_customer_id)<0
 OR EXISTS(SELECT 1 FROM refund_obligations WHERE document_id=c.document_id)
 OR EXISTS(SELECT 1 FROM money_events WHERE document_id=x.document_id)
 OR EXISTS(SELECT 1 FROM stock_movements WHERE document_id=x.document_id)
 OR 2<>(SELECT count(*) FROM party_entries WHERE document_id=x.document_id)
 OR x.amount_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=x.document_id AND party_id=x.from_customer_id AND role='correction'),0)
 OR -x.amount_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=x.document_id AND party_id=x.to_customer_id AND role='correction'),0);
CREATE TRIGGER collection_correction_guard AFTER INSERT ON collection_reattributions
 WHEN EXISTS(SELECT 1 FROM collection_correction_reconciliation WHERE document_id=NEW.document_id)
 OR NEW.closed_shift_id IS NOT (SELECT sc.document_id FROM shift_closes sc JOIN money_events m ON m.shift_id=sc.shift_id WHERE m.id=NEW.money_event_id)
 BEGIN SELECT RAISE(ABORT,'Invalid collection correction'); END;
CREATE TRIGGER collection_correction_no_update BEFORE UPDATE ON collection_reattributions BEGIN SELECT RAISE(ABORT,'Correction immutable'); END;
CREATE TRIGGER collection_correction_no_delete BEFORE DELETE ON collection_reattributions BEGIN SELECT RAISE(ABORT,'Correction immutable'); END;
CREATE TRIGGER collection_correction_no_money BEFORE INSERT ON money_events
 WHEN EXISTS(SELECT 1 FROM collection_reattributions WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Reattribution has no physical money movement'); END;
CREATE TRIGGER collection_correction_no_stock BEFORE INSERT ON stock_movements
 WHEN EXISTS(SELECT 1 FROM collection_reattributions WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Reattribution has no stock movement'); END;
CREATE TRIGGER collection_correction_no_extra_entry BEFORE INSERT ON party_entries
 WHEN EXISTS(SELECT 1 FROM collection_reattributions WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Correction entries complete'); END;
CREATE VIEW collection_attribution AS
 SELECT c.document_id collection_id,c.money_event_id,m.account_id,m.shift_id,
 c.customer_id original_customer_id,coalesce(x.to_customer_id,c.customer_id) customer_id,
 x.document_id correction_id,c.retained_paisa amount_paisa
 FROM customer_collections c JOIN money_events m ON m.id=c.money_event_id
 LEFT JOIN collection_reattributions x ON x.collection_id=c.document_id;
CREATE VIEW closed_shift_collection_corrections AS
 SELECT x.document_id correction_id,x.collection_id,m.shift_id,
 sc.document_id original_close_id,d.effective_at,d.entered_at
 FROM collection_reattributions x JOIN money_events m ON m.id=x.money_event_id
 JOIN shift_closes sc ON sc.document_id=x.closed_shift_id
 JOIN documents d ON d.id=x.document_id;
PRAGMA user_version=6;
COMMIT;
