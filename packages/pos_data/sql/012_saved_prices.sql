-- Explicit future selling prices; never infer historical prices or valuation.
BEGIN IMMEDIATE;
CREATE TABLE product_price_changes (
 request_id TEXT PRIMARY KEY REFERENCES auth_requests(id) DEFERRABLE INITIALLY DEFERRED,
 product_id TEXT NOT NULL REFERENCES products(id),
 revision INTEGER NOT NULL CHECK(revision>=1),
 previous_request_id TEXT UNIQUE REFERENCES product_price_changes(request_id),
 product_name TEXT NOT NULL,
 product_base_unit TEXT NOT NULL CHECK(product_base_unit IN ('pc','g','ml')),
 old_rate_paisa INTEGER CHECK(old_rate_paisa BETWEEN 1 AND 1000000000000),
 old_unit TEXT CHECK(old_unit IN ('pc','g','kg','ml','L')),
 rate_paisa INTEGER NOT NULL CHECK(rate_paisa BETWEEN 1 AND 1000000000000),
 unit TEXT NOT NULL CHECK(unit IN ('pc','g','kg','ml','L')),
 base_per_unit INTEGER NOT NULL CHECK((unit IN ('kg','L') AND base_per_unit=1000) OR (unit IN ('pc','g','ml') AND base_per_unit=1)),
 actor_id TEXT NOT NULL REFERENCES auth_users(id),
 reason TEXT NOT NULL CHECK(length(trim(reason)) BETWEEN 1 AND 500),
 entered_ms INTEGER NOT NULL CHECK(entered_ms>=0),
 UNIQUE(product_id,revision),
 CHECK((previous_request_id IS NULL AND revision=1 AND old_rate_paisa IS NULL AND old_unit IS NULL)
 OR (previous_request_id IS NOT NULL AND revision>1 AND old_rate_paisa IS NOT NULL AND old_unit IS NOT NULL))
) STRICT;
CREATE TRIGGER saved_price_sequence BEFORE INSERT ON product_price_changes
 WHEN NEW.revision<>coalesce((SELECT max(revision)+1 FROM product_price_changes WHERE product_id=NEW.product_id),1)
 OR NEW.previous_request_id IS NOT (SELECT request_id FROM product_price_changes WHERE product_id=NEW.product_id ORDER BY revision DESC LIMIT 1)
 OR NEW.old_rate_paisa IS NOT (SELECT rate_paisa FROM product_price_changes WHERE request_id=NEW.previous_request_id)
 OR NEW.old_unit IS NOT (SELECT unit FROM product_price_changes WHERE request_id=NEW.previous_request_id)
 OR NEW.entered_ms<coalesce((SELECT max(entered_ms) FROM product_price_changes WHERE product_id=NEW.product_id),0)
 BEGIN SELECT RAISE(ABORT,'Saved price review is stale or chain is invalid'); END;
CREATE TRIGGER saved_price_identity BEFORE INSERT ON product_price_changes
 WHEN NOT EXISTS(SELECT 1 FROM products WHERE id=NEW.product_id AND name=NEW.product_name AND base_unit=NEW.product_base_unit)
 OR NEW.product_base_unit<>CASE NEW.unit WHEN 'kg' THEN 'g' WHEN 'L' THEN 'ml' ELSE NEW.unit END
 OR NOT EXISTS(SELECT 1 FROM auth_users WHERE id=NEW.actor_id AND active=1 AND role IN ('admin','manager'))
 BEGIN SELECT RAISE(ABORT,'Saved price identity/unit/authority rejected'); END;
CREATE TRIGGER saved_price_no_update BEFORE UPDATE ON product_price_changes BEGIN SELECT RAISE(ABORT,'Saved price history immutable'); END;
CREATE TRIGGER saved_price_no_delete BEFORE DELETE ON product_price_changes BEGIN SELECT RAISE(ABORT,'Saved price history immutable'); END;
CREATE TRIGGER saved_price_base_guard BEFORE UPDATE OF base_unit ON products
 WHEN NEW.base_unit<>OLD.base_unit AND EXISTS(SELECT 1 FROM product_price_changes WHERE product_id=OLD.id)
 BEGIN SELECT RAISE(ABORT,'Priced base unit is immutable'); END;
CREATE VIEW current_product_prices AS SELECT p.* FROM product_price_changes p
 WHERE NOT EXISTS(SELECT 1 FROM product_price_changes n WHERE n.product_id=p.product_id AND n.revision>p.revision);
CREATE VIEW saved_price_reconciliation AS
 SELECT p.request_id FROM product_price_changes p
 WHERE NOT EXISTS(SELECT 1 FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.actor_id=r.target_id AND e.action=r.action
 WHERE r.id=p.request_id AND r.action='saved_price' AND r.target_id=p.actor_id AND json_valid(e.detail)
 AND json_extract(e.detail,'$.productId')=p.product_id AND json_extract(e.detail,'$.ratePaisa')=p.rate_paisa
 AND json_extract(e.detail,'$.unit')=p.unit AND json_extract(e.detail,'$.reason')=p.reason
 AND json_extract(e.detail,'$.expectedRevision')=p.revision-1)
 OR (SELECT count(*) FROM auth_events e WHERE e.target_id=p.request_id AND e.action='saved_price')<>1;
PRAGMA user_version=12;
COMMIT;
