import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'application_database.dart';
import 'authentication.dart';
import 'credentials.dart';
import 'recovery.dart';
import 'database.dart';
import 'cleanup_cutover.dart';
import 'package:drift/drift.dart' show Variable;
part 'backup_schedule.dart';
part 'external_backups.dart';
part 'retention_preview.dart';
part 'retention_cleanup.dart';

enum LocalBackupBoundary {
  intentSaved,
  snapshotSaved,
  restoreTested,
  resultSaved,
}

class LocalBackupStatus {
  final String location;
  final String? lastVerifiedUtc, lastAttemptUtc;
  final bool latestAttemptVerified;
  final int verifiedCount, failedCount;
  const LocalBackupStatus(
    this.location, {
    this.lastVerifiedUtc,
    this.lastAttemptUtc,
    this.latestAttemptVerified = false,
    this.verifiedCount = 0,
    this.failedCount = 0,
  });
}

/// Manual local protection only; never changes the active generation.
class LocalBackups {
  final ApplicationDatabase owner;
  final AuthRuntime runtime;
  final void Function(LocalBackupBoundary)? fault;
  LocalBackups(this.owner, this.runtime, {this.fault});
  Directory get _root => Directory('${owner.home.path}/local-backups');
  Directory get _records => Directory('${_root.path}/records');
  Directory get _snapshots => Directory('${_root.path}/snapshots');
  Directory get _tests => Directory('${_root.path}/restore-tests');
  void _directory(Directory directory) {
    final type = FileSystemEntity.typeSync(directory.path, followLinks: false);
    if (type == FileSystemEntityType.notFound)
      directory.createSync();
    else if (type != FileSystemEntityType.directory)
      throw StateError('Backup directory is not regular');
  }

  void _prepare() {
    _directory(_root);
    _directory(_records);
    _directory(_snapshots);
    _directory(_tests);
  }

  Map<String, dynamic> _read(File file) {
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        file.lengthSync() > 16384) {
      throw StateError('Invalid backup record');
    }
    final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    if (data['format'] != 1 ||
        data['actor'] is! String ||
        data['request'] is! String ||
        data['sequence'] is! int ||
        (data['sequence'] as int) < 1 ||
        !['started', 'failed', 'verified'].contains(data['state']) ||
        DateTime.tryParse(data['startedUtc'] as String)?.isUtc != true ||
        (data['state'] == 'verified' &&
            (DateTime.tryParse(data['verifiedUtc'] as String)?.isUtc != true ||
                !RegExp(
                  r'^[a-f0-9]{64}$',
                ).hasMatch(data['sha256'] as String)))) {
      throw StateError('Invalid backup record');
    }
    final key = _key(data['request'] as String);
    if (file.uri.pathSegments.last != '$key.json')
      throw StateError('Backup request mismatch');
    return data;
  }

  String _key(String request) =>
      sha256.convert(utf8.encode(request)).toString();
  Future<void> _write(File file, Map<String, dynamic> data) async {
    final pending = File('${file.path}.pending-${secureHex(8)}');
    await pending.writeAsString(jsonEncode(data), flush: true);
    await pending.rename(file.path);
  }

  List<(File, Map<String, dynamic>)> _all() {
    return [
      for (final entity in _records.listSync())
        if (entity.path.endsWith('.json'))
          (File(entity.path), _read(File(entity.path))),
    ];
  }

  Future<String> _admin(String session, Authentication auth) async {
    final user = await auth.current(session);
    if (user.role != 'admin') throw AuthenticationFailure();
    return user.id;
  }

  Future<LocalBackupStatus> status(String session) => owner.use((db) async {
    await _admin(session, Authentication(db, runtime));
    _prepare();
    return _status(db);
  });
  Future<LocalBackupStatus> _status(MunshiDatabase db) async {
    final retired = await RetentionCleanup(this)._retired(db);
    final records = _all()
      ..sort(
        (a, b) => (b.$2['sequence'] as int).compareTo(a.$2['sequence'] as int),
      );
    String? verified;
    var count = 0, failures = 0, latest = false;
    for (var i = 0; i < records.length; i++) {
      final data = records[i].$2;
      final id = _key(data['request'] as String);
      if (retired[id] == data['sha256'] &&
          FileSystemEntity.typeSync(
                '${_snapshots.path}/$id',
                followLinks: false,
              ) ==
              FileSystemEntityType.notFound)
        continue;
      var valid = false;
      if (data['state'] == 'verified') {
        try {
          final manifest = await owner.backups.validate(
            Directory('${_snapshots.path}/${_key(data['request'] as String)}'),
          );
          valid = manifest.databaseSha256 == data['sha256'];
        } catch (_) {
          valid = false;
        }
      }
      if (valid) {
        count++;
        verified ??= data['verifiedUtc'] as String;
      } else {
        failures++;
      }
      if (i == 0) latest = valid;
    }
    return LocalBackupStatus(
      _snapshots.path,
      lastVerifiedUtc: verified,
      lastAttemptUtc: records.isEmpty
          ? null
          : records.first.$2['startedUtc'] as String,
      latestAttemptVerified: latest,
      verifiedCount: count,
      failedCount: failures,
    );
  }

  Future<LocalBackupStatus> create(String session, String requestId) =>
      owner.use((db) async {
        final actor = await _admin(session, Authentication(db, runtime));
        return _create(db, actor, requestId);
      });

  Future<LocalBackupStatus> _create(
    MunshiDatabase db,
    String actor,
    String requestId,
  ) async {
    if (requestId.isEmpty || requestId.length > 160)
      throw ArgumentError('Backup request required');
    _prepare();
    if (RetentionCleanup(this)._held().contains(_key(requestId)))
      throw StateError('Backup request is held or retired by cleanup');
    final key = _key(requestId),
        receipt = File('${_records.path}/${_key(requestId)}.json');
    late Map<String, dynamic> record;
    if (receipt.existsSync()) {
      record = _read(receipt);
      if (record['actor'] != actor || record['request'] != requestId)
        throw AuthenticationFailure('Backup request conflict');
    } else {
      final sequence =
          _all().fold<int>(
            0,
            (max, e) =>
                (e.$2['sequence'] as int) > max ? e.$2['sequence'] as int : max,
          ) +
          1;
      record = {
        'format': 1,
        'actor': actor,
        'request': requestId,
        'sequence': sequence,
        'startedUtc': DateTime.now().toUtc().toIso8601String(),
        'state': 'started',
      };
      await _write(receipt, record);
    }
    final snapshot = Directory('${_snapshots.path}/$key');
    try {
      fault?.call(LocalBackupBoundary.intentSaved);
      if (FileSystemEntity.typeSync(snapshot.path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        await owner.backups.create(owner.dataFile, snapshot);
      }
      final manifest = await owner.backups.validate(snapshot);
      if (record['state'] == 'verified') {
        if (record['sha256'] != manifest.databaseSha256)
          throw StateError('Verified snapshot changed');
        return await _status(db);
      }
      fault?.call(LocalBackupBoundary.snapshotSaved);
      await _testRestore(snapshot, manifest, actor);
      fault?.call(LocalBackupBoundary.restoreTested);
      // Check the retained source again; the test may not certify changed bytes.
      if ((await owner.backups.validate(snapshot)).databaseSha256 !=
          manifest.databaseSha256)
        throw StateError('Backup changed during test');
      record = {
        ...record,
        'state': 'verified',
        'sha256': manifest.databaseSha256,
        'verifiedUtc': DateTime.now().toUtc().toIso8601String(),
      };
      await _write(receipt, record);
      fault?.call(LocalBackupBoundary.resultSaved);
      return await _status(db);
    } catch (_) {
      // A lost response after the durable success must not erase that result.
      if (record['state'] != 'verified')
        await _write(receipt, {...record, 'state': 'failed'});
      rethrow;
    }
  }

  Future<void> _testRestore(
    Directory snapshot,
    BackupManifest manifest,
    String actor,
  ) async {
    final home = _tests.createTempSync('probe-');
    final probePath = home.path,
        snapshotPath = snapshot.path,
        sql = owner.migrations,
        databaseSha = manifest.databaseSha256,
        contentSha = manifest.contentSha256;
    var passed = false;
    try {
      await Isolate.run(
        () => _restoreProbe(
          probePath,
          snapshotPath,
          sql,
          databaseSha,
          contentSha,
          actor,
        ),
      );
      passed = true;
    } finally {
      // Keep unsuccessful probes for investigation. No retained backup is pruned.
      if (passed) {
        final base = _tests.resolveSymbolicLinksSync(),
            target = home.resolveSymbolicLinksSync();
        if (!target.startsWith('$base${Platform.pathSeparator}probe-'))
          throw StateError('Unsafe probe cleanup');
        home.deleteSync(recursive: true);
      }
    }
  }
}

// Separate isolate and query executors keep verification independent of the
// active database's Drift runtime and avoid blocking the Flutter UI isolate.
Future<void> _restoreProbe(
  String homePath,
  String snapshotPath,
  List<String> sql,
  String databaseSha,
  String contentSha,
  String actor,
) async {
  final probe = ApplicationDatabase(
    Directory(homePath),
    sql,
    restoreAuthority: (request) async {
      if (request.id != 'local-backup-test' ||
          request.actor != actor ||
          request.databaseSha256 != databaseSha ||
          request.reason != 'Isolated local backup verification' ||
          request.repair ||
          request.upgradeFrom != null) {
        throw AuthenticationFailure();
      }
    },
  );
  try {
    await probe.start();
    final result = await probe.restore(
      Directory(snapshotPath),
      RestoreRequest(
        'local-backup-test',
        actor,
        'Isolated local backup verification',
        databaseSha,
      ),
    );
    if (result.outcome != RestoreOutcome.installed ||
        probe.schema.inspect(probe.dataFile) != contentSha) {
      throw StateError('Isolated restore differs from snapshot');
    }
    await probe.use((restored) async {
      final integrity = await restored
          .customSelect('PRAGMA integrity_check')
          .get();
      if (integrity.single.data.values.single != 'ok' ||
          (await restored.customSelect('PRAGMA foreign_key_check').get())
              .isNotEmpty) {
        throw StateError('Isolated restore failed integrity');
      }
    });
  } finally {
    await probe.dispose();
  }
}
