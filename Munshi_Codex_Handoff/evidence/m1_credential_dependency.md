# Credential dependency provenance

Recorded 30 October 2026, Asia/Karachi. This is dependency provenance, not a
backend test result.

`packages/pos_data/pubspec.yaml` pins `cryptography: 2.9.0`; its lockfile records
the resolved package. The implementation session ran the installed Dart 3.12.2
`dart pub get` from `packages/pos_data`, exit 0, adding cryptography 2.9.0.
The existing Drift 2.35.3, sqlite3 3.8.0 and crypto 3.0.8 pins remain unchanged.

Official package/API documentation and the installed source were inspected:

- https://pub.dev/packages/cryptography/versions/2.9.0 (Apache-2.0)
- https://pub.dev/documentation/cryptography/2.9.0/cryptography/Argon2id-class.html
- `package:cryptography/helpers.dart` for `constantTimeBytesEquality`.

`lib/credentials.dart` selects supported library Argon2id with memory 19456 KiB,
iterations 2, parallelism 1 and 32-byte output. Salt is 16 CSPRNG bytes. Slow
hashing runs in an isolate. Tests use these actual parameters, without a fake
fast hasher. Authentication/performance on the target shop PC is still a gate.
