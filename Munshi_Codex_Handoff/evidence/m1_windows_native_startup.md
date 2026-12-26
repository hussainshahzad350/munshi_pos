# Native startup observation — 30 October 2026, Asia/Karachi

Command from workspace (exit 0):

```powershell
New-Item -ItemType Directory -Force tmp/synthetic_windows_smoke | Out-Null
Start-Process -FilePath G:/src/project/munshi_pos/apps/munshi_windows/build/windows/x64/runner/Debug/munshi_pos.exe -ArgumentList '--data-home=G:/src/project/munshi_pos/tmp/synthetic_windows_smoke' -WorkingDirectory G:/src/project/munshi_pos/apps/munshi_windows/build/windows/x64/runner/Debug -WindowStyle Hidden -PassThru | Select-Object Id,ProcessName
```

Observed PID 2228, process `munshi_pos`. The executable initialized
`tmp/synthetic_windows_smoke/current/shop.sqlite`, application/recovery lock files
and `initialized.json` in the workspace home. No source/installation database or
real-shop record was used. This launch preceded the final font/spacing refinement;
the final executable was subsequently rebuilt successfully (Windows build log).

Read-only process metadata returned MainWindowHandle 0 for the hidden launch.
Both computer-use JS initialization surfaces failed with:
`failed to write kernel assets: The system cannot find the path specified. (os error 3)`.
The screenshot fallback had no targetable handle, so its output was discarded
and is not visual acceptance evidence. No authentication form was automated with
native input. The synthetic process was stopped by its known PID before rebuilding.

After stop, Python's read-only SQLite inspection command (exit 0):

```powershell
python -c "import sqlite3,json; c=sqlite3.connect('file:G:/src/project/munshi_pos/tmp/synthetic_windows_smoke/current/shop.sqlite?mode=ro',uri=True); print(json.dumps({'schema_version':c.execute('PRAGMA user_version').fetchone()[0], 'integrity':c.execute('PRAGMA integrity_check').fetchone()[0], 'foreign_key_violations':len(c.execute('PRAGMA foreign_key_check').fetchall()), 'users':c.execute('SELECT count(*) FROM auth_users').fetchone()[0], 'financial_documents':c.execute('SELECT count(*) FROM documents').fetchone()[0]})); c.close()"
```

Actual result: schema_version 8, integrity `ok`, foreign_key_violations 0,
users 0, financial_documents 0. The Python launcher also emitted a location
warning, then completed the inspection with exit 0. This proves native startup
and database initialization/preservation; it does not certify interactive Windows
UI, native focus/scanner behavior or physical power-loss recovery.

Visual review instead used Flutter test-engine PNGs with installed Segoe UI and
the bundled Material icon font (`apps/munshi_windows/test/goldens/`). Setup in
both themes, unlock and a synthetic mixed Urdu/number name were inspected.
These are labelled Flutter renders, not native-window screenshots.
