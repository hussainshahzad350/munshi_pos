import 'dart:io';
import 'package:sqlite3/sqlite3.dart';

/// Result of inspecting a SQLite database file read-only for health,
/// foreign-key integrity, schema compatibility, and reconciliation mismatches.
class SqliteFileInspection {
  final int schemaVersion;
  final int maxSupportedSchemaVersion;
  final bool integrityOk;
  final List<String> integrityErrors;
  final bool foreignKeysOk;
  final List<String> foreignKeyErrors;
  final Map<String, int> reconciliationMismatches;
  final List<String> checkedViews;
  final String? openError;

  const SqliteFileInspection({
    required this.schemaVersion,
    required this.maxSupportedSchemaVersion,
    required this.integrityOk,
    required this.integrityErrors,
    required this.foreignKeysOk,
    required this.foreignKeyErrors,
    required this.reconciliationMismatches,
    required this.checkedViews,
    this.openError,
  });

  bool get schemaCompatible =>
      openError == null &&
      schemaVersion >= 1 &&
      schemaVersion <= maxSupportedSchemaVersion;

  bool get reconciliationOk =>
      reconciliationMismatches.values.every((count) => count == 0);

  int get totalReconciliationMismatches =>
      reconciliationMismatches.values.fold(0, (a, b) => a + b);

  bool get passed =>
      openError == null &&
      schemaCompatible &&
      integrityOk &&
      foreignKeysOk &&
      reconciliationOk;
}

/// Escapes a string literal for SQLite statements such as `VACUUM INTO`.
String escapeSqliteLiteral(String value) => value.replaceAll("'", "''");

/// Returns true only when [path] exists as a regular file (never a symlink/junction).
bool isRegularFileWithoutFollowingLinks(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false) ==
    FileSystemEntityType.file;

/// Returns true only when [path] exists as a real directory (never a symlink/junction).
bool isDirectoryWithoutFollowingLinks(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false) ==
    FileSystemEntityType.directory;

bool _isTransientLockError(FileSystemException error) {
  final code = error.osError?.errorCode;
  // Windows ERROR_SHARING_VIOLATION (32), ERROR_LOCK_VIOLATION (33),
  // POSIX EACCES (13) / EBUSY (16) / EAGAIN (11).
  return code == 32 || code == 33 || code == 13 || code == 16 || code == 11;
}

/// Deletes stale WAL/SHM/journal sidecar files adjacent to [databaseFile],
/// retrying transient file-lock errors (e.g. Windows errno 32) with backoff.
void removeSqliteSidecars(
  File databaseFile, {
  int maxAttempts = 5,
  Duration initialDelay = const Duration(milliseconds: 50),
}) {
  for (final suffix in const ['-wal', '-shm', '-journal']) {
    final sidecar = File('${databaseFile.path}$suffix');
    for (var attempt = 1; ; attempt++) {
      try {
        if (sidecar.existsSync()) {
          sidecar.deleteSync();
        }
        break;
      } on FileSystemException catch (error) {
        if (!_isTransientLockError(error) || attempt >= maxAttempts) {
          rethrow;
        }
        sleep(initialDelay * attempt);
      }
    }
  }
}

/// Opens [file] read-only and executes `PRAGMA user_version`,
/// `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, and `sqlite_master`-
/// guarded row-count checks over [reconciliationViews].
SqliteFileInspection inspectSqliteFile(
  File file, {
  required List<String> reconciliationViews,
  required int maxSupportedSchemaVersion,
}) {
  if (!file.existsSync()) {
    return SqliteFileInspection(
      schemaVersion: 0,
      maxSupportedSchemaVersion: maxSupportedSchemaVersion,
      integrityOk: false,
      integrityErrors: const ['Database file does not exist.'],
      foreignKeysOk: false,
      foreignKeyErrors: const [],
      reconciliationMismatches: const {},
      checkedViews: const [],
      openError: 'Database file does not exist: ${file.path}',
    );
  }

  Database? db;
  try {
    db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    final versionResult = db.select('PRAGMA user_version;');
    final schemaVersion = versionResult.isEmpty
        ? 0
        : (versionResult.single.values.single as int? ?? 0);

    final integrityRows = db.select('PRAGMA integrity_check;');
    final integrityMessages = [
      for (final row in integrityRows) '${row.values.first ?? ''}',
    ];
    final integrityOk =
        integrityMessages.length == 1 &&
        integrityMessages.single.trim().toLowerCase() == 'ok';
    final integrityErrors = integrityOk ? const <String>[] : integrityMessages;

    final fkRows = db.select('PRAGMA foreign_key_check;');
    final fkErrors = [
      for (final row in fkRows)
        'table=${row['table']} rowid=${row['rowid']} parent=${row['parent']} fkid=${row['fkid']}',
    ];

    final existingViews = <String>{
      for (final row in db.select(
        "SELECT name FROM sqlite_master WHERE type='view'",
      ))
        row['name'] as String,
    };

    final checkedViews = <String>[];
    final mismatches = <String, int>{};
    for (final view in reconciliationViews) {
      if (!existingViews.contains(view)) continue;
      checkedViews.add(view);
      final quoted = view.replaceAll('"', '""');
      final count =
          db.select('SELECT count(*) AS n FROM "$quoted"').single['n'] as int;
      mismatches[view] = count;
    }

    return SqliteFileInspection(
      schemaVersion: schemaVersion,
      maxSupportedSchemaVersion: maxSupportedSchemaVersion,
      integrityOk: integrityOk,
      integrityErrors: integrityErrors,
      foreignKeysOk: fkErrors.isEmpty,
      foreignKeyErrors: fkErrors,
      reconciliationMismatches: mismatches,
      checkedViews: checkedViews,
    );
  } catch (error) {
    return SqliteFileInspection(
      schemaVersion: 0,
      maxSupportedSchemaVersion: maxSupportedSchemaVersion,
      integrityOk: false,
      integrityErrors: [error.toString()],
      foreignKeysOk: false,
      foreignKeyErrors: const [],
      reconciliationMismatches: const {},
      checkedViews: const [],
      openError: error.toString(),
    );
  } finally {
    db?.close();
  }
}
