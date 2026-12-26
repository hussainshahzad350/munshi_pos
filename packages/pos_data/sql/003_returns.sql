BEGIN IMMEDIATE;
CREATE TABLE sale_returns (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 sale_id TEXT NOT NULL,
 line_number INTEGER NOT NULL,
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 1 AND 1000000000),
 bucket TEXT NOT NULL CHECK(bucket IN ('saleable','quarantine')),
 credit_paisa INTEGER NOT NULL CHECK(credit_paisa BETWEEN 0 AND 1000000000000),
 cogs_paisa INTEGER NOT NULL CHECK(cogs_paisa BETWEEN 0 AND 1000000000000),
 applied_paisa INTEGER NOT NULL CHECK(applied_paisa BETWEEN 0 AND credit_paisa),
 reason TEXT NOT NULL CHECK(length(trim(reason))>0),
 FOREIGN KEY(sale_id,line_number) REFERENCES sale_lines(document_id,line_number)
) STRICT;
CREATE INDEX returns_original ON sale_returns(sale_id,line_number);
CREATE TRIGGER return_quantity_guard BEFORE INSERT ON sale_returns
 WHEN NEW.quantity_base+coalesce((SELECT sum(quantity_base) FROM sale_returns WHERE sale_id=NEW.sale_id AND line_number=NEW.line_number),0)
 > (SELECT quantity_base FROM sale_lines WHERE document_id=NEW.sale_id AND line_number=NEW.line_number)
 BEGIN SELECT RAISE(ABORT,'Return exceeds original sale'); END;
CREATE TABLE refund_obligations (
 document_id TEXT PRIMARY KEY REFERENCES sale_returns(document_id),
 customer_id TEXT NOT NULL REFERENCES parties(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000)
) STRICT;
CREATE TABLE refund_payments (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 obligation_id TEXT NOT NULL REFERENCES refund_obligations(document_id),
 money_event_id TEXT NOT NULL UNIQUE REFERENCES money_events(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 account_name TEXT NOT NULL
) STRICT;
CREATE TRIGGER refund_remaining_guard BEFORE INSERT ON refund_payments
 WHEN NEW.amount_paisa+coalesce((SELECT sum(amount_paisa) FROM refund_payments WHERE obligation_id=NEW.obligation_id),0)
 > (SELECT amount_paisa FROM refund_obligations WHERE document_id=NEW.obligation_id)
 BEGIN SELECT RAISE(ABORT,'Refund exceeds remaining obligation'); END;
CREATE VIEW refund_balances AS
 SELECT o.document_id,o.customer_id,o.amount_paisa-coalesce((SELECT sum(p.amount_paisa) FROM refund_payments p WHERE p.obligation_id=o.document_id),0) remaining_paisa FROM refund_obligations o;
CREATE VIEW return_reconciliation AS
 SELECT r.document_id FROM sale_returns r JOIN sales s ON s.document_id=r.sale_id JOIN sale_lines l ON l.document_id=r.sale_id AND l.line_number=r.line_number
 WHERE -r.applied_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=r.document_id AND party_id=s.customer_id AND role='return'),0)
 OR r.credit_paisa-r.applied_paisa<>coalesce((SELECT amount_paisa FROM refund_obligations WHERE document_id=r.document_id AND customer_id=s.customer_id),0)
 OR r.quantity_base<>coalesce((SELECT sum(quantity_base) FROM stock_movements WHERE document_id=r.document_id AND product_id=l.product_id AND bucket=r.bucket AND role='return'),0)
 OR r.cogs_paisa<>coalesce((SELECT sum(value_paisa) FROM stock_movements WHERE document_id=r.document_id AND product_id=l.product_id AND bucket=r.bucket AND role='return'),0);
CREATE VIEW refund_reconciliation AS
 SELECT p.document_id FROM refund_payments p JOIN money_events e ON e.id=p.money_event_id
 WHERE e.document_id<>p.document_id OR e.amount_paisa<>-p.amount_paisa OR e.role<>'customer_refund';
CREATE TRIGGER returns_no_update BEFORE UPDATE ON sale_returns BEGIN SELECT RAISE(ABORT,'Return immutable'); END;
CREATE TRIGGER returns_no_delete BEFORE DELETE ON sale_returns BEGIN SELECT RAISE(ABORT,'Return immutable'); END;
CREATE TRIGGER obligation_no_update BEFORE UPDATE ON refund_obligations BEGIN SELECT RAISE(ABORT,'Obligation immutable'); END;
CREATE TRIGGER obligation_no_delete BEFORE DELETE ON refund_obligations BEGIN SELECT RAISE(ABORT,'Obligation immutable'); END;
CREATE TRIGGER refund_no_update BEFORE UPDATE ON refund_payments BEGIN SELECT RAISE(ABORT,'Refund immutable'); END;
CREATE TRIGGER refund_no_delete BEFORE DELETE ON refund_payments BEGIN SELECT RAISE(ABORT,'Refund immutable'); END;
PRAGMA user_version=3;
COMMIT;
