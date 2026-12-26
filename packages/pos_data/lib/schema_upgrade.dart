import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'recovery.dart';

enum UpgradeBoundary {
  sourceValidated,
  safetyReady,
  copied,
  duringDdl,
  migrated,
  historicalVerified,
  candidateReady,
  planSaved,
}

String _nonce() => List.generate(
  16,
  (_) => Random.secure().nextInt(16).toRadixString(16),
).join();
void _directory(Directory directory) {
  if (FileSystemEntity.typeSync(directory.path, followLinks: false) !=
      FileSystemEntityType.directory)
    throw StateError('Regular upgrade directory required');
}

Future<void> _json(File file, Object value) async {
  if (file.existsSync()) throw StateError('Upgrade metadata exists');
  final temp = File('${file.path}.${_nonce()}.tmp');
  await temp.writeAsString(jsonEncode(value), flush: true);
  await temp.rename(file.path);
}

class UpgradePlan {
  final Directory directory;
  final String id, oldContentSha256, targetSchemaSha256;
  final BackupManifest candidate;
  final int sourceVersion;
  UpgradePlan._(
    this.directory,
    this.id,
    this.oldContentSha256,
    this.targetSchemaSha256,
    this.candidate,
    this.sourceVersion,
  );
  Directory get backup => Directory('${directory.path}/candidate');
  RestoreRequest request({String? attempt}) {
    if (attempt != null && !RegExp(r'^[a-z0-9_-]{1,16}$').hasMatch(attempt))
      throw ArgumentError('Invalid upgrade attempt');
    return RestoreRequest(
      attempt == null ? id : '$id-$attempt',
      'schema-upgrade',
      'Verified additive schema upgrade',
      candidate.databaseSha256,
      upgradeFrom: sourceVersion,
    );
  }
}

/// Prepares on a closed copy. The live original is changed only by the existing
/// recoverable restore mechanism after canonical and historical validation.
class SchemaUpgrader {
  final Directory home;
  final List<String> migrations;
  final RecoveryAdapters adapters;
  final void Function(UpgradeBoundary)? fault;
  SchemaUpgrader(
    this.home,
    List<String> migrations,
    this.adapters, {
    this.fault,
  }) : migrations = List.unmodifiable(migrations);
  Future<UpgradePlan> prepare(File source) async {
    _directory(home);
    final (old, oldHash) = await adapters.inspectClosed(source, home);
    final target = adapters.current;
    if (old.schema.version >= target.schema.version ||
        migrations.length != target.schema.version)
      throw StateError('Forward upgrade required');
    fault?.call(UpgradeBoundary.sourceValidated);
    final id =
        'upgrade-${old.schema.version}-${target.schema.version}-${sha256.convert(utf8.encode('$oldHash:${target.schema.schemaSha256}')).toString().substring(0, 24)}';
    final root = Directory('${home.path}/upgrades');
    if (!root.existsSync()) root.createSync();
    _directory(root);
    final directory = Directory('${root.path}/$id');
    final planFile = File('${directory.path}/plan.json');
    if (directory.existsSync()) {
      _directory(directory);
      if (planFile.existsSync()) {
        final metadata = jsonDecode(planFile.readAsStringSync()) as Map;
        final before = await adapters.validate(
          Directory('${directory.path}/before'),
        );
        final after = await target.validate(
          Directory('${directory.path}/candidate'),
        );
        if (metadata['oldContentSha256'] != oldHash ||
            metadata['targetSchemaSha256'] != target.schema.schemaSha256 ||
            before.contentSha256 != oldHash ||
            metadata['candidateSha256'] != after.databaseSha256 ||
            old.schema.preservedContent(
                  File('${directory.path}/candidate/shop.sqlite'),
                ) !=
                oldHash)
          throw StateError('Saved upgrade plan mismatch');
        return UpgradePlan._(
          directory,
          id,
          oldHash,
          target.schema.schemaSha256,
          after,
          old.schema.version,
        );
      }
      // An interrupted preparation is not a published plan. Preserve it and
      // prepare anew; no live file or backup artifact is deleted.
      await directory.rename('${root.path}/abandoned-$id-${_nonce()}');
    }
    directory.createSync();
    final before = await old.create(
      source,
      Directory('${directory.path}/before'),
    );
    if (before.contentSha256 != oldHash)
      throw StateError('Source changed during upgrade preview');
    fault?.call(UpgradeBoundary.safetyReady);
    final working = File('${directory.path}/working.sqlite');
    await File('${directory.path}/before/shop.sqlite').copy(working.path);
    final handle = working.openSync(mode: FileMode.append);
    handle.flushSync();
    handle.closeSync();
    fault?.call(UpgradeBoundary.copied);
    final db = sqlite3.open(working.path);
    try {
      db.execute('PRAGMA foreign_keys=ON; PRAGMA synchronous=FULL;');
      for (var v = old.schema.version + 1; v <= target.schema.version; v++) {
        final sql = migrations[v - 1];
        final commit = RegExp(r'\bCOMMIT;\s*$').firstMatch(sql);
        if (commit == null)
          throw StateError('Canonical migration must end in COMMIT');
        db.execute(sql.substring(0, commit.start));
        fault?.call(UpgradeBoundary.duringDdl);
        db.execute(sql.substring(commit.start));
      }
    } finally {
      db.close();
    }
    fault?.call(UpgradeBoundary.migrated);
    target.schema.inspect(working);
    if (old.schema.preservedContent(working) != oldHash)
      throw StateError('Upgrade changed pre-existing data');
    fault?.call(UpgradeBoundary.historicalVerified);
    final after = await target.create(
      working,
      Directory('${directory.path}/candidate'),
    );
    fault?.call(UpgradeBoundary.candidateReady);
    await _json(planFile, {
      'oldContentSha256': oldHash,
      'targetSchemaSha256': target.schema.schemaSha256,
      'candidateSha256': after.databaseSha256,
    });
    fault?.call(UpgradeBoundary.planSaved);
    return UpgradePlan._(
      directory,
      id,
      oldHash,
      target.schema.schemaSha256,
      after,
      old.schema.version,
    );
  }

  Future<RestoreResult> install(
    UpgradePlan plan, {
    String? attempt,
    required Future<void> Function(File) verifyReopen,
    void Function(RestoreBoundary)? restoreFault,
  }) async {
    final request = plan.request(attempt: attempt);
    final coordinator = RestoreCoordinator(
      home,
      adapters.current,
      compatibleSchemas: adapters.stores.values.map((s) => s.schema),
      authority: (r) async {
        if (jsonEncode(r.json) != jsonEncode(request.json) ||
            plan.targetSchemaSha256 != adapters.current.schema.schemaSha256)
          throw StateError('Upgrade request mismatch');
        final (_, current) = await adapters.inspectClosed(
          File('${home.path}/current/shop.sqlite'),
          home,
        );
        if (current != plan.oldContentSha256)
          throw StateError('Upgrade original changed');
      },
      closeConnections: () async {},
      verifyReopen: verifyReopen,
      fault: restoreFault,
    );
    return coordinator.restore(plan.backup, request);
  }
}
