-- Empty, locked authentication foundation. No historical financial rows change.
BEGIN IMMEDIATE;
CREATE TABLE auth_state (
 id INTEGER PRIMARY KEY CHECK(id=1),
 security_revision INTEGER NOT NULL DEFAULT 0 CHECK(security_revision>=0),
 financial_revision INTEGER NOT NULL DEFAULT 0 CHECK(financial_revision>=0),
 clock_highwater_ms INTEGER NOT NULL DEFAULT 0 CHECK(clock_highwater_ms>=0)
) STRICT;
INSERT INTO auth_state(id,financial_revision) SELECT 1,count(*) FROM documents;
CREATE TABLE auth_users (
 id TEXT PRIMARY KEY,
 username TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK(length(username) BETWEEN 1 AND 80),
 display_name TEXT NOT NULL CHECK(length(trim(display_name))>0),
 role TEXT NOT NULL CHECK(role IN ('admin','manager','cashier')),
 active INTEGER NOT NULL CHECK(active IN (0,1)),
 credential_revision INTEGER NOT NULL CHECK(credential_revision>=1),
 algorithm TEXT NOT NULL CHECK(algorithm='argon2id-v19-m19456-t2-p1-l32'),
 salt TEXT NOT NULL CHECK(length(salt)=32),
 verifier TEXT NOT NULL CHECK(length(verifier)=64),
 failed_attempts INTEGER NOT NULL DEFAULT 0 CHECK(failed_attempts BETWEEN 0 AND 5),
 locked_until_ms INTEGER NOT NULL DEFAULT 0 CHECK(locked_until_ms>=0)
) STRICT;
CREATE TABLE auth_grants (
 role TEXT NOT NULL CHECK(role IN ('admin','manager','cashier')),
 action TEXT NOT NULL,
 max_paisa INTEGER NOT NULL CHECK(max_paisa BETWEEN 0 AND 1000000000000),
 reviewed_by TEXT NOT NULL REFERENCES auth_users(id),
 revision INTEGER NOT NULL CHECK(revision>=1),
 PRIMARY KEY(role,action)
) STRICT;
CREATE TABLE auth_sessions (
 token_hash TEXT PRIMARY KEY CHECK(length(token_hash)=64),
 user_id TEXT NOT NULL REFERENCES auth_users(id),
 credential_revision INTEGER NOT NULL,
 process_id TEXT NOT NULL,
 expires_ms INTEGER NOT NULL CHECK(expires_ms>0),
 revoked INTEGER NOT NULL DEFAULT 0 CHECK(revoked IN (0,1))
) STRICT;
CREATE TABLE auth_approvals (
 token_hash TEXT PRIMARY KEY CHECK(length(token_hash)=64),
 actor_id TEXT NOT NULL REFERENCES auth_users(id),
 actor_session_hash TEXT NOT NULL REFERENCES auth_sessions(token_hash),
 approver_id TEXT NOT NULL REFERENCES auth_users(id),
 request_id TEXT NOT NULL,
 action TEXT NOT NULL,
 payload TEXT NOT NULL CHECK(json_valid(payload)),
 financial_revision INTEGER NOT NULL,
 security_revision INTEGER NOT NULL,
 expires_ms INTEGER NOT NULL CHECK(expires_ms>0),
 consumed_document_id TEXT UNIQUE REFERENCES documents(id) DEFERRABLE INITIALLY DEFERRED
) STRICT;
CREATE TABLE auth_events (
 id INTEGER PRIMARY KEY,
 entered_ms INTEGER NOT NULL CHECK(entered_ms>=0),
 actor_id TEXT REFERENCES auth_users(id),
 action TEXT NOT NULL,
 target_id TEXT,
 detail TEXT NOT NULL
) STRICT;
CREATE TABLE auth_requests (
 id TEXT PRIMARY KEY,
 action TEXT NOT NULL,
 target_id TEXT NOT NULL REFERENCES auth_users(id),
 fingerprint TEXT NOT NULL CHECK(length(fingerprint)=64)
) STRICT;
CREATE TABLE auth_recovery_codes (
 code_hash TEXT PRIMARY KEY CHECK(length(code_hash)=64),
 user_id TEXT NOT NULL REFERENCES auth_users(id),
 request_id TEXT NOT NULL UNIQUE REFERENCES auth_requests(id) DEFERRABLE INITIALLY DEFERRED,
 generation INTEGER NOT NULL CHECK(generation>=1),
 created_ms INTEGER NOT NULL CHECK(created_ms>=0),
 security_generation TEXT NOT NULL CHECK(length(security_generation)=64),
 consumed_ms INTEGER CHECK(consumed_ms>=created_ms),
 revoked INTEGER NOT NULL DEFAULT 0 CHECK(revoked IN (0,1)),
 UNIQUE(user_id,generation)
) STRICT;
CREATE UNIQUE INDEX auth_one_live_recovery ON auth_recovery_codes(user_id) WHERE consumed_ms IS NULL AND revoked=0;
CREATE TRIGGER auth_recovery_no_delete BEFORE DELETE ON auth_recovery_codes BEGIN SELECT RAISE(ABORT,'Recovery history immutable'); END;
CREATE TRIGGER auth_recovery_one_use BEFORE UPDATE ON auth_recovery_codes
 WHEN OLD.consumed_ms IS NOT NULL OR OLD.revoked=1
 OR NEW.code_hash<>OLD.code_hash OR NEW.user_id<>OLD.user_id OR NEW.request_id<>OLD.request_id
 OR NEW.generation<>OLD.generation OR NEW.created_ms<>OLD.created_ms
 OR NEW.security_generation<>OLD.security_generation
 OR NOT ((NEW.consumed_ms IS NOT NULL AND NEW.revoked=0) OR (NEW.consumed_ms IS NULL AND NEW.revoked=1))
 BEGIN SELECT RAISE(ABORT,'Recovery code may only be consumed or revoked once'); END;
CREATE TRIGGER auth_request_no_update BEFORE UPDATE ON auth_requests BEGIN SELECT RAISE(ABORT,'Security request immutable'); END;
CREATE TRIGGER auth_request_no_delete BEFORE DELETE ON auth_requests BEGIN SELECT RAISE(ABORT,'Security request immutable'); END;
CREATE TRIGGER auth_first_admin BEFORE INSERT ON auth_users
 WHEN NOT EXISTS(SELECT 1 FROM auth_users) AND (NEW.role<>'admin' OR NEW.active<>1)
 BEGIN SELECT RAISE(ABORT,'First user must be active Admin'); END;
CREATE TRIGGER auth_credential_revision BEFORE UPDATE OF salt,verifier,algorithm ON auth_users
 WHEN (NEW.salt<>OLD.salt OR NEW.verifier<>OLD.verifier OR NEW.algorithm<>OLD.algorithm) AND NEW.credential_revision<=OLD.credential_revision
 BEGIN SELECT RAISE(ABORT,'Credential revision must advance'); END;
CREATE TRIGGER auth_grant_review_insert BEFORE INSERT ON auth_grants
 WHEN NOT EXISTS(SELECT 1 FROM auth_users WHERE id=NEW.reviewed_by AND active=1 AND role='admin')
 BEGIN SELECT RAISE(ABORT,'Active Admin policy review required'); END;
CREATE TRIGGER auth_grant_review_update BEFORE UPDATE ON auth_grants
 WHEN NOT EXISTS(SELECT 1 FROM auth_users WHERE id=NEW.reviewed_by AND active=1 AND role='admin') OR NEW.revision<=OLD.revision
 BEGIN SELECT RAISE(ABORT,'Active Admin review and new policy revision required'); END;
CREATE TRIGGER auth_event_no_update BEFORE UPDATE ON auth_events BEGIN SELECT RAISE(ABORT,'Security audit immutable'); END;
CREATE TRIGGER auth_event_no_delete BEFORE DELETE ON auth_events BEGIN SELECT RAISE(ABORT,'Security audit immutable'); END;
CREATE TRIGGER auth_users_no_delete BEFORE DELETE ON auth_users BEGIN SELECT RAISE(ABORT,'Deactivate users; no deletion'); END;
CREATE TRIGGER auth_last_admin BEFORE UPDATE OF active,role ON auth_users
 WHEN OLD.active=1 AND OLD.role='admin' AND (NEW.active=0 OR NEW.role<>'admin')
 AND (SELECT count(*) FROM auth_users WHERE active=1 AND role='admin')<=1
 BEGIN SELECT RAISE(ABORT,'Last active Admin protected'); END;
CREATE TRIGGER auth_user_insert AFTER INSERT ON auth_users BEGIN UPDATE auth_state SET security_revision=security_revision+1 WHERE id=1; END;
CREATE TRIGGER auth_user_change AFTER UPDATE OF active,role,credential_revision ON auth_users BEGIN UPDATE auth_state SET security_revision=security_revision+1 WHERE id=1; END;
CREATE TRIGGER auth_user_session_revoke AFTER UPDATE OF active,role,credential_revision ON auth_users
 WHEN NEW.active<>OLD.active OR NEW.role<>OLD.role OR NEW.credential_revision<>OLD.credential_revision
 BEGIN UPDATE auth_sessions SET revoked=1 WHERE user_id=NEW.id; END;
CREATE TRIGGER auth_grant_insert AFTER INSERT ON auth_grants BEGIN UPDATE auth_state SET security_revision=security_revision+1 WHERE id=1; END;
CREATE TRIGGER auth_grant_update AFTER UPDATE ON auth_grants BEGIN UPDATE auth_state SET security_revision=security_revision+1 WHERE id=1; END;
CREATE TRIGGER auth_grant_delete AFTER DELETE ON auth_grants BEGIN UPDATE auth_state SET security_revision=security_revision+1 WHERE id=1; END;
CREATE TRIGGER auth_financial_change AFTER INSERT ON documents BEGIN UPDATE auth_state SET financial_revision=financial_revision+1 WHERE id=1; END;
CREATE TRIGGER auth_approval_no_delete BEFORE DELETE ON auth_approvals BEGIN SELECT RAISE(ABORT,'Approval history immutable'); END;
CREATE TRIGGER auth_approval_one_use BEFORE UPDATE ON auth_approvals
 WHEN OLD.consumed_document_id IS NOT NULL OR NEW.consumed_document_id IS NULL
 OR NEW.token_hash<>OLD.token_hash OR NEW.actor_id<>OLD.actor_id OR NEW.approver_id<>OLD.approver_id
 OR NEW.actor_session_hash<>OLD.actor_session_hash OR NEW.request_id<>OLD.request_id
 OR NEW.action<>OLD.action OR NEW.payload<>OLD.payload OR NEW.financial_revision<>OLD.financial_revision
 OR NEW.security_revision<>OLD.security_revision OR NEW.expires_ms<>OLD.expires_ms
 BEGIN SELECT RAISE(ABORT,'Approval may only be consumed once'); END;
CREATE VIEW auth_reconciliation AS
 SELECT 'state' problem WHERE (SELECT count(*) FROM auth_state)<>1
 UNION SELECT 'last_admin' WHERE EXISTS(SELECT 1 FROM auth_users) AND NOT EXISTS(SELECT 1 FROM auth_users WHERE active=1 AND role='admin')
 UNION SELECT 'financial_revision' WHERE (SELECT financial_revision FROM auth_state WHERE id=1)<>(SELECT count(*) FROM documents);
PRAGMA user_version=8;
COMMIT;
