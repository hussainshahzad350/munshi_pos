import 'dart:convert';
import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'recovery_fixture.dart';
import 'repair_fixture.dart';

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

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_recovery_repair_');
  final sql = recoverySql();
  final schema = RecoverySchema(sql);
  final backups = BackupStore(schema);
  final approved = <String>[];
  Future<void> authority(RestoreRequest r) async {
    if (r.actor != 'manager') throw StateError('Denied');
    approved.add(jsonEncode(r.json));
  }

  RestoreCoordinator coordinator(
    Directory home, {
    void Function(RepairBoundary)? fault,
  }) => RestoreCoordinator(
    home,
    backups,
    authority: authority,
    closeConnections: () async {},
    verifyReopen: applicationReopen,
    repairFault: fault,
  );
  RestoreRequest request(
    String id,
    String hash, {
    String actor = 'manager',
    String reason = 'Synthetic reviewed repair',
  }) => RestoreRequest(id, actor, reason, hash, repair: true);
  try {
    final source = Directory('${dir.path}/source')..createSync();
    Directory('${source.path}/current').createSync();
    final sourceDb = await seedRecovery(
      File('${source.path}/current/shop.sqlite'),
      2000,
    );
    await sourceDb.close();
    final candidate = Directory('${dir.path}/candidate');
    final manifest = await backups.create(
      File('${source.path}/current/shop.sqlite'),
      candidate,
    );
    for (final kind in [
      'missing',
      'absent',
      'bytes',
      'empty',
      'stock',
      'sidecars',
    ]) {
      final home = await damagedHome(dir, 'case-$kind', kind);
      final original = await rawDescription(Directory('${home.path}/current'));
      final owner = ApplicationDatabase(home, sql, restoreAuthority: authority);
      try {
        await rejects(() => owner.start());
        equal(
          await rawDescription(Directory('${home.path}/current')),
          original,
        );
        await rejects(
          () => owner.use((db) => db.customSelect('SELECT 1').get()),
        );
        await rejects(
          () => owner.repair(
            candidate,
            RestoreRequest(
              'not-explicit',
              'manager',
              'Not explicit',
              manifest.databaseSha256,
            ),
          ),
        );
        await rejects(
          () => owner.repair(
            candidate,
            request('denied', manifest.databaseSha256, actor: 'cashier'),
          ),
        );
        await rejects(
          () => owner.repair(candidate, request('stale', '0' * 64)),
        );
        equal(
          await rawDescription(Directory('${home.path}/current')),
          original,
        );
        final result = await owner.repair(
          candidate,
          request('repair', manifest.databaseSha256),
        );
        equal(result.outcome, RestoreOutcome.installed);
        equal(schema.inspect(owner.dataFile), manifest.contentSha256);
        equal(
          await rawDescription(Directory('${result.archive.path}/previous')),
          original,
        );
        equal(
          jsonEncode(
            jsonDecode(
              File('${result.archive.path}/original.json').readAsStringSync(),
            ),
          ),
          original,
        );
        equal(
          (await backups.validate(
            Directory('${result.archive.path}/repair-candidate'),
          )).databaseSha256,
          manifest.databaseSha256,
        );
        equal(
          await owner.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT balance_paisa n FROM party_balances WHERE party_id='a'",
                        )
                        .getSingle())
                    .read<int>('n'),
          ),
          52000,
        );
        await owner.use(
          (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
            requestId: 'after-repair',
            actor: 'manager',
            date: '2026-10-29',
            customerId: 'a',
            accountId: 'bank',
            tenderPaisa: 1000,
            confirmed: true,
          ),
        );
        equal(
          (await owner.repair(
            Directory('${dir.path}/missing-backup'),
            request('repair', manifest.databaseSha256),
          )).outcome,
          RestoreOutcome.installed,
        );
        equal(
          await owner.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT balance_paisa n FROM party_balances WHERE party_id='a'",
                        )
                        .getSingle())
                    .read<int>('n'),
          ),
          51000,
        );
        await rejects(
          () => owner.repair(
            candidate,
            request(
              'repair',
              manifest.databaseSha256,
              reason: 'Changed reason',
            ),
          ),
        );
        await rejects(
          () => owner.restore(
            candidate,
            request('ordinary', manifest.databaseSha256),
          ),
        );
        await rejects(
          () => owner.repair(
            candidate,
            request('healthy', manifest.databaseSha256),
          ),
        );
      } finally {
        await owner.dispose();
      }
      final reopened = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: authority,
      );
      try {
        await reopened.start();
        equal(
          await reopened.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT count(*) n FROM requests WHERE id='after-repair'",
                        )
                        .getSingle())
                    .read<int>('n'),
          ),
          1,
        );
      } finally {
        await reopened.dispose();
      }
    }
    // A different recorded schema version is an upgrade/downgrade problem, not
    // evidence that financial history is corrupt and may be replaced as repair.
    for (final kind in ['older', 'future']) {
      final home = await damagedHome(dir, 'version-$kind', kind);
      final original = await rawDescription(Directory('${home.path}/current'));
      final app = ApplicationDatabase(home, sql, restoreAuthority: authority);
      try {
        await rejects(() => app.start());
        await rejects(
          () => app.repair(
            candidate,
            request('version', manifest.databaseSha256),
          ),
        );
        equal(
          await rawDescription(Directory('${home.path}/current')),
          original,
        );
        equal(Directory('${home.path}/restore-pending').existsSync(), false);
      } finally {
        await app.dispose();
      }
    }
    // Failure before intent aborts repair without claiming a usable old DB.
    // Failure after intent completes the retained selected backup on recovery.
    for (final phase in RepairBoundary.values.take(10)) {
      final home = await damagedHome(dir, 'fail-${phase.name}', 'sidecars');
      final original = await rawDescription(Directory('${home.path}/current'));
      var hit = false;
      await rejects(
        () => coordinator(
          home,
          fault: (at) {
            if (at == phase) {
              hit = true;
              throw StateError('Injected');
            }
          },
        ).repair(candidate, request('attempt', manifest.databaseSha256)),
      );
      equal(hit, true);
      final ready = phase.index >= RepairBoundary.intentSaved.index;
      if (ready) {
        equal(
          schema.inspect(File('${home.path}/current/shop.sqlite')),
          manifest.contentSha256,
        );
      } else {
        equal(
          await rawDescription(Directory('${home.path}/current')),
          original,
        );
        final owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: authority,
        );
        try {
          await rejects(() => owner.start());
          await rejects(
            () => owner.use((db) => db.customSelect('SELECT 1').get()),
          );
        } finally {
          await owner.dispose();
        }
      }
      if (phase != RepairBoundary.originalObserved) {
        final retry = await coordinator(home).repair(
          Directory('${dir.path}/missing-backup'),
          request('attempt', manifest.databaseSha256),
        );
        equal(
          retry.outcome,
          ready ? RestoreOutcome.installed : RestoreOutcome.rolledBack,
        );
        if (ready)
          equal(
            await rawDescription(Directory('${retry.archive.path}/previous')),
            original,
          );
      }
    }
    // Failed application verification leaves a durable repair blocked. Restart
    // can finish it; no corrupt generation is labelled a verified safety backup.
    final blocked = await damagedHome(dir, 'blocked', 'bytes');
    final blockedRaw = await rawDescription(
      Directory('${blocked.path}/current'),
    );
    final failing = RestoreCoordinator(
      blocked,
      backups,
      authority: authority,
      closeConnections: () async {},
      verifyReopen: (file) async {
        await applicationReopen(file);
        throw StateError('Application unavailable');
      },
    );
    await rejects(
      () => failing.repair(
        candidate,
        request('blocked', manifest.databaseSha256),
      ),
    );
    equal(Directory('${blocked.path}/restore-pending').existsSync(), true);
    equal(
      await rawDescription(
        Directory('${blocked.path}/restore-pending/previous'),
      ),
      blockedRaw,
    );
    // Destroying the retained candidate is a genuine integrity failure, not a
    // reason to open whichever active file happens to exist.
    final retained = File(
      '${blocked.path}/restore-pending/repair-candidate/shop.sqlite',
    );
    final bytes = retained.readAsBytesSync();
    await retained.writeAsString('Corrupt retained candidate', flush: true);
    final owner = ApplicationDatabase(
      blocked,
      sql,
      restoreAuthority: authority,
    );
    try {
      await rejects(() => owner.start());
      await rejects(() => owner.use((db) => db.customSelect('SELECT 1').get()));
    } finally {
      await owner.dispose();
    }
    await retained.writeAsBytes(bytes, flush: true);
    final resumed = ApplicationDatabase(
      blocked,
      sql,
      restoreAuthority: authority,
    );
    try {
      await resumed.start();
      equal(schema.inspect(resumed.dataFile), manifest.contentSha256);
    } finally {
      await resumed.dispose();
    }
    // Torn, unpublished request metadata cannot strand a missing-source repair
    // or authorize creating a new empty active database.
    final torn = await damagedHome(dir, 'torn', 'absent');
    final pending = Directory('${torn.path}/restore-pending')..createSync();
    File(
      '${pending.path}/request.json.unpublished.tmp',
    ).writeAsStringSync('{torn');
    equal(
      (await coordinator(torn).recover())?.outcome,
      RestoreOutcome.rolledBack,
    );
    equal(Directory('${torn.path}/current').existsSync(), false);
    equal(
      (await coordinator(torn).repair(
        candidate,
        request('after-torn', manifest.databaseSha256),
      )).outcome,
      RestoreOutcome.installed,
    );
    // A copy torn before intent is not a recoverable approved candidate. Keep
    // the original bytes and abort; only a new reviewed attempt may install.
    final partial = await damagedHome(dir, 'partial-copy', 'sidecars');
    final partialOriginal = await rawDescription(
      Directory('${partial.path}/current'),
    );
    final partialPending = Directory('${partial.path}/restore-pending')
      ..createSync();
    File('${partialPending.path}/request.json').writeAsStringSync(
      jsonEncode(request('partial-copy', manifest.databaseSha256).json),
      flush: true,
    );
    Directory('${partialPending.path}/repair-candidate').createSync();
    File(
      '${partialPending.path}/repair-candidate/shop.sqlite',
    ).writeAsStringSync('Torn copy', flush: true);
    final partialOwner = ApplicationDatabase(
      partial,
      sql,
      restoreAuthority: authority,
    );
    try {
      await rejects(() => partialOwner.start());
      equal(
        await rawDescription(Directory('${partial.path}/current')),
        partialOriginal,
      );
      equal(
        (await partialOwner.repair(
          Directory('${dir.path}/missing-backup'),
          request('partial-copy', manifest.databaseSha256),
        )).outcome,
        RestoreOutcome.rolledBack,
      );
      await rejects(
        () => partialOwner.use((db) => db.customSelect('SELECT 1').get()),
      );
      equal(
        (await partialOwner.repair(
          candidate,
          request('partial-retry', manifest.databaseSha256),
        )).outcome,
        RestoreOutcome.installed,
      );
    } finally {
      await partialOwner.dispose();
    }
    equal(approved.any((p) => jsonDecode(p)['repair'] == true), true);
    print(
      'PASS: $checks explicit-repair database/lifecycle assertions; forensic bytes, missing/corrupt/empty/cache-invalid originals, intent ordering, authority, blocked recovery and once-only retry.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
