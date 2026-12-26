# Authentication, upgrade and offline Admin recovery

This partial M1 slice implements SPEC LG-09, LG-11/LG-12 and OPS-01,
ARCHITECTURE credentials/action-bound approvals/migrations, AC-LG-10 and relevant
AC-P-07/11 gates. It is an application/database implementation, without a Windows
interface or a claim that every financial action has production permissions.

`packages/pos_data/sql/008_authentication.sql` adds users, reviewed grants,
sessions, approvals, immutable security requests/events and hashed recovery codes.
No users or financial limits are pre-granted. SQL 001–007 is unchanged.

## Upgrade and version boundaries

`schema_upgrade.dart` takes a verified v7 safety snapshot, applies v8 to a staged
copy, checks canonical schema/reconciliation and proves that every pre-existing
table retains exactly its rows. It publishes a validated plan before recoverable
generation cutover. `application_database.dart` recovers pending work before
opening the application database. Interrupted DDL is tested in a real child
process. A terminal rollback requires an explicit upgrade retry.

Recovery adapters recognize application-owned canonical v7/v8 definitions;
unknown or altered schemas fail closed. Old v7 backups remain valid rollback
material. Ordinary restore into a v8 application still requires a v8 candidate;
automatic conversion of an arbitrarily selected old backup is unfinished.

## Credentials and the protected waiver

`credentials.dart` uses pinned Apache-2.0 `cryptography: 2.9.0` Argon2id,
19,456 KiB memory, two iterations, parallelism one, 32-byte output and independent
16-byte CSPRNG salts. Hashing runs in an isolate. Library constant-time equality
compares verifiers. No custom password KDF is used. Official API references:
[package](https://pub.dev/packages/cryptography/versions/2.9.0) and
[Argon2id](https://pub.dev/documentation/cryptography/2.9.0/cryptography/Argon2id-class.html).

PINs contain 6–12 digits. Five failures lock an account for 60 seconds; counters
persist. Sessions idle-lock after five minutes and bind to process and database
connection nonces. Monotonic elapsed time plus persisted clock high-water avoids
extending security timers by moving the wall clock backward. Credential changes
and deactivation revoke sessions; reactivation cannot revive them. SQL protects
the last active Admin. PINs and bearer tokens are not stored as plaintext.

`authentication.dart` exposes a protected customer-waiver slice. An Admin reviews
explicit role caps; no illustrative cap becomes a default. A fresh Manager/Admin
PIN authorizes the exact actor session, request and effect, bounded inclusively
by the reviewed cap and live dues. Approval expires after 30 seconds and binds
financial/security revisions. The coarse financial revision conservatively
invalidates approval after any intervening document. Approval consumption,
noncash waiver, loss, audit and request commit in the same SQLite transaction.
An exact committed retry authenticates the actor and returns the saved result.
Other low-level financial writers still use prototype authority callbacks;
they must receive protected action facades before production UI exposure.

## Owner-approved recovery: E-07 and E-08

`AdminSetupResult.recoveryCode` returns a 256-bit offline code once, after the
initial Admin setup commits. Only its SHA-256 hash is retained. An exact setup
retry returns no plaintext code. A signed-in Admin can issue a replacement with
a fresh PIN challenge; rotation revokes the prior unused code. Lost display
requires authenticated rotation rather than redisplaying a stored secret.

`admin_recovery.dart` accepts a code only for its named, currently active Admin.
It changes no roles or activation state. PIN reset, credential revision, global
session revocation, approval invalidation, code consumption, immutable request
and audit commit atomically. Exact lost-response retry verifies the new PIN and
returns the same result; a new request cannot reuse the spent code. Failed
attempts record no secret in audit details.

`security_generation.dart` keeps immutable local security records under
`home/security-generations`, outside the database generation and its backups.
Successful v8 restore/repair records a new security event before startup exposes
the installed database. Restored unused code rows have an obsolete generation
and are rejected. Recovery cannot initialize a missing fence; missing/corrupt
records fail closed. A signed-in Admin issues a fresh code afterward. As the
owner explicitly accepted, the old code cannot rescue a forgotten PIN after
restore. These records must not be purged by backup retention.

This protects app-managed database restore/repair. It does not certify resistance
to malicious whole-home filesystem rollback or replacement; OS protection and
physical-device qualification remain deployment gates.

## Evidence and remaining gates

Tests under `packages/pos_data/test/` cover schema upgrades, real Argon2id login,
waiver approval replay and transaction faults, offline code consumption, restored
code rejection and actual process exits. Exact commands and final observed
counts are in `Munshi_Codex_Handoff/STATUS.md` and its `evidence/m1_*.txt` logs.
These checks use synthetic SQLite records, not handoff-validator arithmetic.

The later [Windows bootstrap slice](WINDOWS_BOOTSTRAP_SLICE.md) resolves the real
Flutter SDK dependency graph and selects sqlite3 3.5.2 / hooks 2.0.2. Its crash
workers reuse only the digest-verified private copy of that pinned native
artifact, using the package's local-artifact test hook. A mismatch fails rather
than substituting an operating-system DLL. Earlier slice-15 logs retain their
then-current 3.8.0 environment; the new pin requires regression verification.

Windows bootstrap/login/code presentation, wider protected action coverage,
backup scheduling/retention/external-copy status, performance measurements and
printer/scanner/drawer/power-loss qualification remain unfinished. M0/M1 and
real-shop deployment are not complete.
