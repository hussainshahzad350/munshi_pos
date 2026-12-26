-- Initial kiryana shop/register identity. No financial opening or movement.
BEGIN IMMEDIATE;
CREATE TABLE shop_configuration (
 id INTEGER PRIMARY KEY CHECK(id=1),
 request_id TEXT NOT NULL UNIQUE REFERENCES auth_requests(id) DEFERRABLE INITIALLY DEFERRED,
 shop_name TEXT NOT NULL CHECK(length(trim(shop_name)) BETWEEN 1 AND 160),
 phone TEXT NOT NULL CHECK(length(phone)<=80),
 register_id TEXT NOT NULL UNIQUE CHECK(register_id='register-1'),
 register_name TEXT NOT NULL CHECK(length(trim(register_name)) BETWEEN 1 AND 80),
 zone TEXT NOT NULL CHECK(zone='Asia/Karachi'),
 currency TEXT NOT NULL CHECK(currency='PKR'),
 profile TEXT NOT NULL CHECK(profile='kiryana'),
 cash_account_id TEXT NOT NULL REFERENCES money_accounts(id),
 created_by TEXT NOT NULL REFERENCES auth_users(id),
 entered_ms INTEGER NOT NULL CHECK(entered_ms>=0)
) STRICT;
CREATE TRIGGER shop_setup_admin BEFORE INSERT ON shop_configuration
 WHEN NOT EXISTS(SELECT 1 FROM auth_users WHERE id=NEW.created_by AND active=1 AND role='admin')
 BEGIN SELECT RAISE(ABORT,'Shop setup requires active Admin'); END;
CREATE TRIGGER shop_setup_cash BEFORE INSERT ON shop_configuration
 WHEN NOT EXISTS(SELECT 1 FROM money_accounts WHERE id=NEW.cash_account_id AND kind='cash')
 BEGIN SELECT RAISE(ABORT,'Register requires a specific cash drawer'); END;
CREATE TRIGGER shop_setup_immutable_update BEFORE UPDATE ON shop_configuration
 BEGIN SELECT RAISE(ABORT,'Initial setup is immutable; versioned changes required'); END;
CREATE TRIGGER shop_setup_immutable_delete BEFORE DELETE ON shop_configuration
 BEGIN SELECT RAISE(ABORT,'Initial setup cannot be deleted'); END;
CREATE VIEW shop_setup_reconciliation AS
 SELECT s.id FROM shop_configuration s
 WHERE NOT EXISTS(SELECT 1 FROM auth_requests r WHERE r.id=s.request_id
   AND r.action='setup_shop' AND r.target_id=s.created_by)
 OR NOT EXISTS(SELECT 1 FROM auth_events a WHERE a.action='shop_setup'
   AND a.actor_id=s.created_by AND a.target_id='1' AND json_valid(a.detail)
   AND json_extract(a.detail,'$.requestId')=s.request_id
   AND json_extract(a.detail,'$.shopName')=s.shop_name
   AND json_extract(a.detail,'$.phone')=s.phone
   AND json_extract(a.detail,'$.registerName')=s.register_name
   AND json_extract(a.detail,'$.cashAccountId')=s.cash_account_id);
PRAGMA user_version=9;
COMMIT;
