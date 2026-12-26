# Initial shop and register identity

This M1 vertical slice implements the first shop/register identity step after
Admin authentication. References: SPEC SCOPE-01, ACCOUNT-01, LG-11/LG-12 and
OPS-01; DATA_MODEL shop/settings and registers; ARCHITECTURE atomicity, authority,
migrations and persisted data; DESIGN S01–S04/page 45; relevant AC-P-07/11.
It does not complete reviewed account openings or operational shop setup.

## Schema and command

`packages/pos_data/sql/009_shop_setup.sql` adds an immutable singleton
`shop_configuration` and reconciliation view. SQL 001–008 is unchanged. It stores
the shop name, optional phone, register name, fixed single-register identity,
initial Asia/Karachi/PKR/kiryana context, actual cash-account ID, actor, request
and entered time. Versioned edits and other zones/profiles remain later work.

`lib/shop_setup.dart` requires an authenticated active Admin inside the write
transaction. It validates identity lengths, binds a stable request fingerprint
to the actor and full effect, and commits profile, default drawer identity,
request and security audit together. Same request/same effect returns the saved
profile; changed effect or another initial setup fails. SQL also rejects a
non-Admin creator, a non-cash register account and profile mutation/deletion.
Historical profile provenance does not depend on the creator staying active.

For a fresh database, SPEC's default Cash drawer is created as a receive-enabled
account identity. It creates **no opening amount, money event, financial document,
stock, shift, revenue or profit**. When cash identities already exist, the Admin
must select the actual existing drawer; setup never creates a duplicate or
resets its receiving flag/balance. Reviewed monetary openings are the next slice.

The Windows repository uses the existing serial database owner. An Admin missing
the profile is routed to its form after unlock. Other roles receive an Admin
setup notice. Names stay Unicode; initial English strings are externalised.
The saved merchant name appears in the header. The workspace explicitly says
account openings still need review and exposes no prototype money-posting API.

## Additive upgrades and offline recovery codes

`ApplicationDatabase` now supports canonical versions 7/8/9. Fresh v9 and staged
7→9/8→9 upgrades use the same safety-backed generation cutover. The retained
source snapshot and every old table/row are validated before and after cutover.

An upgrade must not revoke a still-unused offline code merely because technical
cutover shares restore machinery. `RestoreRequest.upgradeFrom` identifies the
source version, but the flag alone conveys no trust: before intent and again
before exposing committed data, recovery requires a known source schema, a
strictly newer canonical target and an identical hash over all source tables.
This includes credentials, consumed-code state, sessions, audit and requests.
A candidate from before code consumption therefore fails the preservation proof.
Repair cannot carry this marker; same-version restore cannot pass it.

Only this proven forward upgrade retains the existing external security fence.
Ordinary restore and repair still advance it and revoke pre-existing recovery
codes under approved E-08. The proof is repeated when finishing committed work
after process death. Missing/changed safety material fails closed. This is an
engineering distinction between a record-preserving update and restoration of
older records; no new owner permission or policy approval is inferred.

## Tests and unfinished work

`test/shop_setup_test.dart` exercises actual SQLite/Argon2id, roles and direct-SQL
guards, every exception boundary, immutable provenance, no invented financial
effects, explicit legacy drawer selection and restart/idempotency.
`test/shop_upgrade_test.dart` verifies preserved v8 rows/code scope, ordinary-v9
restore revocation and rejection of a forged upgrade that would revive a spent
code. `test/shop_crash_test.dart` and isolated `shop_worker.dart` terminate real
processes at six setup and twenty upgrade preparation/cutover phases, including
an open DDL transaction. Retry must create one profile/drawer and no money.

Flutter tests exercise the actual repository-to-database setup/reset/restart
path. UI-specific doubles test drawer selection, role routing and keyboard
submission separately. Review renders `test/goldens/shop_setup_light.png` and
`shop_workspace.png` use installed Windows fonts; they are not native hardware
certification. Exact final counts/commands/results are in STATUS.md and evidence.

The subsequent account slice now implements authenticated Admin review of opening limits and each actual account's
opening amount/date/note, with exact paisa, atomic approval consumption/posting,
duplicate-submit/restart and financial reconciliation evidence; see
`ACCOUNT_SETUP_SLICE.md`. No opening is
silently assumed zero. Wider roles/commands, monetary policy setup, other zones,
versioned shop edits, financial UI and device qualification remain unfinished.
