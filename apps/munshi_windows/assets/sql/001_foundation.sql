-- Fresh schema v1. Monetary limits match pos_core. Application enables FK per connection.
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA synchronous = FULL;
PRAGMA busy_timeout = 5000;
BEGIN IMMEDIATE;
CREATE TABLE documents (
 id TEXT PRIMARY KEY,
 request_id TEXT NOT NULL UNIQUE,
 kind TEXT NOT NULL CHECK(kind IN ('customer_opening','supplier_opening','account_opening','stock_opening','sale','receipt','correction','test')),
 actor_id TEXT NOT NULL,
 effective_at TEXT NOT NULL,
 entered_at TEXT NOT NULL,
 zone TEXT NOT NULL DEFAULT 'Asia/Karachi',
 reason TEXT NOT NULL,
 reverses_id TEXT UNIQUE REFERENCES documents(id),
 CHECK(reverses_id IS NULL OR reverses_id <> id)
) STRICT;
CREATE TABLE requests (
 id TEXT PRIMARY KEY REFERENCES documents(request_id) DEFERRABLE INITIALLY DEFERRED,
 canonical_payload TEXT NOT NULL,
 result_id TEXT NOT NULL UNIQUE REFERENCES documents(id)
) STRICT;
CREATE TABLE parties (
 id TEXT PRIMARY KEY,
 kind TEXT NOT NULL CHECK(kind IN ('customer','supplier')),
 name TEXT NOT NULL
) STRICT;
CREATE TABLE money_accounts (
 id TEXT PRIMARY KEY,
 name TEXT NOT NULL,
 kind TEXT NOT NULL CHECK(kind IN ('cash','bank','wallet')),
 receive_enabled INTEGER NOT NULL CHECK(receive_enabled IN (0,1))
) STRICT;
CREATE TABLE products (
 id TEXT PRIMARY KEY,
 name TEXT NOT NULL,
 base_unit TEXT NOT NULL CHECK(base_unit IN ('pc','g','ml'))
) STRICT;
CREATE TABLE party_entries (
 id TEXT PRIMARY KEY,
 document_id TEXT NOT NULL REFERENCES documents(id),
 party_id TEXT NOT NULL REFERENCES parties(id),
 role TEXT NOT NULL CHECK(role IN ('opening','charge','receipt','return','waiver','correction')),
 amount_paisa INTEGER NOT NULL CHECK(abs(amount_paisa) <= 1000000000000),
 UNIQUE(document_id,party_id,role)
) STRICT;
CREATE UNIQUE INDEX one_party_opening ON party_entries(party_id) WHERE role='opening';
CREATE INDEX party_history ON party_entries(party_id,document_id);
CREATE TABLE money_events (
 id TEXT PRIMARY KEY,
 document_id TEXT NOT NULL REFERENCES documents(id),
 role TEXT NOT NULL,
 account_id TEXT NOT NULL REFERENCES money_accounts(id),
 amount_paisa INTEGER NOT NULL CHECK(abs(amount_paisa) <= 1000000000000),
 UNIQUE(document_id,role,account_id)
) STRICT;
CREATE TABLE account_openings (
 account_id TEXT PRIMARY KEY REFERENCES money_accounts(id),
 document_id TEXT NOT NULL UNIQUE REFERENCES documents(id),
 amount_paisa INTEGER NOT NULL CHECK(abs(amount_paisa) <= 1000000000000)
) STRICT;
CREATE TABLE stock_movements (
 id TEXT PRIMARY KEY,
 document_id TEXT NOT NULL REFERENCES documents(id),
 product_id TEXT NOT NULL REFERENCES products(id),
 bucket TEXT NOT NULL CHECK(bucket IN ('saleable','quarantine')),
 role TEXT NOT NULL,
 quantity_base INTEGER NOT NULL CHECK(abs(quantity_base) <= 1000000000),
 value_paisa INTEGER NOT NULL CHECK(abs(value_paisa) <= 1000000000000),
 UNIQUE(document_id,product_id,bucket,role)
) STRICT;
CREATE INDEX stock_history ON stock_movements(product_id,bucket);
CREATE TABLE stock_balances (
 product_id TEXT NOT NULL REFERENCES products(id),
 bucket TEXT NOT NULL CHECK(bucket IN ('saleable','quarantine')),
 quantity_base INTEGER NOT NULL CHECK(quantity_base BETWEEN 0 AND 1000000000),
 value_paisa INTEGER NOT NULL CHECK(value_paisa BETWEEN 0 AND 1000000000000),
 PRIMARY KEY(product_id,bucket),
 CHECK(quantity_base <> 0 OR value_paisa = 0)
) STRICT;
CREATE TABLE audit_events (
 id TEXT PRIMARY KEY,
 document_id TEXT NOT NULL REFERENCES documents(id),
 actor_id TEXT NOT NULL,
 action TEXT NOT NULL,
 reason TEXT NOT NULL
) STRICT;
CREATE VIEW expected_money AS
 SELECT a.id account_id, coalesce(o.amount_paisa,0) +
 coalesce((SELECT sum(e.amount_paisa) FROM money_events e WHERE e.account_id=a.id),0) balance_paisa
 FROM money_accounts a LEFT JOIN account_openings o ON o.account_id=a.id;
CREATE VIEW party_balances AS
 SELECT p.id party_id, coalesce(sum(e.amount_paisa),0) balance_paisa
 FROM parties p LEFT JOIN party_entries e ON e.party_id=p.id GROUP BY p.id;
-- UNION keys detects missing cache AND orphan cache, including zero valued movement keys.
CREATE VIEW stock_reconciliation AS
 WITH movement AS (
 SELECT product_id,bucket,sum(quantity_base) quantity_base,sum(value_paisa) value_paisa
 FROM stock_movements GROUP BY product_id,bucket
 ), keys AS (
 SELECT product_id,bucket FROM movement UNION SELECT product_id,bucket FROM stock_balances
 ) SELECT k.product_id,k.bucket,m.quantity_base expected_quantity,m.value_paisa expected_value,
 b.quantity_base cached_quantity,b.value_paisa cached_value
 FROM keys k LEFT JOIN movement m USING(product_id,bucket)
 LEFT JOIN stock_balances b USING(product_id,bucket)
 WHERE m.product_id IS NULL OR b.product_id IS NULL OR
 m.quantity_base <> b.quantity_base OR m.value_paisa <> b.value_paisa;
CREATE TRIGGER customer_opening_nonnegative BEFORE INSERT ON party_entries
 WHEN NEW.role='opening' AND NEW.amount_paisa < 0 AND
 (SELECT kind FROM parties WHERE id=NEW.party_id)='customer'
 BEGIN SELECT RAISE(ABORT,'Customer advance forbidden'); END;
CREATE TRIGGER party_opening_source BEFORE INSERT ON party_entries
 WHEN NEW.role='opening' AND (SELECT kind FROM documents WHERE id=NEW.document_id) <>
 (SELECT kind || '_opening' FROM parties WHERE id=NEW.party_id)
 BEGIN SELECT RAISE(ABORT,'Opening source mismatch'); END;
CREATE TRIGGER opening_money_guard BEFORE INSERT ON money_events
 WHEN (SELECT kind FROM documents WHERE id=NEW.document_id) IN ('customer_opening','supplier_opening','account_opening','stock_opening')
 BEGIN SELECT RAISE(ABORT,'Opening cannot create money movement'); END;
CREATE TRIGGER opening_stock_guard BEFORE INSERT ON stock_movements
 WHEN (SELECT kind FROM documents WHERE id=NEW.document_id) IN ('customer_opening','supplier_opening','account_opening')
 BEGIN SELECT RAISE(ABORT,'Opening cannot create stock'); END;
CREATE TRIGGER account_opening_source BEFORE INSERT ON account_openings
 WHEN (SELECT kind FROM documents WHERE id=NEW.document_id) <> 'account_opening'
 BEGIN SELECT RAISE(ABORT,'Account opening source mismatch'); END;
CREATE TRIGGER product_base_unit_guard BEFORE UPDATE OF base_unit ON products
 WHEN EXISTS(SELECT 1 FROM stock_movements WHERE product_id=OLD.id)
 BEGIN SELECT RAISE(ABORT,'Used base unit is immutable'); END;
-- No UPDATE lifecycle escape hatch. Corrections append linked documents.
CREATE TRIGGER documents_no_update BEFORE UPDATE ON documents BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER documents_no_delete BEFORE DELETE ON documents BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER requests_no_update BEFORE UPDATE ON requests BEGIN SELECT RAISE(ABORT,'Request immutable'); END;
CREATE TRIGGER requests_no_delete BEFORE DELETE ON requests BEGIN SELECT RAISE(ABORT,'Request immutable'); END;
CREATE TRIGGER party_no_update BEFORE UPDATE ON party_entries BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER party_no_delete BEFORE DELETE ON party_entries BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER money_no_update BEFORE UPDATE ON money_events BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER money_no_delete BEFORE DELETE ON money_events BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER opening_no_update BEFORE UPDATE ON account_openings BEGIN SELECT RAISE(ABORT,'Opening immutable'); END;
CREATE TRIGGER opening_no_delete BEFORE DELETE ON account_openings BEGIN SELECT RAISE(ABORT,'Opening immutable'); END;
CREATE TRIGGER stock_no_update BEFORE UPDATE ON stock_movements BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER stock_no_delete BEFORE DELETE ON stock_movements BEGIN SELECT RAISE(ABORT,'Posted history immutable'); END;
CREATE TRIGGER audit_no_update BEFORE UPDATE ON audit_events BEGIN SELECT RAISE(ABORT,'Audit immutable'); END;
CREATE TRIGGER audit_no_delete BEFORE DELETE ON audit_events BEGIN SELECT RAISE(ABORT,'Audit immutable'); END;
PRAGMA user_version = 1;
COMMIT;
