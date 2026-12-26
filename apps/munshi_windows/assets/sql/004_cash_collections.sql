BEGIN IMMEDIATE;
-- Widen obligation provenance without rewriting any historical value or date.
DROP VIEW refund_balances;
DROP VIEW return_reconciliation;
DROP VIEW refund_reconciliation;
CREATE TABLE new_refund_obligations (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 customer_id TEXT NOT NULL REFERENCES parties(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000)
) STRICT;
CREATE TABLE new_refund_payments (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 obligation_id TEXT NOT NULL REFERENCES new_refund_obligations(document_id),
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 account_name TEXT NOT NULL
) STRICT;
INSERT INTO new_refund_obligations SELECT * FROM refund_obligations;
INSERT INTO new_refund_payments SELECT * FROM refund_payments;
DROP TABLE refund_payments;
DROP TABLE refund_obligations;
ALTER TABLE new_refund_obligations RENAME TO refund_obligations;
ALTER TABLE new_refund_payments RENAME TO refund_payments;
CREATE TRIGGER refund_remaining_guard BEFORE INSERT ON refund_payments
 WHEN NEW.amount_paisa+coalesce((SELECT sum(amount_paisa) FROM refund_payments WHERE obligation_id=NEW.obligation_id),0)
 > (SELECT amount_paisa FROM refund_obligations WHERE document_id=NEW.obligation_id)
 BEGIN SELECT RAISE(ABORT,'Refund exceeds remaining obligation'); END;
CREATE TRIGGER obligation_no_update BEFORE UPDATE ON refund_obligations BEGIN SELECT RAISE(ABORT,'Obligation immutable'); END;
CREATE TRIGGER obligation_no_delete BEFORE DELETE ON refund_obligations BEGIN SELECT RAISE(ABORT,'Obligation immutable'); END;
CREATE TRIGGER refund_no_update BEFORE UPDATE ON refund_payments BEGIN SELECT RAISE(ABORT,'Refund immutable'); END;
CREATE TRIGGER refund_no_delete BEFORE DELETE ON refund_payments BEGIN SELECT RAISE(ABORT,'Refund immutable'); END;
CREATE VIEW refund_balances AS SELECT o.document_id,o.customer_id,o.amount_paisa-coalesce((SELECT sum(p.amount_paisa) FROM refund_payments p WHERE p.obligation_id=o.document_id),0) remaining_paisa FROM refund_obligations o;
CREATE VIEW return_reconciliation AS
 SELECT r.document_id FROM sale_returns r JOIN sales s ON s.document_id=r.sale_id JOIN sale_lines l ON l.document_id=r.sale_id AND l.line_number=r.line_number
 WHERE -r.applied_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=r.document_id AND party_id=s.customer_id AND role='return'),0)
 OR r.credit_paisa-r.applied_paisa<>coalesce((SELECT amount_paisa FROM refund_obligations WHERE document_id=r.document_id AND customer_id=s.customer_id),0)
 OR r.quantity_base<>coalesce((SELECT sum(quantity_base) FROM stock_movements WHERE document_id=r.document_id AND product_id=l.product_id AND bucket=r.bucket AND role='return'),0)
 OR r.cogs_paisa<>coalesce((SELECT sum(value_paisa) FROM stock_movements WHERE document_id=r.document_id AND product_id=l.product_id AND bucket=r.bucket AND role='return'),0);
CREATE VIEW refund_reconciliation AS SELECT p.document_id FROM refund_payments p JOIN money_events e ON e.id=p.money_event_id WHERE e.document_id<>p.document_id OR e.amount_paisa<>-p.amount_paisa OR e.role<>'customer_refund';
CREATE TABLE shifts (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 register_id TEXT NOT NULL CHECK(register_id='register-1'),
 cash_account_id TEXT NOT NULL REFERENCES money_accounts(id),
 opening_count_paisa INTEGER NOT NULL CHECK(opening_count_paisa BETWEEN 0 AND 1000000000000)
) STRICT;
CREATE TABLE shift_closes (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 shift_id TEXT NOT NULL UNIQUE REFERENCES shifts(document_id),
 expected_paisa INTEGER NOT NULL CHECK(abs(expected_paisa)<=1000000000000),
 counted_paisa INTEGER NOT NULL CHECK(counted_paisa BETWEEN 0 AND 1000000000000),
 difference_paisa INTEGER NOT NULL CHECK(difference_paisa=counted_paisa-expected_paisa AND abs(difference_paisa)<=1000000000000),
 reason TEXT NOT NULL CHECK(length(trim(reason))>0)
) STRICT;
CREATE TRIGGER one_open_shift BEFORE INSERT ON shifts
 WHEN EXISTS(SELECT 1 FROM shifts s WHERE NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id))
 BEGIN SELECT RAISE(ABORT,'One open shift per register'); END;
CREATE TRIGGER shift_cash_account BEFORE INSERT ON shifts
 WHEN (SELECT kind FROM money_accounts WHERE id=NEW.cash_account_id)<>'cash'
 BEGIN SELECT RAISE(ABORT,'Shift needs actual cash account'); END;
ALTER TABLE money_events ADD COLUMN shift_id TEXT REFERENCES shifts(document_id);
CREATE TRIGGER cash_needs_open_shift BEFORE INSERT ON money_events
 WHEN (SELECT kind FROM money_accounts WHERE id=NEW.account_id)='cash' AND NOT EXISTS(
 SELECT 1 FROM shifts s WHERE s.document_id=NEW.shift_id AND s.cash_account_id=NEW.account_id AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id))
 BEGIN SELECT RAISE(ABORT,'Cash movement requires matching open shift'); END;
CREATE TABLE customer_collections (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 customer_id TEXT NOT NULL REFERENCES parties(id),
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 tender_paisa INTEGER NOT NULL CHECK(tender_paisa BETWEEN 1 AND 1000000000000),
 change_paisa INTEGER NOT NULL CHECK(change_paisa BETWEEN 0 AND tender_paisa),
 retained_paisa INTEGER NOT NULL CHECK(retained_paisa=tender_paisa-change_paisa),
 applied_paisa INTEGER NOT NULL CHECK(applied_paisa BETWEEN 0 AND retained_paisa),
 account_name TEXT NOT NULL,
 reference TEXT NOT NULL
) STRICT;
CREATE VIEW collection_reconciliation AS
 SELECT c.document_id FROM customer_collections c JOIN money_events m ON m.id=c.money_event_id
 WHERE m.document_id<>c.document_id OR m.amount_paisa<>c.retained_paisa OR m.role<>'customer_collection'
 OR -c.applied_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=c.document_id AND party_id=c.customer_id AND role='receipt'),0)
 OR c.retained_paisa-c.applied_paisa<>coalesce((SELECT amount_paisa FROM refund_obligations WHERE document_id=c.document_id AND customer_id=c.customer_id),0);
CREATE VIEW close_reconciliation AS
 SELECT c.document_id FROM shift_closes c JOIN shifts s ON s.document_id=c.shift_id
 WHERE c.difference_paisa<>coalesce((SELECT sum(amount_paisa) FROM money_events WHERE document_id=c.document_id AND role='cash_variance' AND account_id=s.cash_account_id AND shift_id=c.shift_id),0);
CREATE TRIGGER shifts_no_update BEFORE UPDATE ON shifts BEGIN SELECT RAISE(ABORT,'Shift immutable'); END;
CREATE TRIGGER shifts_no_delete BEFORE DELETE ON shifts BEGIN SELECT RAISE(ABORT,'Shift immutable'); END;
CREATE TRIGGER close_no_update BEFORE UPDATE ON shift_closes BEGIN SELECT RAISE(ABORT,'Close immutable'); END;
CREATE TRIGGER close_no_delete BEFORE DELETE ON shift_closes BEGIN SELECT RAISE(ABORT,'Close immutable'); END;
CREATE TRIGGER collection_no_update BEFORE UPDATE ON customer_collections BEGIN SELECT RAISE(ABORT,'Collection immutable'); END;
CREATE TRIGGER collection_no_delete BEFORE DELETE ON customer_collections BEGIN SELECT RAISE(ABORT,'Collection immutable'); END;
CREATE TABLE sale_cash_tenders (
 document_id TEXT PRIMARY KEY REFERENCES sales(document_id),
 tender_paisa INTEGER NOT NULL CHECK(tender_paisa BETWEEN 1 AND 1000000000000),
 change_paisa INTEGER NOT NULL CHECK(change_paisa BETWEEN 0 AND tender_paisa),
 retained_paisa INTEGER NOT NULL CHECK(retained_paisa=tender_paisa-change_paisa)
) STRICT;
CREATE TABLE money_event_snapshots (
 money_event_id TEXT PRIMARY KEY REFERENCES money_events(id),
 account_name TEXT NOT NULL
) STRICT;
CREATE TRIGGER money_snapshot_no_update BEFORE UPDATE ON money_event_snapshots BEGIN SELECT RAISE(ABORT,'Money snapshot immutable'); END;
CREATE TRIGGER money_snapshot_no_delete BEFORE DELETE ON money_event_snapshots BEGIN SELECT RAISE(ABORT,'Money snapshot immutable'); END;
CREATE TABLE stock_losses (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 product_id TEXT NOT NULL REFERENCES products(id),
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 1 AND 1000000000),
 unit TEXT NOT NULL CHECK(unit IN ('pc','g','ml')),
 cost_paisa INTEGER NOT NULL CHECK(cost_paisa BETWEEN 0 AND 1000000000000),
 reason TEXT NOT NULL CHECK(reason IN ('expired','damaged','spoiled','missing'))
) STRICT;
CREATE TABLE stock_openings (
 product_id TEXT PRIMARY KEY REFERENCES products(id),
 document_id TEXT NOT NULL UNIQUE REFERENCES documents(id),
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 1 AND 1000000000),
 value_paisa INTEGER NOT NULL CHECK(value_paisa BETWEEN 0 AND 1000000000000)
) STRICT;
CREATE TRIGGER stock_opening_no_update BEFORE UPDATE ON stock_openings BEGIN SELECT RAISE(ABORT,'Opening immutable'); END;
CREATE TRIGGER stock_opening_no_delete BEFORE DELETE ON stock_openings BEGIN SELECT RAISE(ABORT,'Opening immutable'); END;
CREATE TABLE money_operations (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 kind TEXT NOT NULL CHECK(kind IN ('supplier_payment','owner_withdrawal')),
 party_id TEXT REFERENCES parties(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 description TEXT NOT NULL CHECK(length(trim(description))>0),
 CHECK((kind='supplier_payment' AND party_id IS NOT NULL) OR (kind='owner_withdrawal' AND party_id IS NULL))
) STRICT;
CREATE TABLE paid_expenses (
 id TEXT PRIMARY KEY,
 document_id TEXT NOT NULL REFERENCES documents(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 category TEXT NOT NULL CHECK(category IN ('Rent','Electricity','Salaries','Repairs','Cleaning','Shop transport','Other')),
 description TEXT NOT NULL,
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 CHECK(category<>'Other' OR length(trim(description))>0)
) STRICT;
CREATE TABLE transfers (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 source_id TEXT NOT NULL REFERENCES money_accounts(id),
 destination_id TEXT NOT NULL REFERENCES money_accounts(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 fee_paisa INTEGER NOT NULL CHECK(fee_paisa BETWEEN 0 AND 1000000000000),
 CHECK(source_id<>destination_id)
) STRICT;
CREATE TRIGGER tender_no_update BEFORE UPDATE ON sale_cash_tenders BEGIN SELECT RAISE(ABORT,'Tender immutable'); END;
CREATE TRIGGER tender_no_delete BEFORE DELETE ON sale_cash_tenders BEGIN SELECT RAISE(ABORT,'Tender immutable'); END;
CREATE TRIGGER loss_no_update BEFORE UPDATE ON stock_losses BEGIN SELECT RAISE(ABORT,'Loss immutable'); END;
CREATE TRIGGER loss_no_delete BEFORE DELETE ON stock_losses BEGIN SELECT RAISE(ABORT,'Loss immutable'); END;
CREATE TRIGGER operation_no_update BEFORE UPDATE ON money_operations BEGIN SELECT RAISE(ABORT,'Operation immutable'); END;
CREATE TRIGGER operation_no_delete BEFORE DELETE ON money_operations BEGIN SELECT RAISE(ABORT,'Operation immutable'); END;
CREATE TRIGGER expense_no_update BEFORE UPDATE ON paid_expenses BEGIN SELECT RAISE(ABORT,'Expense immutable'); END;
CREATE TRIGGER expense_no_delete BEFORE DELETE ON paid_expenses BEGIN SELECT RAISE(ABORT,'Expense immutable'); END;
CREATE TRIGGER transfer_no_update BEFORE UPDATE ON transfers BEGIN SELECT RAISE(ABORT,'Transfer immutable'); END;
CREATE TRIGGER transfer_no_delete BEFORE DELETE ON transfers BEGIN SELECT RAISE(ABORT,'Transfer immutable'); END;
CREATE VIEW recorded_earnings AS
 SELECT (SELECT coalesce(sum(total_paisa),0) FROM sales)-(SELECT coalesce(sum(credit_paisa),0) FROM sale_returns) net_sales_paisa,
 (SELECT coalesce(sum(cogs_paisa),0) FROM sales)-(SELECT coalesce(sum(cogs_paisa),0) FROM sale_returns) net_cogs_paisa,
 (SELECT coalesce(sum(cost_paisa),0) FROM stock_losses) stock_loss_paisa,
 (SELECT coalesce(sum(amount_paisa),0) FROM paid_expenses) paid_expense_paisa,
 (SELECT coalesce(sum(difference_paisa),0) FROM shift_closes) cash_variance_paisa;
CREATE VIEW operation_reconciliation AS
 SELECT o.document_id FROM money_operations o JOIN money_events m ON m.id=o.money_event_id
 WHERE m.document_id<>o.document_id OR m.amount_paisa<>-o.amount_paisa OR m.role<>o.kind
 OR (o.kind='supplier_payment' AND -o.amount_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=o.document_id AND party_id=o.party_id AND role='receipt'),0))
 UNION SELECT e.document_id FROM paid_expenses e JOIN money_events m ON m.id=e.money_event_id WHERE m.document_id<>e.document_id OR m.amount_paisa<>-e.amount_paisa
 UNION SELECT t.document_id FROM transfers t WHERE
 -t.amount_paisa<>coalesce((SELECT sum(amount_paisa) FROM money_events WHERE document_id=t.document_id AND role='transfer_out' AND account_id=t.source_id),0)
 OR t.amount_paisa<>coalesce((SELECT sum(amount_paisa) FROM money_events WHERE document_id=t.document_id AND role='transfer_in' AND account_id=t.destination_id),0)
 OR t.fee_paisa<>coalesce((SELECT sum(amount_paisa) FROM paid_expenses WHERE document_id=t.document_id),0)
 UNION SELECT l.document_id FROM stock_losses l WHERE
 -l.cost_paisa<>coalesce((SELECT sum(value_paisa) FROM stock_movements WHERE document_id=l.document_id AND role='loss' AND product_id=l.product_id),0)
 OR -l.quantity_base<>coalesce((SELECT sum(quantity_base) FROM stock_movements WHERE document_id=l.document_id AND role='loss' AND product_id=l.product_id),0);
PRAGMA user_version=4;
COMMIT;
