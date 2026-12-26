import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'security_generation.dart';

enum BackupBoundary { started, copied, validated, manifestSaved, published }

enum RestoreBoundary {
  candidateValidated,
  connectionsClosed,
  requestSaved,
  candidateStaged,
  safetyReady,
  intentSaved,
  previousMoved,
  candidateInstalled,
  reopened,
  committed,
  archivePrepared,
  archived,
  rollbackPreserved,
  rollbackInstalled,
  rollbackVerified,
  recoveryArchived,
}

enum RepairBoundary {
  originalObserved,
  requestSaved,
  candidateRetained,
  intentSaved,
  originalPreserved,
  candidateInstalled,
  reopened,
  committed,
  archivePrepared,
  archived,
  recoveryOriginalPreserved,
  recoveryCandidateInstalled,
  recoveryReopened,
  recoveryCommitted,
  recoveryArchived,
}

String _nonce() => List.generate(
  16,
  (_) => Random.secure().nextInt(16).toRadixString(16),
).join();
void _regular(FileSystemEntity entity, FileSystemEntityType type) {
  if (FileSystemEntity.typeSync(entity.path, followLinks: false) != type) {
    throw StateError('Expected regular $type: ${entity.path}');
  }
}

Future<String> _digest(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();
Future<void> _copy(File from, File to) async {
  _regular(from, FileSystemEntityType.file);
  if (to.existsSync()) throw StateError('Destination already exists');
  final output = await to.open(mode: FileMode.writeOnly);
  try {
    await for (final chunk in from.openRead()) {
      await output.writeFrom(chunk);
    }
    await output.flush();
  } finally {
    await output.close();
  }
}

Future<void> _json(File file, Object value) async {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
      FileSystemEntityType.notFound) {
    throw StateError('Immutable metadata already exists');
  }
  final temp = File('${file.path}.${_nonce()}.tmp');
  await temp.writeAsString(jsonEncode(value), flush: true);
  await temp.rename(file.path);
}

Map<String, dynamic> _read(File file) {
  _regular(file, FileSystemEntityType.file);
  if (file.lengthSync() > 65536)
    throw StateError('Oversized recovery metadata');
  return Map<String, dynamic>.from(jsonDecode(file.readAsStringSync()) as Map);
}

class _DigestSink implements Sink<Digest> {
  Digest? digest;
  @override
  void add(Digest value) {
    digest = value;
  }

  @override
  void close() {}
}

class UnsupportedRecoveryVersion implements Exception {
  final int actual, supported;
  UnsupportedRecoveryVersion(this.actual, this.supported);
  @override
  String toString() =>
      'Database version $actual requires a version-specific recovery adapter (current $supported)';
}

/// Constructed from the application's canonical SQL, never from backup metadata.
/// This first recovery format supports exactly the supplied current schema.
class RecoverySchema {
  final int version;
  final String schemaSha256;
  final List<String> tables;
  RecoverySchema._(this.version, this.schemaSha256, this.tables);
  factory RecoverySchema(List<String> migrations) {
    final db = sqlite3.openInMemory();
    try {
      for (final sql in migrations) {
        db.execute(sql);
      }
      return RecoverySchema._(
        db.userVersion,
        _schema(db),
        List.unmodifiable(
          db
              .select(
                "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
              )
              .map((r) => r['name'] as String),
        ),
      );
    } finally {
      db.close();
    }
  }
  static String _schema(Database db) => sha256
      .convert(
        utf8.encode(
          jsonEncode(
            db
                .select(
                  "SELECT type,name,tbl_name,sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type,name",
                )
                .map((r) => r.values.toList())
                .toList(),
          ),
        ),
      )
      .toString();

  /// Only for a quiescent generation: SQLite read-only opens can still alter
  /// WAL/SHM files. Probe a detached copy so failed startup/repair preserves bytes.
  Future<String> inspectClosed(File file, Directory scratchParent) async {
    _regular(file, FileSystemEntityType.file);
    _regular(scratchParent, FileSystemEntityType.directory);
    final allowed = [
      'shop.sqlite',
      'shop.sqlite-wal',
      'shop.sqlite-shm',
      'shop.sqlite-journal',
    ];
    final scratch = scratchParent.createTempSync('inspection-');
    try {
      for (final suffix in ['', '-wal', '-shm', '-journal']) {
        final source = File('${file.path}$suffix');
        if (FileSystemEntity.typeSync(source.path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          await _copy(source, File('${scratch.path}/shop.sqlite$suffix'));
        }
      }
      return inspect(File('${scratch.path}/shop.sqlite'));
    } finally {
      final parent = scratchParent.resolveSymbolicLinksSync();
      final resolved = scratch.resolveSymbolicLinksSync();
      if (!resolved.startsWith('$parent${Platform.pathSeparator}') ||
          !scratch.uri.pathSegments
              .where((s) => s.isNotEmpty)
              .last
              .startsWith('inspection-')) {
        throw StateError('Unsafe diagnostic cleanup target');
      }
      final files = scratch.listSync();
      for (final entry in files) {
        _regular(entry, FileSystemEntityType.file);
        if (!allowed.contains(entry.uri.pathSegments.last))
          throw StateError('Unexpected diagnostic file; preserved for review');
      }
      for (final entry in files) {
        await entry.delete();
      }
      await scratch.delete(); // Empty directory only; never recursive.
    }
  }

  String inspect(File file) {
    _regular(file, FileSystemEntityType.file);
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA foreign_keys=ON; PRAGMA busy_timeout=5000; BEGIN;');
      if (db.userVersion != version)
        throw UnsupportedRecoveryVersion(db.userVersion, version);
      if (_schema(db) != schemaSha256)
        throw StateError('Unsupported or altered database schema');
      final integrity = db.select('PRAGMA integrity_check');
      if (integrity.length != 1 ||
          integrity.single.values.single != 'ok' ||
          db.select('PRAGMA foreign_key_check').isNotEmpty) {
        throw StateError('Database integrity or foreign keys failed');
      }
      for (final view in [
        'stock_reconciliation',
        'sale_reconciliation',
        'receipt_reconciliation',
        'return_reconciliation',
        'refund_reconciliation',
        'collection_reconciliation',
        'close_reconciliation',
        'operation_reconciliation',
        'exchange_reconciliation',
        'collection_correction_reconciliation',
        'waiver_reconciliation',
        if (version >= 8) 'auth_reconciliation',
        if (version >= 9) 'shop_setup_reconciliation',
        if (version >= 10) 'account_setup_reconciliation',
        if (version >= 11) 'catalogue_reconciliation',
        if (version >= 12) 'saved_price_reconciliation',
      ]) {
        if (db.select('SELECT * FROM $view LIMIT 1').isNotEmpty)
          throw StateError('Reconciliation failed: $view');
      }
      for (final query in [
        'SELECT 1 FROM documents d LEFT JOIN requests r ON r.id=d.request_id AND r.result_id=d.id WHERE r.id IS NULL LIMIT 1',
        'SELECT 1 FROM documents d WHERE (SELECT count(*) FROM audit_events a WHERE a.document_id=d.id)<>1 LIMIT 1',
        "SELECT 1 FROM party_balances b JOIN parties p ON p.id=b.party_id WHERE p.kind='customer' AND b.balance_paisa<0 LIMIT 1",
        'SELECT 1 FROM expected_money WHERE balance_paisa<0 LIMIT 1',
        'SELECT 1 FROM refund_balances WHERE remaining_paisa<0 LIMIT 1',
      ]) {
        if (db.select(query).isNotEmpty)
          throw StateError('Ledger/request/audit validation failed');
      }
      return _content(db, tables);
    } finally {
      db.close();
    }
  }

  /// Exact pre-existing-table projection used to prove additive upgrades do not
  /// change historical rows. Caller also validates the target's canonical schema.
  String preservedContent(File file) {
    _regular(file, FileSystemEntityType.file);
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      db.execute('BEGIN');
      return _content(db, tables);
    } finally {
      db.close();
    }
  }

  static String _content(Database db, List<String> tables) {
    final sink = _DigestSink();
    final input = sha256.startChunkedConversion(sink);
    for (final name in tables) {
      input.add(utf8.encode(jsonEncode([name])));
      // Current schemas use ordinary rowid tables and integer/text data.
      for (final row in db.select('SELECT * FROM "$name" ORDER BY rowid')) {
        input.add(utf8.encode(jsonEncode(row.values.toList())));
        input.add([10]);
      }
    }
    input.close();
    return sink.digest.toString();
  }
}

class BackupManifest {
  final Map<String, dynamic> values;
  BackupManifest._(Map<String, dynamic> values)
    : values = Map.unmodifiable(values);
  String get databaseSha256 => values['databaseSha256'] as String;
  String get contentSha256 => values['contentSha256'] as String;
}

class BackupStore {
  final RecoverySchema schema;
  final void Function(BackupBoundary)? fault;
  BackupStore(this.schema, {this.fault});
  Future<BackupManifest> validate(Directory directory) async {
    _regular(directory, FileSystemEntityType.directory);
    final manifest = _read(File('${directory.path}/manifest.json'));
    final database = File('${directory.path}/shop.sqlite');
    _regular(database, FileSystemEntityType.file);
    final names = directory
        .listSync()
        .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
        .toSet();
    if (names.length != 2 ||
        !names.containsAll(['shop.sqlite', 'manifest.json']))
      throw StateError('Unexpected backup files or WAL sidecars');
    if (manifest['format'] != 'munshi-backup' ||
        manifest['formatVersion'] != 1 ||
        manifest['schemaVersion'] != schema.version ||
        manifest['schemaSha256'] != schema.schemaSha256 ||
        manifest['databaseFile'] != 'shop.sqlite' ||
        manifest['bytes'] != database.lengthSync() ||
        manifest['createdAtUtc'] is! String ||
        DateTime.tryParse(manifest['createdAtUtc'] as String)?.isUtc != true ||
        manifest['databaseSha256'] != await _digest(database) ||
        manifest['contentSha256'] != schema.inspect(database))
      throw StateError('Backup manifest/checksum/contents invalid');
    return BackupManifest._(manifest);
  }

  Future<BackupManifest> create(File source, Directory destination) async {
    _regular(source, FileSystemEntityType.file);
    _regular(destination.parent, FileSystemEntityType.directory);
    if (FileSystemEntity.typeSync(destination.path, followLinks: false) !=
        FileSystemEntityType.notFound)
      throw StateError('Backup destination exists');
    final stage = Directory('${destination.path}.partial-${_nonce()}')
      ..createSync();
    fault?.call(BackupBoundary.started);
    final targetFile = File('${stage.path}/shop.sqlite');
    final from = sqlite3.open(source.path, mode: OpenMode.readOnly);
    Database? to;
    try {
      to = sqlite3.open(targetFile.path);
      to.execute('PRAGMA synchronous=FULL;');
      await from.backup(to, nPage: 128).drain<void>();
      to.execute('PRAGMA journal_mode=DELETE; PRAGMA synchronous=FULL;');
    } finally {
      to?.close();
      from.close();
    }
    fault?.call(BackupBoundary.copied);
    final content = schema.inspect(targetFile);
    fault?.call(BackupBoundary.validated);
    final manifest = {
      'format': 'munshi-backup',
      'formatVersion': 1,
      'schemaVersion': schema.version,
      'schemaSha256': schema.schemaSha256,
      'databaseFile': 'shop.sqlite',
      'databaseSha256': await _digest(targetFile),
      'contentSha256': content,
      'bytes': targetFile.lengthSync(),
      'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
    };
    await _json(File('${stage.path}/manifest.json'), manifest);
    await validate(stage);
    fault?.call(BackupBoundary.manifestSaved);
    await stage.rename(destination.path);
    fault?.call(BackupBoundary.published);
    return BackupManifest._(manifest);
  }
}

/// Only application-provided canonical versions are accepted. Metadata selects
/// an adapter; it never supplies executable migration SQL or relaxes validation.
class RecoveryAdapters {
  final Map<int, BackupStore> stores;
  final BackupStore current;
  RecoveryAdapters(this.current, Iterable<RecoverySchema> compatible)
    : stores = Map.unmodifiable({
        for (final schema in compatible) schema.version: BackupStore(schema),
        current.schema.version: current,
      });
  BackupStore forVersion(int version) =>
      stores[version] ??
      (throw UnsupportedRecoveryVersion(version, current.schema.version));
  (BackupStore, String) inspect(File file) {
    try {
      return (current, current.schema.inspect(file));
    } on UnsupportedRecoveryVersion catch (error) {
      final store = forVersion(error.actual);
      return (store, store.schema.inspect(file));
    }
  }

  Future<(BackupStore, String)> inspectClosed(
    File file,
    Directory scratch,
  ) async {
    try {
      return (current, await current.schema.inspectClosed(file, scratch));
    } on UnsupportedRecoveryVersion catch (error) {
      final store = forVersion(error.actual);
      return (store, await store.schema.inspectClosed(file, scratch));
    }
  }

  Future<BackupManifest> validate(Directory directory) {
    _regular(directory, FileSystemEntityType.directory);
    final version = _read(
      File('${directory.path}/manifest.json'),
    )['schemaVersion'];
    if (version is! int) throw StateError('Invalid backup schema version');
    return forVersion(version).validate(directory);
  }
}

class RestoreRequest {
  final String id, actor, reason, databaseSha256;
  final bool repair;

  /// Only a forward, exact-preservation upgrade can retain recovery-code scope.
  final int? upgradeFrom;
  RestoreRequest(
    this.id,
    this.actor,
    this.reason,
    this.databaseSha256, {
    this.repair = false,
    this.upgradeFrom,
  }) {
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]{0,79}$').hasMatch(id) ||
        actor.trim().isEmpty ||
        reason.trim().isEmpty ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(databaseSha256) ||
        (upgradeFrom != null && (repair || upgradeFrom! < 7)))
      throw ArgumentError('Invalid restore request');
  }
  Map<String, dynamic> get json => {
    'id': id,
    'actor': actor,
    'reason': reason,
    'databaseSha256': databaseSha256,
    if (repair) 'repair': true,
    if (upgradeFrom != null) 'upgradeFrom': upgradeFrom,
  };
  factory RestoreRequest.read(Map<String, dynamic> value) => RestoreRequest(
    value['id'] as String,
    value['actor'] as String,
    value['reason'] as String,
    value['databaseSha256'] as String,
    repair: (value['repair'] as bool?) ?? false,
    upgradeFrom: value['upgradeFrom'] as int?,
  );
}

enum RestoreOutcome { installed, rolledBack }

class RestoreResult {
  final RestoreOutcome outcome;
  final Directory archive;
  RestoreResult(this.outcome, this.archive);
}

/// Owns only current/, restore-pending/ and restore-history/ beneath an explicit
/// data home. App integration MUST close all readers/writer and prevent reopen
/// until this operation returns; the OS lock serializes recovery operations.
class RestoreCoordinator {
  final Directory home;
  final BackupStore backups;
  late final RecoveryAdapters adapters;
  final Future<void> Function(RestoreRequest) authority;
  final Future<void> Function() closeConnections;
  final Future<void> Function(File) verifyReopen;
  final void Function(RestoreBoundary)? fault;
  final void Function(RepairBoundary)? repairFault;
  RestoreCoordinator(
    Directory home,
    this.backups, {
    required this.authority,
    required this.closeConnections,
    required this.verifyReopen,
    this.fault,
    this.repairFault,
    Iterable<RecoverySchema> compatibleSchemas = const [],
  }) : home = Directory(home.resolveSymbolicLinksSync()) {
    _regular(home, FileSystemEntityType.directory);
    adapters = RecoveryAdapters(backups, compatibleSchemas);
  }
  Directory get current => Directory('${home.path}/current');
  Directory get pending => Directory('${home.path}/restore-pending');
  File get database => File('${current.path}/shop.sqlite');
  void _generation(Directory directory, {bool requireDatabase = true}) {
    _regular(directory, FileSystemEntityType.directory);
    for (final e in directory.listSync()) {
      _regular(e, FileSystemEntityType.file);
      if (![
        'shop.sqlite',
        'shop.sqlite-wal',
        'shop.sqlite-shm',
        'shop.sqlite-journal',
      ].contains(e.uri.pathSegments.last))
        throw StateError('Unexpected data-generation file');
    }
    if (requireDatabase)
      _regular(
        File('${directory.path}/shop.sqlite'),
        FileSystemEntityType.file,
      );
  }

  Future<T> _exclusive<T>(Future<T> Function() body) async {
    final lockFile = File('${home.path}/recovery.lock');
    if (FileSystemEntity.typeSync(lockFile.path, followLinks: false) !=
        FileSystemEntityType.notFound)
      _regular(lockFile, FileSystemEntityType.file);
    final lock = lockFile.openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.exclusive);
      return await body();
    } finally {
      lock.closeSync();
    }
  }

  Directory _archivePath(String id) {
    final history = Directory('${home.path}/restore-history');
    if (!history.existsSync()) history.createSync();
    _regular(history, FileSystemEntityType.directory);
    return Directory('${history.path}/restore-$id');
  }

  Future<RestoreResult> _archive(
    RestoreRequest request,
    RestoreOutcome outcome, {
    bool recovery = false,
    bool repair = false,
  }) async {
    final target = _archivePath(request.id);
    if (FileSystemEntity.typeSync(target.path, followLinks: false) !=
        FileSystemEntityType.notFound)
      throw StateError('Restore archive exists');
    if (outcome == RestoreOutcome.installed) {
      if (request.upgradeFrom != null) {
        final safety = Directory('${pending.path}/safety');
        final before = await adapters.validate(safety);
        final intent = _read(File('${pending.path}/intent.json'));
        if (before.contentSha256 != intent['oldContentSha256'])
          throw StateError('Upgrade safety content changed');
        _verifyAdditive(
          File('${safety.path}/shop.sqlite'),
          database,
          request.upgradeFrom!,
        );
      } else if (adapters.inspect(database).$1.schema.version >= 8) {
        SecurityGeneration(home).installed(request.id, request.json);
      }
    }
    final result = File('${pending.path}/result.json');
    if (result.existsSync()) {
      _regular(result, FileSystemEntityType.file);
      await result.rename('${result.path}.${_nonce()}.prior');
    }
    await _json(result, {'outcome': outcome.name});
    if (!recovery) {
      if (repair)
        repairFault?.call(RepairBoundary.archivePrepared);
      else
        fault?.call(RestoreBoundary.archivePrepared);
    }
    await pending.rename(target.path);
    if (repair)
      repairFault?.call(
        recovery ? RepairBoundary.recoveryArchived : RepairBoundary.archived,
      );
    else
      fault?.call(
        recovery ? RestoreBoundary.recoveryArchived : RestoreBoundary.archived,
      );
    return RestoreResult(outcome, target);
  }

  void _verifyAdditive(File source, File target, int sourceVersion) {
    final (old, oldHash) = adapters.inspect(source);
    final (next, _) = adapters.inspect(target);
    if (old.schema.version != sourceVersion ||
        next.schema.version <= sourceVersion ||
        old.schema.preservedContent(target) != oldHash) {
      throw StateError('Forward upgrade must preserve every existing row');
    }
  }

  Future<void> _verified(String expected) async {
    _generation(current);
    if (adapters.inspect(database).$2 != expected)
      throw StateError('Reopened database content mismatch');
    await verifyReopen(database);
    if (adapters.inspect(database).$2 != expected)
      throw StateError('Application reopen changed contents');
  }

  Future<RestoreResult?> recover() => _exclusive(() async {
    await closeConnections();
    return _recover();
  });
  Future<RestoreResult?> _recover() async {
    if (!pending.existsSync()) return null;
    _regular(pending, FileSystemEntityType.directory);
    final requestFile = File('${pending.path}/request.json');
    if (!requestFile.existsSync()) {
      // Request is published before any data preparation or rename. An interrupted
      // temp metadata write has no right to touch the current generation.
      if (Directory('${pending.path}/previous').existsSync() ||
          File('${pending.path}/intent.json').existsSync() ||
          File('${pending.path}/committed.json').existsSync())
        throw StateError('Unidentified restore state; preserved for review');
      if (current.existsSync()) _generation(current, requireDatabase: false);
      final request = RestoreRequest(
        'abandoned-${_nonce()}',
        'recovery',
        'Interrupted before request publication',
        '0' * 64,
      );
      await _json(requestFile, request.json);
      return _archive(request, RestoreOutcome.rolledBack, recovery: true);
    }
    final request = RestoreRequest.read(_read(requestFile));
    final intentFile = File('${pending.path}/intent.json');
    if (!intentFile.existsSync()) {
      if (Directory('${pending.path}/previous').existsSync())
        throw StateError('Missing restore intent');
      if (request.repair) {
        if (current.existsSync()) _generation(current, requireDatabase: false);
      } else {
        await _verified(adapters.inspect(database).$2);
      }
      return _archive(
        request,
        RestoreOutcome.rolledBack,
        recovery: true,
        repair: request.repair,
      );
    }
    final intent = _read(intentFile);
    if (intent['requestId'] != request.id)
      throw StateError('Restore intent mismatch');
    if (request.repair) {
      if (intent['mode'] != 'repair')
        throw StateError('Repair intent mismatch');
      return _finishRepair(request, intent, recovery: true);
    }
    if (intent['mode'] == 'repair')
      throw StateError('Ordinary restore cannot adopt repair intent');
    final committed = File('${pending.path}/committed.json');
    if (committed.existsSync()) {
      if (_read(committed)['requestId'] != request.id)
        throw StateError('Restore commit mismatch');
      var valid = false;
      try {
        await _verified(intent['newContentSha256'] as String);
        valid = true;
      } catch (_) {
        await closeConnections();
      }
      if (valid)
        return _archive(request, RestoreOutcome.installed, recovery: true);
    }
    final safety = Directory('${pending.path}/safety');
    final manifest = await adapters.validate(safety);
    if (manifest.contentSha256 != intent['oldContentSha256'])
      throw StateError('Safety snapshot mismatch');
    var alreadyOld = false;
    if (current.existsSync()) {
      try {
        _generation(current);
        alreadyOld = adapters.inspect(database).$2 == manifest.contentSha256;
      } catch (_) {
        /* Preserve invalid generation below. */
      }
    }
    if (!alreadyOld) {
      final rollback = Directory('${pending.path}/rollback');
      if (rollback.existsSync()) {
        _generation(rollback, requireDatabase: false);
        // A crash during copy can leave a partial file; preserve rather than reuse.
        await rollback.rename(
          '${pending.path}/rollback-incomplete-${_nonce()}',
        );
      }
      rollback.createSync();
      await _copy(
        File('${safety.path}/shop.sqlite'),
        File('${rollback.path}/shop.sqlite'),
      );
      if (adapters.inspect(File('${rollback.path}/shop.sqlite')).$2 !=
          manifest.contentSha256)
        throw StateError('Rollback candidate mismatch');
      if (current.existsSync()) {
        _generation(current);
        await current.rename('${pending.path}/rejected-${_nonce()}');
      }
      fault?.call(RestoreBoundary.rollbackPreserved);
      await rollback.rename(current.path);
      fault?.call(RestoreBoundary.rollbackInstalled);
    }
    await _verified(manifest.contentSha256);
    fault?.call(RestoreBoundary.rollbackVerified);
    return _archive(request, RestoreOutcome.rolledBack, recovery: true);
  }

  Future<Map<String, dynamic>> _rawGeneration(Directory directory) async {
    final type = FileSystemEntity.typeSync(directory.path, followLinks: false);
    if (type == FileSystemEntityType.notFound)
      return {'missingGeneration': true, 'files': <Object>[]};
    _generation(directory, requireDatabase: false);
    final files = directory.listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return {
      'missingGeneration': false,
      'files': [
        for (final file in files)
          {
            'name': file.uri.pathSegments.last,
            'bytes': file.lengthSync(),
            'sha256': await _digest(file),
          },
      ],
    };
  }

  Future<RestoreResult?> _savedRepair(RestoreRequest request) async {
    final archive = _archivePath(request.id);
    if (!archive.existsSync()) return null;
    _regular(archive, FileSystemEntityType.directory);
    if (jsonEncode(_read(File('${archive.path}/request.json'))) !=
        jsonEncode(request.json))
      throw StateError('Repair request payload conflict');
    return RestoreResult(
      RestoreOutcome.values.byName(
        _read(File('${archive.path}/result.json'))['outcome'] as String,
      ),
      archive,
    );
  }

  /// Explicit repair cannot roll back to a known-valid old database. Once its
  /// intent is durable, recovery finishes the approved retained candidate.
  Future<RestoreResult> repair(Directory candidate, RestoreRequest request) =>
      _exclusive(() async {
        if (!request.repair)
          throw ArgumentError('Explicit repair request required');
        await authority(request);
        if (pending.existsSync()) {
          await closeConnections();
          await _recover();
        }
        final saved = await _savedRepair(request);
        if (saved != null) return saved;
        final manifest = await backups.validate(candidate);
        if (manifest.databaseSha256 != request.databaseSha256)
          throw StateError('Repair candidate changed since preview');
        await closeConnections();
        if (FileSystemEntity.typeSync(current.path, followLinks: false) !=
            FileSystemEntityType.notFound)
          _generation(current, requireDatabase: false);
        var healthy = false;
        if (database.existsSync()) {
          try {
            await backups.schema.inspectClosed(database, home);
            healthy = true;
          } on UnsupportedRecoveryVersion catch (error) {
            if (error.actual != 0) rethrow;
          } catch (_) {
            /* Preserve unusable bytes without opening for write. */
          }
        }
        if (healthy)
          throw StateError('Active database is healthy; use ordinary restore');
        final original = await _rawGeneration(current);
        final marker = File('${home.path}/repair-required.json');
        final markerType = FileSystemEntity.typeSync(
          marker.path,
          followLinks: false,
        );
        if (markerType == FileSystemEntityType.notFound) {
          await _json(marker, {
            'format': 'munshi-repair-required',
            'version': 1,
          });
        } else {
          _regular(marker, FileSystemEntityType.file);
        }
        repairFault?.call(RepairBoundary.originalObserved);
        pending.createSync();
        try {
          await _json(File('${pending.path}/request.json'), request.json);
          repairFault?.call(RepairBoundary.requestSaved);
          final retained = Directory('${pending.path}/repair-candidate')
            ..createSync();
          for (final name in ['shop.sqlite', 'manifest.json']) {
            await _copy(
              File('${candidate.path}/$name'),
              File('${retained.path}/$name'),
            );
          }
          final checked = await backups.validate(retained);
          if (checked.databaseSha256 != request.databaseSha256 ||
              checked.contentSha256 != manifest.contentSha256)
            throw StateError('Retained repair candidate changed');
          repairFault?.call(RepairBoundary.candidateRetained);
          final originalFile = File('${pending.path}/original.json');
          await _json(originalFile, original);
          await _json(File('${pending.path}/intent.json'), {
            'requestId': request.id,
            'mode': 'repair',
            'newContentSha256': checked.contentSha256,
            'originalManifestSha256': await _digest(originalFile),
          });
          repairFault?.call(RepairBoundary.intentSaved);
          return await _finishRepair(
            request,
            _read(File('${pending.path}/intent.json')),
            recovery: false,
          );
        } catch (_) {
          await closeConnections();
          await _recover();
          rethrow;
        }
      });

  Future<RestoreResult> _finishRepair(
    RestoreRequest request,
    Map<String, dynamic> intent, {
    required bool recovery,
  }) async {
    final retained = Directory('${pending.path}/repair-candidate');
    final candidate = await adapters.validate(retained);
    if (candidate.databaseSha256 != request.databaseSha256 ||
        candidate.contentSha256 != intent['newContentSha256'])
      throw StateError('Approved repair candidate mismatch');
    final originalFile = File('${pending.path}/original.json');
    if (await _digest(originalFile) != intent['originalManifestSha256'])
      throw StateError('Original forensic manifest changed');
    final original = _read(originalFile);
    final previous = Directory('${pending.path}/previous');
    if (original['missingGeneration'] == true) {
      if (previous.existsSync())
        throw StateError(
          'Unexpected previous generation in missing-source repair',
        );
    } else if (previous.existsSync()) {
      if (jsonEncode(await _rawGeneration(previous)) != jsonEncode(original))
        throw StateError('Preserved original bytes changed');
    } else {
      if (jsonEncode(await _rawGeneration(current)) != jsonEncode(original))
        throw StateError('Original changed before preservation');
      await current.rename(previous.path);
    }
    repairFault?.call(
      recovery
          ? RepairBoundary.recoveryOriginalPreserved
          : RepairBoundary.originalPreserved,
    );
    var matches = false;
    if (current.existsSync()) {
      try {
        _generation(current);
        matches = adapters.inspect(database).$2 == candidate.contentSha256;
      } catch (_) {}
    }
    if (!matches) {
      final stage = Directory('${pending.path}/repair-stage-${_nonce()}')
        ..createSync();
      final staged = File('${stage.path}/shop.sqlite');
      await _copy(File('${retained.path}/shop.sqlite'), staged);
      if (await _digest(staged) != request.databaseSha256 ||
          adapters.inspect(staged).$2 != candidate.contentSha256)
        throw StateError('Repair stage mismatch');
      if (current.existsSync()) {
        _generation(current, requireDatabase: false);
        await current.rename('${pending.path}/rejected-repair-${_nonce()}');
      }
      await stage.rename(current.path);
    }
    repairFault?.call(
      recovery
          ? RepairBoundary.recoveryCandidateInstalled
          : RepairBoundary.candidateInstalled,
    );
    await _verified(candidate.contentSha256);
    repairFault?.call(
      recovery ? RepairBoundary.recoveryReopened : RepairBoundary.reopened,
    );
    final committed = File('${pending.path}/committed.json');
    if (committed.existsSync()) {
      if (_read(committed)['requestId'] != request.id ||
          _read(committed)['mode'] != 'repair')
        throw StateError('Repair commit mismatch');
    } else {
      await _json(committed, {'requestId': request.id, 'mode': 'repair'});
    }
    repairFault?.call(
      recovery ? RepairBoundary.recoveryCommitted : RepairBoundary.committed,
    );
    return _archive(
      request,
      RestoreOutcome.installed,
      recovery: recovery,
      repair: true,
    );
  }

  Future<RestoreResult> restore(Directory candidate, RestoreRequest request) =>
      _exclusive(() async {
        if (request.repair)
          throw ArgumentError('Use the explicit repair entry point');
        await authority(request);
        if (pending.existsSync()) {
          await closeConnections();
          await _recover();
        }
        final archive = _archivePath(request.id);
        if (archive.existsSync()) {
          _regular(archive, FileSystemEntityType.directory);
          if (jsonEncode(_read(File('${archive.path}/request.json'))) !=
              jsonEncode(request.json))
            throw StateError('Restore request payload conflict');
          return RestoreResult(
            RestoreOutcome.values.byName(
              _read(File('${archive.path}/result.json'))['outcome'] as String,
            ),
            archive,
          );
        }
        final candidateManifest = await backups.validate(candidate);
        if (candidateManifest.databaseSha256 != request.databaseSha256)
          throw StateError('Candidate changed since approval preview');
        fault?.call(RestoreBoundary.candidateValidated);
        await closeConnections();
        fault?.call(RestoreBoundary.connectionsClosed);
        _generation(current);
        if (request.upgradeFrom != null) {
          _verifyAdditive(
            database,
            File('${candidate.path}/shop.sqlite'),
            request.upgradeFrom!,
          );
        }
        pending.createSync();
        try {
          await _json(File('${pending.path}/request.json'), request.json);
          fault?.call(RestoreBoundary.requestSaved);
          final next = Directory('${pending.path}/next')..createSync();
          await _copy(
            File('${candidate.path}/shop.sqlite'),
            File('${next.path}/shop.sqlite'),
          );
          if (await _digest(File('${next.path}/shop.sqlite')) !=
                  request.databaseSha256 ||
              backups.schema.inspect(File('${next.path}/shop.sqlite')) !=
                  candidateManifest.contentSha256)
            throw StateError('Staged candidate changed');
          fault?.call(RestoreBoundary.candidateStaged);
          final safety = await adapters
              .inspect(database)
              .$1
              .create(database, Directory('${pending.path}/safety'));
          fault?.call(RestoreBoundary.safetyReady);
          await _json(File('${pending.path}/intent.json'), {
            'requestId': request.id,
            'oldContentSha256': safety.contentSha256,
            'newContentSha256': candidateManifest.contentSha256,
          });
          fault?.call(RestoreBoundary.intentSaved);
          _generation(current);
          await current.rename('${pending.path}/previous');
          fault?.call(RestoreBoundary.previousMoved);
          await next.rename(current.path);
          fault?.call(RestoreBoundary.candidateInstalled);
          await _verified(candidateManifest.contentSha256);
          fault?.call(RestoreBoundary.reopened);
          await _json(File('${pending.path}/committed.json'), {
            'requestId': request.id,
          });
          fault?.call(RestoreBoundary.committed);
          return await _archive(request, RestoreOutcome.installed);
        } catch (_) {
          await closeConnections();
          await _recover();
          rethrow;
        }
      });
}
