-- Additive E-02 negative-stock provisional cost & FIFO settlement schema (v13).
-- Does not alter existing 001..012 posted history.
BEGIN IMMEDIATE;

CREATE TABLE IF NOT EXISTS stock_deficits (
 id TEXT PRIMARY KEY,
 request_id TEXT NOT NULL UNIQUE,
 product_id TEXT NOT NULL REFERENCES products(id),
 sale_document_id TEXT REFERENCES documents(id),
 actor_id TEXT NOT NULL,
 effective_date TEXT NOT NULL,
 entered_at TEXT NOT NULL,
 deficit_quantity_base INTEGER NOT NULL CHECK(deficit_quantity_base BETWEEN 1 AND 1000000000),
 provisional_value_paisa INTEGER NOT NULL CHECK(provisional_value_paisa BETWEEN 0 AND 1000000000000),
 cost_source TEXT NOT NULL CHECK(cost_source IN ('last_known','manager_evidenced')),
 evidence_note TEXT NOT NULL,
 CHECK(cost_source <> 'manager_evidenced' OR length(trim(evidence_note)) > 0)
) STRICT;

CREATE INDEX IF NOT EXISTS stock_deficits_fifo
 ON stock_deficits(product_id, effective_date, entered_at, id);

CREATE TABLE IF NOT EXISTS stock_deficit_settlements (
 id TEXT PRIMARY KEY,
 request_id TEXT NOT NULL UNIQUE,
 deficit_id TEXT NOT NULL REFERENCES stock_deficits(id),
 receipt_document_id TEXT NOT NULL REFERENCES documents(id),
 settlement_document_id TEXT NOT NULL REFERENCES documents(id),
 product_id TEXT NOT NULL REFERENCES products(id),
 actor_id TEXT NOT NULL,
 effective_date TEXT NOT NULL,
 entered_at TEXT NOT NULL,
 matched_quantity_base INTEGER NOT NULL CHECK(matched_quantity_base BETWEEN 1 AND 1000000000),
 provisional_cost_paisa INTEGER NOT NULL CHECK(provisional_cost_paisa BETWEEN 0 AND 1000000000000),
 actual_cost_paisa INTEGER NOT NULL CHECK(actual_cost_paisa BETWEEN 0 AND 1000000000000),
 settlement_adjustment_paisa INTEGER NOT NULL CHECK(abs(settlement_adjustment_paisa) <= 1000000000000),
 CHECK(settlement_adjustment_paisa = actual_cost_paisa - provisional_cost_paisa),
 UNIQUE(deficit_id, receipt_document_id)
) STRICT;

CREATE INDEX IF NOT EXISTS stock_deficit_settlements_by_deficit
 ON stock_deficit_settlements(deficit_id);

CREATE INDEX IF NOT EXISTS stock_deficit_settlements_by_receipt
 ON stock_deficit_settlements(receipt_document_id);

CREATE TRIGGER IF NOT EXISTS stock_deficit_settlement_qty_guard
 BEFORE INSERT ON stock_deficit_settlements
 WHEN NEW.matched_quantity_base + coalesce((SELECT sum(matched_quantity_base) FROM stock_deficit_settlements WHERE deficit_id=NEW.deficit_id), 0)
 > (SELECT deficit_quantity_base FROM stock_deficits WHERE id=NEW.deficit_id)
 BEGIN SELECT RAISE(ABORT, 'Settlement exceeds deficit quantity'); END;

CREATE TRIGGER IF NOT EXISTS stock_deficit_settlement_product_guard
 BEFORE INSERT ON stock_deficit_settlements
 WHEN NEW.product_id <> (SELECT product_id FROM stock_deficits WHERE id=NEW.deficit_id)
 BEGIN SELECT RAISE(ABORT, 'Settlement product does not match deficit product'); END;

CREATE TRIGGER IF NOT EXISTS stock_deficits_no_update
 BEFORE UPDATE ON stock_deficits
 BEGIN SELECT RAISE(ABORT, 'Stock deficit immutable'); END;

CREATE TRIGGER IF NOT EXISTS stock_deficits_no_delete
 BEFORE DELETE ON stock_deficits
 BEGIN SELECT RAISE(ABORT, 'Stock deficit immutable'); END;

CREATE TRIGGER IF NOT EXISTS stock_deficit_settlements_no_update
 BEFORE UPDATE ON stock_deficit_settlements
 BEGIN SELECT RAISE(ABORT, 'Stock deficit settlement immutable'); END;

CREATE TRIGGER IF NOT EXISTS stock_deficit_settlements_no_delete
 BEFORE DELETE ON stock_deficit_settlements
 BEGIN SELECT RAISE(ABORT, 'Stock deficit settlement immutable'); END;

CREATE VIEW IF NOT EXISTS open_stock_deficits AS
 SELECT
  d.id,
  d.product_id,
  d.effective_date,
  d.entered_at,
  d.deficit_quantity_base,
  d.provisional_value_paisa,
  coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) AS settled_quantity_base,
  d.deficit_quantity_base - coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) AS remaining_quantity_base
 FROM stock_deficits d
 WHERE d.deficit_quantity_base > coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0);

CREATE VIEW IF NOT EXISTS negative_stock_reconciliation AS
 SELECT d.id AS deficit_id
 FROM stock_deficits d
 WHERE coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) > d.deficit_quantity_base
 UNION
 SELECT s.deficit_id
 FROM stock_deficit_settlements s
 WHERE s.settlement_adjustment_paisa <> (s.actual_cost_paisa - s.provisional_cost_paisa)
 UNION
 SELECT s.deficit_id
 FROM stock_deficit_settlements s
 JOIN stock_deficits d ON d.id = s.deficit_id
 WHERE s.product_id <> d.product_id;

DROP VIEW IF EXISTS recorded_earnings;
CREATE VIEW recorded_earnings AS
 SELECT
  (SELECT coalesce(sum(total_paisa),0) FROM sales)-(SELECT coalesce(sum(credit_paisa),0) FROM sale_returns) AS net_sales_paisa,
  (SELECT coalesce(sum(cogs_paisa),0) FROM sales)-(SELECT coalesce(sum(cogs_paisa),0) FROM sale_returns) AS net_cogs_paisa,
  (SELECT coalesce(sum(cost_paisa),0) FROM stock_losses) AS stock_loss_paisa,
  (SELECT coalesce(sum(amount_paisa),0) FROM paid_expenses) AS paid_expense_paisa,
  (SELECT coalesce(sum(difference_paisa),0) FROM shift_closes) AS cash_variance_paisa,
  (SELECT coalesce(sum(amount_paisa),0) FROM customer_waivers) AS waiver_loss_paisa,
  (SELECT coalesce(sum(settlement_adjustment_paisa),0) FROM stock_deficit_settlements) AS deficit_settlement_adjustment_paisa;

PRAGMA user_version=13;
COMMIT;
