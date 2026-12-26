# Windows dependency resolution, 30 October 2026 (Asia/Karachi)

Installed environment: Flutter 3.44.4 / Dart 3.12.2 on Windows, using
`C:/src/flutter/bin/flutter.bat`. This is dependency provenance, not financial
test evidence.

Command from `apps/munshi_windows`: `flutter pub get`, exit 1 initially.
Actual solver explanation: Flutter SDK pins meta 1.18.0; sqlite3 3.8.0 requires
hooks ^2.2.0; hooks >=2.1 requires record_use ^1.0, which requires meta ^1.19.0.
The previous standalone data-package resolution did not include Flutter's pin.

Selected compatible shared pins: sqlite3 3.5.2 and hooks 2.0.2. No SDK dependency
overrides. `flutter pub get` then exited 0; `dart pub get` from pos_data exited 0.
Flutter graph resolved meta 1.18.0, hooks 2.0.2, record_use 0.6.0, code_assets
1.2.1, native_toolchain_c 0.19.2. Data-only graph resolves native_toolchain_c
0.19.3 with the same sqlite3/hooks pins. Exact graphs are in both lockfiles.
Drift remains 2.35.3, crypto 3.0.8, cryptography 2.9.0. UI pins MIT flutter_bloc
9.1.1 and bloc 9.2.1; no runtime network dependency for core shop operations.

Official manifests/package references inspected:

- https://github.com/simolus3/sqlite3.dart/blob/sqlite3-3.5.2/sqlite3/pubspec.yaml
- https://github.com/simolus3/sqlite3.dart/blob/sqlite3-3.5.2/sqlite3/lib/src/hook/asset_hashes.dart
- https://github.com/simolus3/sqlite3.dart/blob/sqlite3-3.5.2/sqlite3/lib/src/hook/compile/description.dart
- https://pub.dev/packages/flutter_bloc/versions/9.1.1
- https://pub.dev/packages/bloc/versions/9.2.1

Windows x64 native DLL SHA-256 from the pinned package's source:
`2bf39f2aadafdc59a90b260f582a8fccebc5b89eb94175fdbaa9148c1e1f084d`.
Isolated crash workers verify/copy it and use the pinned local-artifact test
hook; production app uses normal bundled native assets. The first compatible
suite run exposed an older system-hook file-URI suffix bug; it failed before
the requested crash boundary. Preserved log:
`m1_sqlite352_worker_path_failure.txt`. No business assertions were changed.

Full implementation regression and Flutter/debug-build outcomes are separately
recorded by the check runners and STATUS.md. This note is not a test pass claim.
