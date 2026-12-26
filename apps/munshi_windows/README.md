# Munshi Windows bootstrap

Partial M1 authentication UI. See `../../docs/WINDOWS_BOOTSTRAP_SLICE.md` and
`../../Munshi_Codex_Handoff/STATUS.md` for current scope, evidence and gates.

From this folder: `flutter pub get`, `flutter test`, and
`flutter build windows --debug`. The recorded runner from workspace root is
`./tools/check_windows.ps1`. Sync bundled canonical SQL with
`./tools/sync_app_sql.ps1` from the workspace before building after SQL changes.

Data normally lives in `%LOCALAPPDATA%/MunshiPOS`. Use a dedicated absolute
synthetic home for development, e.g. launch the debug executable with
`--data-home=G:/src/project/munshi_pos/tmp/synthetic_windows_smoke`.
The override is rejected in release mode. Real-shop deployment and migration
require explicit owner approval.
