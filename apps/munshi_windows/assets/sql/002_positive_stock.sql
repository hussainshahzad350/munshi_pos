-- Additive v1 -> v2 migration. No posted v1 rows are rewritten.
BEGIN IMMEDIATE;
CREATE TABLE purchase_sources (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 supplier_id TEXT NOT NULL REFERENCES parties(id),
 product_id TEXT NOT NULL REFERENCES products(id),
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 1 AND 1000000000),
 total_cost_paisa INTEGER NOT NULL CHECK(total_cost_paisa BETWEEN 0 AND 1000000000000)
) STRICT;
CREATE TABLE accepted_receipts (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 source_id TEXT NOT NULL REFERENCES purchase_sources(document_id),
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 1 AND 1000000000),
 cost_paisa INTEGER NOT NULL CHECK(cost_paisa BETWEEN 0 AND 1000000000000)
) STRICT;
CREATE INDEX receipts_by_source ON accepted_receipts(source_id);
CREATE TRIGGER receipt_quantity_guard BEFORE INSERT ON accepted_receipts
 WHEN NEW.quantity_base + coalesce((SELECT sum(quantity_base) FROM accepted_receipts WHERE source_id=NEW.source_id),0)
 > (SELECT quantity_base FROM purchase_sources WHERE document_id=NEW.source_id)
 BEGIN SELECT RAISE(ABORT,'Receipt exceeds source quantity'); END;
CREATE TABLE sales (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 customer_id TEXT NOT NULL REFERENCES parties(id),
 customer_name TEXT NOT NULL,
 total_paisa INTEGER NOT NULL CHECK(total_paisa BETWEEN 0 AND 1000000000000),
 paid_paisa INTEGER NOT NULL CHECK(paid_paisa BETWEEN 0 AND total_paisa),
 cogs_paisa INTEGER NOT NULL CHECK(cogs_paisa BETWEEN 0 AND 1000000000000)
) STRICT;
CREATE TABLE sale_lines (
 document_id TEXT NOT NULL REFERENCES sales(document_id),
 line_number INTEGER NOT NULL CHECK(line_number>=0),
 product_id TEXT NOT NULL REFERENCES products(id),
 product_name TEXT NOT NULL,
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 1 AND 1000000000),
 unit TEXT NOT NULL CHECK(unit IN ('pc','g','kg','ml','L')),
 base_per_unit INTEGER NOT NULL CHECK(base_per_unit IN (1,1000)),
 rate_paisa INTEGER NOT NULL CHECK(rate_paisa BETWEEN 0 AND 1000000000000),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 0 AND 1000000000000),
 cogs_paisa INTEGER NOT NULL CHECK(cogs_paisa BETWEEN 0 AND 1000000000000),
 PRIMARY KEY(document_id,line_number),
 CHECK((unit IN ('kg','L') AND base_per_unit=1000) OR (unit IN ('pc','g','ml') AND base_per_unit=1))
) STRICT;
CREATE TABLE sale_payments (
 document_id TEXT PRIMARY KEY REFERENCES sales(document_id),
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 account_name TEXT NOT NULL,
 confirmed INTEGER NOT NULL CHECK(confirmed=1)
) STRICT;
CREATE TRIGGER source_supplier_guard BEFORE INSERT ON purchase_sources
 WHEN (SELECT kind FROM parties WHERE id=NEW.supplier_id)<>'supplier'
 BEGIN SELECT RAISE(ABORT,'Supplier required'); END;
CREATE TRIGGER sale_customer_guard BEFORE INSERT ON sales
 WHEN (SELECT kind FROM parties WHERE id=NEW.customer_id)<>'customer'
 BEGIN SELECT RAISE(ABORT,'Customer required'); END;
CREATE TRIGGER purchase_source_no_existing_effects BEFORE INSERT ON purchase_sources
 WHEN EXISTS(SELECT 1 FROM party_entries WHERE document_id=NEW.document_id)
 OR EXISTS(SELECT 1 FROM stock_movements WHERE document_id=NEW.document_id)
 OR EXISTS(SELECT 1 FROM money_events WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Source invoice cannot recognise stock or liability'); END;
CREATE TRIGGER source_no_party_effect BEFORE INSERT ON party_entries
 WHEN EXISTS(SELECT 1 FROM purchase_sources WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Source invoice cannot create liability'); END;
CREATE TRIGGER source_no_stock_effect BEFORE INSERT ON stock_movements
 WHEN EXISTS(SELECT 1 FROM purchase_sources WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Source invoice cannot create stock'); END;
CREATE TRIGGER source_no_money_effect BEFORE INSERT ON money_events
 WHEN EXISTS(SELECT 1 FROM purchase_sources WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Source invoice cannot create money movement'); END;
CREATE VIEW sale_reconciliation AS
 SELECT s.document_id FROM sales s WHERE
 NOT EXISTS(SELECT 1 FROM sale_lines l WHERE l.document_id=s.document_id)
 OR s.total_paisa<>coalesce((SELECT sum(amount_paisa) FROM sale_lines WHERE document_id=s.document_id),0)
 OR s.cogs_paisa<>coalesce((SELECT sum(cogs_paisa) FROM sale_lines WHERE document_id=s.document_id),0)
 OR s.total_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=s.document_id AND party_id=s.customer_id AND role='charge'),0)
 OR -s.paid_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=s.document_id AND party_id=s.customer_id AND role='receipt'),0)
 OR s.paid_paisa<>coalesce((SELECT sum(amount_paisa) FROM money_events WHERE document_id=s.document_id AND role='checkout_receipt'),0)
 OR -s.cogs_paisa<>coalesce((SELECT sum(value_paisa) FROM stock_movements WHERE document_id=s.document_id AND role LIKE 'sale:%'),0)
 OR (s.paid_paisa>0 AND NOT EXISTS(SELECT 1 FROM sale_payments p JOIN money_events e ON e.id=p.money_event_id WHERE p.document_id=s.document_id AND e.document_id=s.document_id AND e.amount_paisa=s.paid_paisa));
CREATE VIEW receipt_reconciliation AS
 SELECT r.document_id FROM accepted_receipts r JOIN purchase_sources p ON p.document_id=r.source_id
 WHERE r.quantity_base<>coalesce((SELECT sum(quantity_base) FROM stock_movements WHERE document_id=r.document_id AND product_id=p.product_id AND role='accepted'),0)
 OR r.cost_paisa<>coalesce((SELECT sum(value_paisa) FROM stock_movements WHERE document_id=r.document_id AND product_id=p.product_id AND role='accepted'),0)
 OR r.cost_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=r.document_id AND party_id=p.supplier_id AND role='charge'),0);
CREATE TRIGGER source_no_update BEFORE UPDATE ON purchase_sources BEGIN SELECT RAISE(ABORT,'Source immutable'); END;
CREATE TRIGGER source_no_delete BEFORE DELETE ON purchase_sources BEGIN SELECT RAISE(ABORT,'Source immutable'); END;
CREATE TRIGGER accepted_no_update BEFORE UPDATE ON accepted_receipts BEGIN SELECT RAISE(ABORT,'Receipt immutable'); END;
CREATE TRIGGER accepted_no_delete BEFORE DELETE ON accepted_receipts BEGIN SELECT RAISE(ABORT,'Receipt immutable'); END;
CREATE TRIGGER sale_no_update BEFORE UPDATE ON sales BEGIN SELECT RAISE(ABORT,'Sale immutable'); END;
CREATE TRIGGER sale_no_delete BEFORE DELETE ON sales BEGIN SELECT RAISE(ABORT,'Sale immutable'); END;
CREATE TRIGGER line_no_update BEFORE UPDATE ON sale_lines BEGIN SELECT RAISE(ABORT,'Sale snapshot immutable'); END;
CREATE TRIGGER line_no_delete BEFORE DELETE ON sale_lines BEGIN SELECT RAISE(ABORT,'Sale snapshot immutable'); END;
CREATE TRIGGER payment_no_update BEFORE UPDATE ON sale_payments BEGIN SELECT RAISE(ABORT,'Payment immutable'); END;
CREATE TRIGGER payment_no_delete BEFORE DELETE ON sale_payments BEGIN SELECT RAISE(ABORT,'Payment immutable'); END;
PRAGMA user_version=2;
COMMIT;
