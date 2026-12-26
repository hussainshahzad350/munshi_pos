import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() action) async {
  var failed = false;
  try {
    await action();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Directory homeAt(Directory parent, String name) {
  final home = Directory('${parent.path}/$name')..createSync();
  Directory('${home.path}/current').createSync();
  return home;
}

Future<void> cloneBackup(Directory source, Directory target) async {
  target.createSync();
  for (final name in ['shop.sqlite', 'manifest.json']) {
    await File('${source.path}/$name').copy('${target.path}/$name');
  }
}

Future<void> rehash(Directory backup) async {
  final db = File('${backup.path}/shop.sqlite');
  final file = File('${backup.path}/manifest.json');
  final m = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  m['databaseSha256'] = (await sha256.bind(db.openRead()).first).toString();
  m['bytes'] = db.lengthSync();
  await file.writeAsString(jsonEncode(m), flush: true);
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_recovery_test_');
  final schema = RecoverySchema(recoverySql());
  final backups = BackupStore(schema);
  try {
    final liveHome = homeAt(dir, 'live');
    final liveFile = File('${liveHome.path}/current/shop.sqlite');
    final live = await seedRecovery(liveFile, 1000);
    try {
      equal(File('${liveFile.path}-wal').lengthSync() > 0, true);
      final committed = schema.inspect(liveFile);
      final uncommitted = sqlite3.open(liveFile.path);
      try {
        uncommitted.execute(
          "BEGIN IMMEDIATE; INSERT INTO parties VALUES ('uncommitted','customer','Never committed');",
        );
        final saved = await backups.create(
          liveFile,
          Directory('${dir.path}/live-backup'),
        );
        equal(saved.contentSha256, committed);
        equal(
          (await backups.validate(
            Directory('${dir.path}/live-backup'),
          )).contentSha256,
          committed,
        );
      } finally {
        uncommitted.execute('ROLLBACK');
        uncommitted.close();
      }
      await PositiveStockWriter(live, (_, _, _) async {}).collect(
        requestId: 'later',
        actor: 'manager',
        date: '2026-10-29',
        customerId: 'a',
        accountId: 'bank',
        tenderPaisa: 1000,
        confirmed: true,
      );
      equal(schema.inspect(liveFile) == committed, false);
      final snapshot = sqlite3.open(
        '${dir.path}/live-backup/shop.sqlite',
        mode: OpenMode.readOnly,
      );
      try {
        equal(
          snapshot
              .select(
                "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
              )
              .single
              .values
              .single,
          51000,
        );
        equal(
          snapshot
              .select(
                "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
              )
              .single
              .values
              .single,
          162000,
        );
        equal(
          snapshot
              .select(
                "SELECT balance_paisa FROM expected_money WHERE account_id='bank'",
              )
              .single
              .values
              .single,
          640900,
        );
        equal(
          snapshot
              .select(
                "SELECT value_paisa FROM stock_balances WHERE product_id='rice'",
              )
              .single
              .values
              .single,
          250470,
        );
        equal(
          snapshot
              .select('SELECT count(*) FROM collection_reattributions')
              .single
              .values
              .single,
          1,
        );
        equal(
          snapshot
              .select('SELECT waiver_loss_paisa FROM recorded_earnings')
              .single
              .values
              .single,
          10000,
        );
      } finally {
        snapshot.close();
      }
    } finally {
      await live.close();
    }
    final candidateSource = homeAt(dir, 'candidate-source');
    final candidateDb = await seedRecovery(
      File('${candidateSource.path}/current/shop.sqlite'),
      2000,
    );
    await candidateDb.close();
    final candidate = Directory('${dir.path}/candidate');
    final manifest = await backups.create(
      File('${candidateSource.path}/current/shop.sqlite'),
      candidate,
    );
    // Validation must reject actual corruptions even after recomputing byte hashes.
    for (final type in [
      'bytes',
      'schema',
      'stock',
      'foreign-key',
      'missing-request',
      'negative-dues',
      'sidecar',
      'manifest',
    ]) {
      final bad = Directory('${dir.path}/bad-$type');
      await cloneBackup(candidate, bad);
      if (type == 'bytes') {
        final file = File('${bad.path}/shop.sqlite');
        final handle = file.openSync(mode: FileMode.append);
        handle.writeByteSync(1);
        handle.closeSync();
      } else if (type == 'sidecar') {
        File('${bad.path}/shop.sqlite-wal').writeAsStringSync('unexpected');
      } else if (type == 'manifest') {
        File('${bad.path}/manifest.json').writeAsStringSync('{broken');
      } else {
        final db = sqlite3.open('${bad.path}/shop.sqlite');
        try {
          db.execute(switch (type) {
            'schema' => 'DROP TRIGGER documents_no_update',
            'stock' =>
              "UPDATE stock_balances SET quantity_base=quantity_base+1 WHERE product_id='rice'",
            'foreign-key' =>
              "INSERT INTO party_entries VALUES ('orphan','absent','a','correction',1)",
            'missing-request' =>
              "INSERT INTO documents VALUES ('orphan','orphan','test','manager','2026-10-29','2026-10-29','Asia/Karachi','Invalid',NULL)",
            _ =>
              "INSERT INTO party_entries VALUES ('negative','opening:opening-a','a','correction',-1000000)",
          });
        } finally {
          db.close();
        }
        await rehash(bad);
      }
      await rejects(() => backups.validate(bad));
    }
    await rejects(
      () => backups.create(
        File('${candidateSource.path}/current/shop.sqlite'),
        candidate,
      ),
    );
    // Per-phase exceptions must retain the old generation until durable commit.
    for (final at in RestoreBoundary.values.take(12)) {
      final home = homeAt(dir, 'fail-${at.name}');
      final file = File('${home.path}/current/shop.sqlite');
      final db = await seedRecovery(file, 1000);
      await db.close();
      final old = schema.inspect(file);
      var hit = false;
      final coordinator = RestoreCoordinator(
        home,
        backups,
        authority: (r) async {
          if (r.actor != 'manager') throw StateError('Denied');
        },
        closeConnections: () async {},
        verifyReopen: applicationReopen,
        fault: (phase) {
          if (phase == at) {
            hit = true;
            throw StateError('Injected ${at.name}');
          }
        },
      );
      final request = RestoreRequest(
        'test-${at.name.toLowerCase()}',
        'manager',
        'Synthetic restore',
        manifest.databaseSha256,
      );
      await rejects(() => coordinator.restore(candidate, request));
      equal(hit, true);
      final committed = [
        RestoreBoundary.committed,
        RestoreBoundary.archivePrepared,
        RestoreBoundary.archived,
      ].contains(at);
      equal(schema.inspect(file), committed ? manifest.contentSha256 : old);
      equal(await coordinator.recover(), null);
      if (at.index >= RestoreBoundary.requestSaved.index) {
        final retry = await coordinator.restore(
          Directory('${dir.path}/missing-backup'),
          request,
        );
        equal(
          retry.outcome,
          committed ? RestoreOutcome.installed : RestoreOutcome.rolledBack,
        );
        await rejects(
          () => coordinator.restore(
            candidate,
            RestoreRequest(
              request.id,
              'manager',
              'Changed reason',
              manifest.databaseSha256,
            ),
          ),
        );
        await rejects(
          () => coordinator.restore(
            candidate,
            RestoreRequest(
              request.id,
              'cashier',
              request.reason,
              manifest.databaseSha256,
            ),
          ),
        );
        if (at.index >= RestoreBoundary.safetyReady.index)
          equal(
            (await backups.validate(
              Directory('${retry.archive.path}/safety'),
            )).contentSha256,
            old,
          );
      }
    }
    // Application reopen failure must roll back using the safety snapshot.
    final failureHome = homeAt(dir, 'reopen-failure');
    final failureFile = File('${failureHome.path}/current/shop.sqlite');
    final originalDb = await seedRecovery(failureFile, 1000);
    await originalDb.close();
    final old = schema.inspect(failureFile);
    final failure = RestoreCoordinator(
      failureHome,
      backups,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: (f) async {
        await applicationReopen(f);
        if (schema.inspect(f) == manifest.contentSha256)
          throw StateError('Application reopen failed');
      },
    );
    await rejects(
      () => failure.restore(
        candidate,
        RestoreRequest(
          'reopen',
          'manager',
          'Synthetic reopen failure',
          manifest.databaseSha256,
        ),
      ),
    );
    equal(schema.inspect(failureFile), old);
    // Refuse authority, changed previews, and unknown files before moving data.
    final untouched = homeAt(dir, 'untouched');
    final untouchedFile = File('${untouched.path}/current/shop.sqlite');
    final untouchedDb = await seedRecovery(untouchedFile, 1000);
    await untouchedDb.close();
    final untouchedHash = schema.inspect(untouchedFile);
    final denied = RestoreCoordinator(
      untouched,
      backups,
      authority: (_) async {
        throw StateError('Denied');
      },
      closeConnections: () async {},
      verifyReopen: applicationReopen,
    );
    await rejects(
      () => denied.restore(
        candidate,
        RestoreRequest(
          'denied',
          'cashier',
          'Synthetic denied',
          manifest.databaseSha256,
        ),
      ),
    );
    final allowed = RestoreCoordinator(
      untouched,
      backups,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: applicationReopen,
    );
    await rejects(
      () => allowed.restore(
        candidate,
        RestoreRequest('stale', 'manager', 'Changed preview', '0' * 64),
      ),
    );
    File(
      '${untouched.path}/current/user-notes.txt',
    ).writeAsStringSync('Preserve unrelated work');
    await rejects(
      () => allowed.restore(
        candidate,
        RestoreRequest(
          'unexpected',
          'manager',
          'Unexpected file',
          manifest.databaseSha256,
        ),
      ),
    );
    equal(schema.inspect(untouchedFile), untouchedHash);
    equal(
      File('${untouched.path}/current/user-notes.txt').readAsStringSync(),
      'Preserve unrelated work',
    );
    // Same-home operations must fail busy instead of interleaving swaps.
    final concurrentHome = homeAt(dir, 'concurrent');
    final concurrentFile = File('${concurrentHome.path}/current/shop.sqlite');
    final concurrentDb = await seedRecovery(concurrentFile, 1000);
    await concurrentDb.close();
    final second = RestoreCoordinator(
      concurrentHome,
      backups,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: applicationReopen,
    );
    final first = RestoreCoordinator(
      concurrentHome,
      backups,
      authority: (_) async {},
      closeConnections: () async {
        await rejects(
          () => second.restore(
            candidate,
            RestoreRequest(
              'second',
              'manager',
              'Concurrent',
              manifest.databaseSha256,
            ),
          ),
        );
      },
      verifyReopen: applicationReopen,
    );
    equal(
      (await first.restore(
        candidate,
        RestoreRequest('first', 'manager', 'First', manifest.databaseSha256),
      )).outcome,
      RestoreOutcome.installed,
    );
    equal(schema.inspect(concurrentFile), manifest.contentSha256);
    // Exercise closing actual Drift and native reader connections before rename.
    final closeHome = homeAt(dir, 'actual-close');
    final closeFile = File('${closeHome.path}/current/shop.sqlite');
    final activeWriter = await seedRecovery(closeFile, 1000);
    final activeReader = sqlite3.open(closeFile.path);
    activeReader.execute('BEGIN');
    activeReader.select('SELECT * FROM documents');
    var closes = 0;
    final closer = RestoreCoordinator(
      closeHome,
      backups,
      authority: (_) async {},
      closeConnections: () async {
        if (closes++ == 0) {
          await activeWriter.close();
          activeReader.close();
        }
      },
      verifyReopen: applicationReopen,
    );
    try {
      equal(
        (await closer.restore(
          candidate,
          RestoreRequest(
            'closed',
            'manager',
            'Actual connection close',
            manifest.databaseSha256,
          ),
        )).outcome,
        RestoreOutcome.installed,
      );
      equal(closes, 1);
      equal(schema.inspect(closeFile), manifest.contentSha256);
    } finally {
      if (closes == 0) {
        await activeWriter.close();
        activeReader.close();
      }
    }
    // A second interruption during rollback and an empty partial copy are safe.
    final partialHome = homeAt(dir, 'partial-rollback');
    final partialFile = File('${partialHome.path}/current/shop.sqlite');
    final partialDb = await seedRecovery(partialFile, 1000);
    await partialDb.close();
    final partialHash = schema.inspect(partialFile);
    final interrupted = RestoreCoordinator(
      partialHome,
      backups,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: applicationReopen,
      fault: (at) {
        if ([
          RestoreBoundary.candidateInstalled,
          RestoreBoundary.rollbackPreserved,
        ].contains(at))
          throw StateError('Interrupted twice');
      },
    );
    await rejects(
      () => interrupted.restore(
        candidate,
        RestoreRequest(
          'partial',
          'manager',
          'Interrupted rollback',
          manifest.databaseSha256,
        ),
      ),
    );
    final rollback = Directory('${partialHome.path}/restore-pending/rollback');
    await rollback.rename(
      '${partialHome.path}/restore-pending/rollback-preserved-simulation',
    );
    rollback.createSync();
    final resumed = RestoreCoordinator(
      partialHome,
      backups,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: applicationReopen,
    );
    equal((await resumed.recover())?.outcome, RestoreOutcome.rolledBack);
    equal(schema.inspect(partialFile), partialHash);
    equal(await resumed.recover(), null);
    // A torn unpublished request file cannot authorize a generation rename.
    final abandoned = Directory('${partialHome.path}/restore-pending')
      ..createSync();
    File(
      '${abandoned.path}/request.json.partial.tmp',
    ).writeAsStringSync('{torn');
    equal((await resumed.recover())?.outcome, RestoreOutcome.rolledBack);
    equal(schema.inspect(partialFile), partialHash);
    // Invalid IDs cannot turn an archive rename into a move outside the data home.
    await rejects(
      () async => RestoreRequest(
        '../outside',
        'manager',
        'Invalid',
        manifest.databaseSha256,
      ),
    );
    print(
      'PASS: $checks backup/restore database assertions; live WAL, rejected corruption, every restore exception phase, safety rollback, retry and real OS lock.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
