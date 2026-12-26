-- Noncash write-off; no actual money, refund or stock movement.
BEGIN IMMEDIATE;
CREATE TABLE customer_waivers (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 customer_id TEXT NOT NULL REFERENCES parties(id),
 amount_paisa INTEGER NOT NULL CHECK(amount_paisa BETWEEN 1 AND 1000000000000),
 reason TEXT NOT NULL CHECK(length(trim(reason))>0),
 customer_name TEXT NOT NULL
) STRICT;
CREATE VIEW waiver_reconciliation AS
 SELECT w.document_id FROM customer_waivers w JOIN documents d ON d.id=w.document_id
 WHERE (SELECT kind FROM parties WHERE id=w.customer_id)<>'customer'
 OR d.reason<>w.reason OR d.reverses_id IS NOT NULL
 OR (SELECT balance_paisa FROM party_balances WHERE party_id=w.customer_id)<0
 OR 1<>(SELECT count(*) FROM party_entries WHERE document_id=w.document_id)
 OR -w.amount_paisa<>coalesce((SELECT sum(amount_paisa) FROM party_entries WHERE document_id=w.document_id AND party_id=w.customer_id AND role='waiver'),0)
 OR EXISTS(SELECT 1 FROM money_events WHERE document_id=w.document_id)
 OR EXISTS(SELECT 1 FROM stock_movements WHERE document_id=w.document_id)
 OR EXISTS(SELECT 1 FROM refund_obligations WHERE document_id=w.document_id);
CREATE TRIGGER waiver_guard AFTER INSERT ON customer_waivers
 WHEN EXISTS(SELECT 1 FROM waiver_reconciliation WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Invalid noncash waiver'); END;
CREATE TRIGGER waiver_no_update BEFORE UPDATE ON customer_waivers BEGIN SELECT RAISE(ABORT,'Waiver immutable'); END;
CREATE TRIGGER waiver_no_delete BEFORE DELETE ON customer_waivers BEGIN SELECT RAISE(ABORT,'Waiver immutable'); END;
CREATE TRIGGER waiver_no_money BEFORE INSERT ON money_events
 WHEN EXISTS(SELECT 1 FROM customer_waivers WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Waiver has no money movement'); END;
CREATE TRIGGER waiver_no_stock BEFORE INSERT ON stock_movements
 WHEN EXISTS(SELECT 1 FROM customer_waivers WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Waiver has no stock movement'); END;
CREATE TRIGGER waiver_no_refund BEFORE INSERT ON refund_obligations
 WHEN EXISTS(SELECT 1 FROM customer_waivers WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Waiver cannot create a refund'); END;
CREATE TRIGGER waiver_no_extra_entry BEFORE INSERT ON party_entries
 WHEN EXISTS(SELECT 1 FROM customer_waivers WHERE document_id=NEW.document_id)
 BEGIN SELECT RAISE(ABORT,'Waiver entries complete'); END;
DROP VIEW recorded_earnings;
CREATE VIEW recorded_earnings AS
 SELECT (SELECT coalesce(sum(total_paisa),0) FROM sales)-(SELECT coalesce(sum(credit_paisa),0) FROM sale_returns) net_sales_paisa,
 (SELECT coalesce(sum(cogs_paisa),0) FROM sales)-(SELECT coalesce(sum(cogs_paisa),0) FROM sale_returns) net_cogs_paisa,
 (SELECT coalesce(sum(cost_paisa),0) FROM stock_losses) stock_loss_paisa,
 (SELECT coalesce(sum(amount_paisa),0) FROM paid_expenses) paid_expense_paisa,
 (SELECT coalesce(sum(difference_paisa),0) FROM shift_closes) cash_variance_paisa,
 (SELECT coalesce(sum(amount_paisa),0) FROM customer_waivers) waiver_loss_paisa;
PRAGMA user_version=7;
COMMIT;
