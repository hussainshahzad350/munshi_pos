import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Variable;
import 'authentication.dart';
import 'backup_inspection.dart';
import 'credentials.dart';
import 'database.dart';
import 'recovery.dart';
import 'schema_upgrade.dart';
import 'cleanup_cutover.dart';
part 'protected_restore.dart';

/// The application must use this owner for database access. Callbacks finish
/// before their connection lease ends; do not retain a DB or stream subscription.
/// Windows UI/authentication are separate layers, not permissive defaults here.
class ApplicationDatabase {
  final Directory home;
  final List<String> migrations;
  late final RecoverySchema schema;
  late final BackupStore backups;
  late final RecoveryAdapters adapters;
  late final RestoreCoordinator _recovery;
  MunshiDatabase? _db;
  RandomAccessFile? _lease;
  Future<void> _tail = Future.value();
  bool _disposed = false;
  final void Function(UpgradeBoundary)? upgradeFault;
  final void Function(RestoreBoundary)? upgradeRestoreFault;
  final void Function(InventoryBoundary)? inventoryFault;
  ApplicationDatabase(
    Directory directory,
    List<String> sql, {
    required Future<void> Function(RestoreRequest) restoreAuthority,
    this.upgradeFault,
    this.upgradeRestoreFault,
    this.inventoryFault,
    void Function(RestoreBoundary)? maintenanceRestoreFault,
  }) : home = _home(directory),
       migrations = List.unmodifiable(sql) {
    if (migrations.length < 7 || migrations.length > 12)
      throw ArgumentError('Unsupported canonical application version');
    schema = RecoverySchema(migrations);
    backups = BackupStore(schema);
    adapters = RecoveryAdapters(backups, [
      for (var version = 7; version < migrations.length; version++)
        RecoverySchema(migrations.take(version).toList()),
    ]);
    _recovery = RestoreCoordinator(
      home,
      backups,
      authority: restoreAuthority,
      fault: maintenanceRestoreFault,
      closeConnections: _closeConnection,
      verifyReopen: (file) async {
        final (store, _) = await adapters.inspectClosed(file, home);
        final probe = _connect(file, version: store.schema.version);
        try {
          await probe
              .customSelect('SELECT * FROM recorded_earnings')
              .getSingle();
        } finally {
          await probe.close();
        }
      },
      compatibleSchemas: adapters.stores.values.map((s) => s.schema),
    );
  }
  static Directory _home(Directory directory) {
    if (FileSystemEntity.typeSync(directory.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      directory.createSync(recursive: true);
    if (FileSystemEntity.typeSync(directory.path, followLinks: false) !=
        FileSystemEntityType.directory)
      throw StateError('Regular data home required');
    return Directory(directory.resolveSymbolicLinksSync());
  }

  File get dataFile => File('${home.path}/current/shop.sqlite');
  MunshiDatabase _connect(File file, {int? version}) => MunshiDatabase(
    file,
    migrations[0],
    positiveStockMigration: migrations[1],
    returnsMigration: migrations[2],
    cashMigration: migrations[3],
    exchangeMigration: migrations[4],
    correctionMigration: migrations[5],
    waiverMigration: migrations[6],
    authenticationMigration: (version ?? migrations.length) >= 8
        ? migrations[7]
        : null,
    shopSetupMigration: (version ?? migrations.length) >= 9
        ? migrations[8]
        : null,
    accountSetupMigration: (version ?? migrations.length) >= 10
        ? migrations[9]
        : null,
    catalogueMigration: (version ?? migrations.length) >= 11
        ? migrations[10]
        : null,
    savedPriceMigration: (version ?? migrations.length) >= 12
        ? migrations[11]
        : null,
  );
  Future<T> _serial<T>(Future<T> Function() work) {
    final next = _tail.then((_) async {
      if (_disposed) throw StateError('Application database disposed');
      return work();
    });
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  void _acquireLease() {
    if (_lease != null) return;
    final file = File('${home.path}/application.lock');
    final type = FileSystemEntity.typeSync(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file)
      throw StateError('Regular application lock required');
    final lease = file.openSync(mode: FileMode.append);
    try {
      lease.lockSync(FileLock.exclusive);
    } catch (_) {
      lease.closeSync();
      rethrow;
    }
    _lease = lease;
  }

  Future<void> _closeConnection() async {
    final db = _db;
    _db = null;
    if (db != null) await db.close();
  }

  Future<void> _open({bool firstRun = false}) async {
    final current = Directory('${home.path}/current');
    if (FileSystemEntity.typeSync(current.path, followLinks: false) ==
            FileSystemEntityType.notFound &&
        firstRun) {
      if (FileSystemEntity.typeSync(
                '${home.path}/initialized.json',
                followLinks: false,
              ) !=
              FileSystemEntityType.notFound ||
          FileSystemEntity.typeSync(
                '${home.path}/repair-required.json',
                followLinks: false,
              ) !=
              FileSystemEntityType.notFound) {
        throw StateError(
          'Missing initialized generation; explicit repair required',
        );
      }
      current.createSync();
    }
    if (FileSystemEntity.typeSync(current.path, followLinks: false) !=
        FileSystemEntityType.directory)
      throw StateError('Missing regular database generation');
    final entries = current.listSync();
    for (final entry in entries) {
      if (FileSystemEntity.typeSync(entry.path, followLinks: false) !=
              FileSystemEntityType.file ||
          ![
            'shop.sqlite',
            'shop.sqlite-wal',
            'shop.sqlite-shm',
            'shop.sqlite-journal',
          ].contains(entry.uri.pathSegments.last))
        throw StateError('Unexpected generation file');
    }
    if (dataFile.existsSync()) {
      // Older schema restore/upgrade is deliberately rejected until its
      // version-specific safety-backup workflow is integrated.
      await schema.inspectClosed(dataFile, home);
    } else if (!firstRun ||
        entries.isNotEmpty ||
        FileSystemEntity.typeSync(
              '${home.path}/initialized.json',
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound ||
        FileSystemEntity.typeSync(
              '${home.path}/repair-required.json',
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound) {
      throw StateError('Missing active database; restore is required');
    }
    final db = _connect(dataFile);
    try {
      await db.customSelect('SELECT * FROM recorded_earnings').getSingle();
      final initialized = File('${home.path}/initialized.json');
      final type = FileSystemEntity.typeSync(
        initialized.path,
        followLinks: false,
      );
      if (type == FileSystemEntityType.notFound) {
        initialized.writeAsStringSync(
          '{"format":"munshi-data-home","version":1}',
          flush: true,
        );
      } else if (type != FileSystemEntityType.file) {
        throw StateError('Regular initialized marker required');
      }
    } catch (_) {
      await db.close();
      rethrow;
    }
    _db = db;
  }

  Future<void> start({String? upgradeAttempt}) => _serial(() async {
    if (_db != null) return;
    _acquireLease();
    try {
      // This must run BEFORE lazy NativeDatabase can create a missing file.
      await _recovery.recover();
      if (dataFile.existsSync()) {
        final (old, _) = await adapters.inspectClosed(dataFile, home);
        if (old.schema.version < schema.version) {
          final upgrader = SchemaUpgrader(
            home,
            migrations,
            adapters,
            fault: upgradeFault,
          );
          final plan = await upgrader.prepare(dataFile);
          final result = await upgrader.install(
            plan,
            attempt: upgradeAttempt,
            restoreFault: upgradeRestoreFault,
            verifyReopen: (file) async {
              final (store, _) = await adapters.inspectClosed(file, home);
              final probe = _connect(file, version: store.schema.version);
              try {
                await probe
                    .customSelect('SELECT * FROM recorded_earnings')
                    .getSingle();
              } finally {
                await probe.close();
              }
            },
          );
          if (result.outcome != RestoreOutcome.installed)
            throw StateError(
              'Upgrade rolled back; explicit retry attempt required',
            );
        }
      }
      await _open(firstRun: true);
    } catch (_) {
      _lease?.closeSync();
      _lease = null;
      rethrow;
    }
  });
  Future<T> use<T>(Future<T> Function(MunshiDatabase) action) =>
      _serial(() async {
        final db = _db;
        if (db == null)
          throw StateError(
            'Database not available; complete startup/recovery first',
          );
        return action(db);
      });
  Future<BackupManifest> backup(Directory destination) => _serial(() async {
    if (_db == null) throw StateError('Database not available');
    return backups.create(dataFile, destination);
  });

  /// Creates a hot, consistent SQLite snapshot using `VACUUM INTO` while the
  /// live connection remains open (safe under WAL mode with active frames).
  /// Returns the byte length of the created snapshot file.
  Future<int> vacuumIntoSnapshot(File destination) => _serial(() async {
    final db = _db;
    if (db == null) throw StateError('Database not available');
    final parent = destination.parent;
    if (!parent.existsSync()) parent.createSync(recursive: true);
    if (destination.existsSync()) destination.deleteSync();
    final escaped = escapeSqliteLiteral(destination.absolute.path);
    await db.customStatement("VACUUM INTO '$escaped'");
    return destination.lengthSync();
  });

  /// Atomically replaces the live database file while holding the exclusive
  /// application lease and serial queue. Closes the active SQLite connection
  /// (avoiding Windows errno 32 file locks), writes a durable swap-pending
  /// marker, clears stale `-wal`/`-shm`/`-journal` sidecars with lock retry,
  /// executes [swap], reopens, and runs [verifyReopen]. If any step fails
  /// during swap, reopen, or verification, rolls back via [rollback] and
  /// reopens the previous database before rethrowing.
  Future<void> swapDatabaseFile({
    required Future<void> Function(File liveFile) swap,
    required Future<void> Function(File liveFile) rollback,
    Future<void> Function(MunshiDatabase db)? verifyReopen,
    int lockRetryAttempts = 5,
    Duration lockRetryDelay = const Duration(milliseconds: 50),
  }) => _serial(() async {
    if (_db == null) throw StateError('Database not available');
    final marker = File('${home.path}/restore_swap.pending');
    await marker.writeAsString(
      'pending:${DateTime.now().toUtc().toIso8601String()}',
      flush: true,
    );
    await _closeConnection();
    removeSqliteSidecars(
      dataFile,
      maxAttempts: lockRetryAttempts,
      initialDelay: lockRetryDelay,
    );
    try {
      await swap(dataFile);
      removeSqliteSidecars(
        dataFile,
        maxAttempts: lockRetryAttempts,
        initialDelay: lockRetryDelay,
      );
      await _open();
      if (verifyReopen != null && _db != null) {
        await verifyReopen(_db!);
      }
      if (marker.existsSync()) {
        try {
          marker.deleteSync();
        } catch (_) {}
      }
    } catch (primaryError, primaryStack) {
      try {
        await _closeConnection();
        removeSqliteSidecars(
          dataFile,
          maxAttempts: lockRetryAttempts,
          initialDelay: lockRetryDelay,
        );
        await rollback(dataFile);
        removeSqliteSidecars(
          dataFile,
          maxAttempts: lockRetryAttempts,
          initialDelay: lockRetryDelay,
        );
        await _open();
        if (marker.existsSync()) {
          try {
            marker.deleteSync();
          } catch (_) {}
        }
      } catch (rollbackError) {
        throw StateError(
          'Database swap failed ($primaryError) AND rollback/reopen failed ($rollbackError). '
          'Marker retained at ${marker.path}.',
        );
      }
      Error.throwWithStackTrace(primaryError, primaryStack);
    }
  });
  Future<RestoreResult> restore(
    Directory candidate,
    RestoreRequest request,
  ) => _serial(() async {
    if (request.repair) throw ArgumentError('Use explicit repair');
    if (_db == null) throw StateError('Database not available');
    await reconcileCleanupForCutover(home, _db!, fault: inventoryFault);
    try {
      return await _recovery.restore(candidate, request);
    } finally {
      await _closeConnection();
      // If recovery could not establish a safe outcome, financial commands stay
      // blocked. Never create an empty replacement for a missing generation.
      if (!Directory('${home.path}/restore-pending').existsSync())
        await _open();
    }
  });

  /// Available after startup failed; still requires ownership and explicit
  /// authority. Unfinished or aborted repair never exposes a corrupt/empty DB.
  Future<RestoreResult> repair(Directory candidate, RestoreRequest request) =>
      _serial(() async {
        if (!request.repair)
          throw ArgumentError('Explicit repair request required');
        _acquireLease();
        requireCleanupSafeForCutover(home);
        try {
          return await _recovery.repair(candidate, request);
        } finally {
          await _closeConnection();
          if (!Directory('${home.path}/restore-pending').existsSync() &&
              dataFile.existsSync()) {
            var valid = false;
            try {
              await schema.inspectClosed(dataFile, home);
              valid = true;
            } catch (_) {}
            if (valid) await _open();
          }
        }
      });
  Future<void> dispose() {
    final next = _tail.then((_) async {
      if (_disposed) return;
      _disposed = true;
      try {
        await _closeConnection();
      } finally {
        _lease?.closeSync();
        _lease = null;
      }
    });
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }
}
