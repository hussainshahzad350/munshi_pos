# Windows reviewed restore

This slice connects the tested E-10 protected service to the Windows app under
SPEC OPS-01/LG-11, DESIGN S90–S97, PLAN M1 and AC-P-07/AC-P-11 subsets. E-11
repair through the shop-facing app remains disabled. It uses only synthetic data.

Admin Backups now opens a separate restore page. The operator supplies an
existing absolute backup folder and reason; this is path entry, not a native
folder-picker integration. The service validates the exact supported backup,
then the page shows resolved path, backup creation UTC, full database hash and
reason. Explicit consequences explain that later active records will be replaced
and a verified safety copy retained. Only the separate fresh-PIN confirmation
starts restore. A prior preview or saved review file grants no independent right
to restore.

`access_repository.dart` uses its private bearer with `ProtectedRestore`; direct
low-level restore authority remains denied. Every submission clears repository
access and the UI returns to unlock. An unconfirmed attempt requires checking
saved outcomes after fresh login. Unavailable recovery remains fail-closed;
the Cubit retries safe startup resolution and shows unavailable state if it
cannot establish a usable database. Successful restore warns that previous
recovery codes are invalid. No automatic repair or old-schema conversion is added.

`access_cubit.dart` retains review state through busy/error/background updates
and preserves its existing epoch/lock protections. PINs never enter emitted state;
`restore_view.dart` clears the obscured field before asynchronous submission.
Repeated Enter cannot start a second action. After unlocking, the restore page
shows saved reviews with installed, rolled-back or no-terminal-outcome status.
Installed requests cannot run again; rolled-back/unposted attempts need a new
review. Backend role/staleness checks apply independently of visible controls.

Actual repository tests use real PINs, protected money-account openings, verified
backups and real generation cutover. They verify wrong PIN/session clearing,
successful restore, interruption after previous-generation move and durable
commit, reopen/restart, removal or preservation of the later opening according
to outcome, foreign keys and authentication reconciliation. The existing data
suite is rerun after adding creation UTC to frozen metadata.

Presentation tests deliberately use controlled DTOs that lack matching database
authorization. They cannot authorize a real restore and are not backend evidence.
Widget tests verify required fields, explicit PIN, repeat Enter, erased access and
saved outcome. Eleven render tests pass; light/dark review and outcome were
inspected at 1366×768. Updated backup references reflect the new entry point;
the old unavailable-restore assertion was replaced with entry-point and
no-automatic-restore assertions while retaining separate-drive warnings.

Exact commands/results and evidence are in STATUS slice 28. No native interactive,
125% scaling, physical drive/power-loss or printer/scanner/drawer qualification
is claimed. Real-shop restore, migration and deployment remain unauthorized.
