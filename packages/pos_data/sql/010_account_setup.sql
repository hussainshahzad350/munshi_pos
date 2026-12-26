-- Protected original account openings; no money movements are fabricated.
BEGIN IMMEDIATE;
CREATE INDEX auth_events_action ON auth_events(action,id);
CREATE TABLE money_account_metadata (
 account_id TEXT PRIMARY KEY REFERENCES money_accounts(id),
 provider TEXT NOT NULL CHECK(length(provider)<=80),
 created_by TEXT NOT NULL REFERENCES auth_users(id),
 request_id TEXT NOT NULL UNIQUE REFERENCES requests(id) DEFERRABLE INITIALLY DEFERRED,
 entered_ms INTEGER NOT NULL CHECK(entered_ms>=0)
) STRICT;
CREATE TRIGGER account_metadata_admin BEFORE INSERT ON money_account_metadata
 WHEN NOT EXISTS(SELECT 1 FROM auth_users WHERE id=NEW.created_by AND active=1 AND role='admin')
 BEGIN SELECT RAISE(ABORT,'Account management requires active Admin'); END;
CREATE TRIGGER account_metadata_provider BEFORE INSERT ON money_account_metadata
 WHEN (SELECT kind FROM money_accounts WHERE id=NEW.account_id) IN ('bank','wallet') AND length(trim(NEW.provider))=0
 BEGIN SELECT RAISE(ABORT,'Named electronic provider required'); END;
CREATE TRIGGER account_metadata_no_update BEFORE UPDATE ON money_account_metadata
 BEGIN SELECT RAISE(ABORT,'Initial account metadata is immutable'); END;
CREATE TRIGGER account_metadata_no_delete BEFORE DELETE ON money_account_metadata
 BEGIN SELECT RAISE(ABORT,'Initial account metadata cannot be deleted'); END;
CREATE TABLE account_setup_openings (
 document_id TEXT PRIMARY KEY REFERENCES documents(id),
 account_id TEXT NOT NULL UNIQUE REFERENCES money_accounts(id),
 approval_hash TEXT NOT NULL UNIQUE REFERENCES auth_approvals(token_hash),
 note TEXT NOT NULL CHECK(length(trim(note)) BETWEEN 1 AND 1000),
 account_name TEXT NOT NULL,
 account_kind TEXT NOT NULL CHECK(account_kind IN ('cash','bank','wallet')),
 provider TEXT NOT NULL,
 receive_enabled INTEGER NOT NULL CHECK(receive_enabled IN (0,1)),
 reviewed_max_paisa INTEGER NOT NULL CHECK(reviewed_max_paisa BETWEEN 0 AND 1000000000000),
 policy_revision INTEGER NOT NULL CHECK(policy_revision>=1),
 canonical_payload TEXT NOT NULL CHECK(json_valid(canonical_payload))
) STRICT;
CREATE TRIGGER account_setup_opening_no_update BEFORE UPDATE ON account_setup_openings
 BEGIN SELECT RAISE(ABORT,'Opening review immutable'); END;
CREATE TRIGGER account_setup_opening_no_delete BEFORE DELETE ON account_setup_openings
 BEGIN SELECT RAISE(ABORT,'Opening review cannot be deleted'); END;
CREATE VIEW account_setup_reconciliation AS
 SELECT s.document_id FROM account_setup_openings s
 LEFT JOIN documents d ON d.id=s.document_id
 LEFT JOIN account_openings o ON o.document_id=s.document_id
 LEFT JOIN auth_approvals a ON a.token_hash=s.approval_hash
 LEFT JOIN money_account_metadata m ON m.account_id=s.account_id
 WHERE d.kind<>'account_opening' OR o.document_id IS NULL OR m.account_id IS NULL
 OR o.account_id<>s.account_id OR o.amount_paisa<0 OR o.amount_paisa>s.reviewed_max_paisa
 OR a.consumed_document_id IS NULL OR a.consumed_document_id<>s.document_id
 OR a.action<>'account_opening' OR a.actor_id<>d.actor_id OR a.approver_id<>d.actor_id
 OR a.request_id<>d.request_id OR a.payload<>s.canonical_payload
 OR d.reason<>s.note OR m.request_id<>d.request_id OR m.created_by<>d.actor_id OR m.provider<>s.provider
 OR json_extract(s.canonical_payload,'$.actorId') IS NOT d.actor_id
 OR json_extract(s.canonical_payload,'$.requestId') IS NOT d.request_id
 OR json_extract(s.canonical_payload,'$.date') IS NOT d.effective_at
 OR json_extract(s.canonical_payload,'$.account.id') IS NOT s.account_id
 OR json_extract(s.canonical_payload,'$.account.name') IS NOT s.account_name
 OR json_extract(s.canonical_payload,'$.account.kind') IS NOT s.account_kind
 OR json_extract(s.canonical_payload,'$.account.provider') IS NOT s.provider
 OR json_extract(s.canonical_payload,'$.account.receiveEnabled') IS NOT s.receive_enabled
 OR json_extract(s.canonical_payload,'$.opening.amountPaisa') IS NOT o.amount_paisa
 OR json_extract(s.canonical_payload,'$.opening.note') IS NOT s.note
 OR NOT EXISTS(SELECT 1 FROM auth_events e WHERE e.action='review_opening_limit'
   AND json_extract(CASE WHEN json_valid(e.detail) THEN e.detail ELSE '{}' END,'$.revision')=s.policy_revision
   AND json_extract(CASE WHEN json_valid(e.detail) THEN e.detail ELSE '{}' END,'$.maximumPaisa')=s.reviewed_max_paisa);
PRAGMA user_version=10;
COMMIT;
