import 'dart:async';
import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'crash_support.dart';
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

Future<void> main() async {
  final dir = Directory.current.createTempSync(
    'synthetic_recovery_application_',
  );
  final sql = recoverySql();
  Future<void> authority(RestoreRequest r) async {
    if (r.actor != 'manager') throw StateError('Denied');
  }

  ApplicationDatabase app(Directory home) =>
      ApplicationDatabase(home, sql, restoreAuthority: authority);
  try {
    final home = Directory('${dir.path}/shop');
    var owner = app(home);
    try {
      await rejects(() => owner.use((db) => db.customSelect('SELECT 1').get()));
      await owner.start();
      equal(
        await owner.use(
          (db) async =>
              (await db.customSelect('PRAGMA user_version').getSingle())
                  .data
                  .values
                  .single,
        ),
        7,
      );
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect('SELECT count(*) n FROM documents')
                      .getSingle())
                  .read<int>('n'),
        ),
        0,
      );
      final second = app(home);
      try {
        await rejects(() => second.start());
      } finally {
        await second.dispose();
      }
    } finally {
      await owner.dispose();
    }
    final initial = await seedRecovery(
      File('${home.path}/current/shop.sqlite'),
      1000,
    );
    await initial.close();
    owner = app(home);
    await owner.start();
    try {
      final original = await owner.backup(Directory('${dir.path}/original'));
      final source = Directory('${dir.path}/source')..createSync();
      Directory('${source.path}/current').createSync();
      final replacementDb = await seedRecovery(
        File('${source.path}/current/shop.sqlite'),
        2000,
      );
      await replacementDb.close();
      final candidate = Directory('${dir.path}/candidate');
      final manifest = await owner.backups.create(
        File('${source.path}/current/shop.sqlite'),
        candidate,
      );
      final gate = Completer<void>();
      final entered = Completer<void>();
      final first = owner.use((db) async {
        entered.complete();
        await gate.future;
        return 1;
      });
      await entered.future;
      final restore = owner.restore(
        candidate,
        RestoreRequest(
          'queued',
          'manager',
          'Queued maintenance',
          manifest.databaseSha256,
        ),
      );
      final after = owner.use((db) async {
        await PositiveStockWriter(db, (_, _, _) async {}).collect(
          requestId: 'after-restore',
          actor: 'manager',
          date: '2026-10-29',
          customerId: 'a',
          accountId: 'bank',
          tenderPaisa: 1000,
          confirmed: true,
        );
        return (await db
                .customSelect(
                  "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                )
                .getSingle())
            .data
            .values
            .single;
      });
      equal(Directory('${home.path}/restore-pending').existsSync(), false);
      gate.complete();
      equal(await first, 1);
      equal((await restore).outcome, RestoreOutcome.installed);
      equal(
        await after,
        51000,
      ); // Replacement 52000, then the queued actual receipt.
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect(
                        "SELECT count(*) n FROM requests WHERE id='after-restore'",
                      )
                      .getSingle())
                  .read<int>('n'),
        ),
        1,
      );
      final snapshot = await owner.backup(Directory('${dir.path}/after'));
      equal(snapshot.contentSha256 == manifest.contentSha256, false);
      equal(
        (await owner.backups.validate(
          Directory('${dir.path}/original'),
        )).contentSha256,
        original.contentSha256,
      );
      await rejects(
        () => owner.restore(
          candidate,
          RestoreRequest(
            'denied',
            'cashier',
            'Denied maintenance',
            manifest.databaseSha256,
          ),
        ),
      );
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect(
                        "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                      )
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        51000,
      );
      // Retrying a completed restore must not erase later financial postings.
      equal(
        (await owner.restore(
          Directory('${dir.path}/missing'),
          RestoreRequest(
            'queued',
            'manager',
            'Queued maintenance',
            manifest.databaseSha256,
          ),
        )).outcome,
        RestoreOutcome.installed,
      );
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect(
                        "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                      )
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        51000,
      );
    } finally {
      await owner.dispose();
    }
    owner = app(home);
    await owner.start();
    equal(
      await owner.use(
        (db) async =>
            (await db
                    .customSelect(
                      "SELECT count(*) n FROM requests WHERE id='after-restore'",
                    )
                    .getSingle())
                .read<int>('n'),
      ),
      1,
    );
    await owner.dispose();
    await rejects(() => owner.start());
    final saved = File('${home.path}/current/shop.sqlite');
    await saved.rename('${home.path}/preserved-missing.sqlite');
    final missing = app(home);
    try {
      await rejects(() => missing.start());
      equal(saved.existsSync(), false);
    } finally {
      await missing.dispose();
    }
    await File('${home.path}/preserved-missing.sqlite').rename(saved.path);
    // Restart into a real interrupted cutover, where current/ is absent. Startup
    // must recover safety before any lazy Drift opener can create an empty DB.
    final interrupted = Directory('${dir.path}/interrupted')..createSync();
    Directory('${interrupted.path}/current').createSync();
    final db = await seedRecovery(
      File('${interrupted.path}/current/shop.sqlite'),
      1000,
    );
    await db.close();
    final worker = await prepareCrashWorker(
      dir,
      workerFile: 'test/recovery_worker.dart',
      extraFiles: ['test/recovery_fixture.dart'],
    );
    final manifest = await BackupStore(
      RecoverySchema(sql),
    ).validate(Directory('${dir.path}/candidate'));
    final exited = await Process.run(Platform.resolvedExecutable, [
      'run',
      'test/recovery_worker.dart',
      'restore',
      interrupted.path,
      '${dir.path}/candidate',
      'previousMoved',
      manifest.databaseSha256,
    ], workingDirectory: worker.path);
    equal(exited.exitCode, 70);
    equal(Directory('${interrupted.path}/current').existsSync(), false);
    final restarted = app(interrupted);
    try {
      await restarted.start();
      equal(
        await restarted.use(
          (db) async =>
              (await db
                      .customSelect(
                        "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                      )
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        51000,
      );
      equal(
        Directory('${interrupted.path}/restore-pending').existsSync(),
        false,
      );
      equal(
        (await restarted.backups.validate(
          Directory('${interrupted.path}/restore-history/restore-crash/safety'),
        )).contentSha256,
        restarted.schema.inspect(restarted.dataFile),
      );
    } finally {
      await restarted.dispose();
    }
    print(
      'PASS: $checks application database lifecycle assertions; startup, one owner, queued posting/backup/restore, persistence and one actual cutover crash.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
