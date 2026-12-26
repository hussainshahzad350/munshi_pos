# Admin user management

Implemented 1 November 2026 under SPEC LG-11 and PLAN M1. AC-P-07 covers role
authority and stale approval context; AC-P-11 covers atomicity and retry. Those
broader acceptance gates remain incomplete outside the implemented slices.

The Windows Admin workspace now opens Manage users. It lists username, display
name, role and active status without exposing credentials. Admin can create an
Admin, Manager or Cashier with a confirmed PIN, or review an existing user's
role/status change with a reason. No financial cap is granted by creating a user
or assigning a role. Existing reviewed caps remain separate configuration.
Cashier/Manager configuration calls are rejected in the database service as well
as hidden in navigation. The last active Admin cannot be disabled or demoted.

`packages/pos_data/lib/user_management.dart` wraps the existing production
authentication service. A user change binds the actor, target, prior role/status/
credential revision, security revision, intended role/status and reason. A
security revision check rejects even a role changed away and back after review.
It writes the user change, session revocation, immutable reason/before-and-after
audit and logical request result in one transaction. A committed retry returns
the original result without reapplying it, including after later changes or
restart. Changed request content is rejected. Self-role/status changes return the
Windows app to unlock. No financial document or actual money event is posted.

Creation reuses Authentication.createUser's atomic request/credential/audit path;
PINs use production Argon2id. A UI request key remains stable for unchanged
retries, with busy/epoch protection against duplicate submission and late work
after lock. PINs are obscured and cleared on submit/disposal; no PIN is included
in emitted state, logs or configuration audit. There is no persisted create-user
draft containing a PIN. After an uncertain creation followed by restart, refresh
the list to inspect saved identities; duplicate usernames cannot create another
user. This slice exposes no PIN-reset or user-delete interface.

Actual SQLite tests inject failures after the change and audit/request writes,
then verify role/status, session revocation and audit/request rows all roll back.
A lost response after commit is retried after reopening the database. Real
Flutter repository tests cover concurrent creation, Cashier rejection, access
revocation, last-Admin refusal and idempotent changes after restart. Widget tests
use a labelled UI double for interaction only. Four new inspected Windows-font
goldens cover list/create/access-review/light-and-dark rendering. A dark-theme
link contrast defect found in visual review was corrected with the design's
light accent and a contrast regression test.

Schema remains v10; no old SQL or financial history was rewritten. Native
interactive focus/scaling and physical device certification remain open.
User PIN reset, wider role-cap configuration, protected financial workflows and
backup/restore UI remain unfinished. See STATUS slice 19 for exact commands,
results and the next action. No real-shop records or deployment were used.
