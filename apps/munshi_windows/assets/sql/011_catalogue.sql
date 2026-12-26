-- Additive catalogue identities. No legacy classification or barcode inferred.
BEGIN IMMEDIATE;
CREATE TABLE catalogue_categories (
 id TEXT PRIMARY KEY,
 name TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK(length(trim(name)) BETWEEN 1 AND 160),
 request_id TEXT NOT NULL UNIQUE REFERENCES auth_requests(id) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TABLE product_categories (
 product_id TEXT PRIMARY KEY REFERENCES products(id),
 category_id TEXT NOT NULL REFERENCES catalogue_categories(id),
 request_id TEXT NOT NULL UNIQUE REFERENCES auth_requests(id) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TABLE product_barcodes (
 barcode TEXT PRIMARY KEY CHECK(length(barcode) BETWEEN 1 AND 128 AND instr(barcode,char(0))=0 AND barcode NOT GLOB '*[^!-~]*'),
 product_id TEXT NOT NULL REFERENCES products(id),
 request_id TEXT NOT NULL UNIQUE REFERENCES auth_requests(id) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE INDEX catalogue_barcode_product ON product_barcodes(product_id,barcode);
CREATE INDEX catalogue_category_products ON product_categories(category_id,product_id);
CREATE TRIGGER catalogue_category_no_update BEFORE UPDATE ON catalogue_categories BEGIN SELECT RAISE(ABORT,'Category identity immutable'); END;
CREATE TRIGGER catalogue_category_no_delete BEFORE DELETE ON catalogue_categories BEGIN SELECT RAISE(ABORT,'Category history immutable'); END;
CREATE TRIGGER catalogue_group_no_update BEFORE UPDATE ON product_categories BEGIN SELECT RAISE(ABORT,'Category reassignment unavailable'); END;
CREATE TRIGGER catalogue_group_no_delete BEFORE DELETE ON product_categories BEGIN SELECT RAISE(ABORT,'Category history immutable'); END;
CREATE TRIGGER catalogue_barcode_no_update BEFORE UPDATE ON product_barcodes BEGIN SELECT RAISE(ABORT,'Barcode reassignment unavailable'); END;
CREATE TRIGGER catalogue_barcode_no_delete BEFORE DELETE ON product_barcodes BEGIN SELECT RAISE(ABORT,'Barcode history immutable'); END;
CREATE VIEW catalogue_reconciliation AS
 SELECT 'category' problem,id identity FROM catalogue_categories c
 WHERE NOT EXISTS(SELECT 1 FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action=r.action AND e.actor_id=r.target_id
 WHERE r.id=c.request_id AND r.action='catalogue_category' AND json_valid(e.detail)
 AND json_extract(e.detail,'$.requestId')||':save'=r.id AND json_extract(e.detail,'$.kind')='category'
 AND json_extract(e.detail,'$.value')=c.name COLLATE BINARY AND json_extract(e.detail,'$.productId') IS NULL)
 OR (SELECT count(*) FROM auth_events e WHERE e.action='catalogue_category' AND e.target_id=c.request_id)<>1
 UNION ALL SELECT 'group',product_id FROM product_categories c
 WHERE NOT EXISTS(SELECT 1 FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action=r.action AND e.actor_id=r.target_id
 WHERE r.id=c.request_id AND r.action='catalogue_group' AND json_valid(e.detail)
 AND json_extract(e.detail,'$.requestId')||':save'=r.id AND json_extract(e.detail,'$.kind')='group'
 AND json_extract(e.detail,'$.value')=c.category_id AND json_extract(e.detail,'$.productId')=c.product_id)
 OR (SELECT count(*) FROM auth_events e WHERE e.action='catalogue_group' AND e.target_id=c.request_id)<>1
 UNION ALL SELECT 'barcode',barcode FROM product_barcodes c
 WHERE NOT EXISTS(SELECT 1 FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action=r.action AND e.actor_id=r.target_id
 WHERE r.id=c.request_id AND r.action='catalogue_barcode' AND json_valid(e.detail)
 AND json_extract(e.detail,'$.requestId')||':save'=r.id AND json_extract(e.detail,'$.kind')='barcode'
 AND json_extract(e.detail,'$.value')=c.barcode AND json_extract(e.detail,'$.productId')=c.product_id)
 OR (SELECT count(*) FROM auth_events e WHERE e.action='catalogue_barcode' AND e.target_id=c.request_id)<>1;
PRAGMA user_version=11;
COMMIT;
