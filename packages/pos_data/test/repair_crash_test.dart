import 'dart:convert';
import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';
import 'repair_fixture.dart';

Future<void> main() async {
  final dir = Directory.current.createTempSync(
    'synthetic_recovery_repair_crash_',
  );
  final sql = recoverySql();
  final schema = RecoverySchema(sql);
  final backups = BackupStore(schema);
  var cases = 0;
  var exits = 0;
  try {
    final worker = await prepareCrashWorker(
      dir,
      workerFile: 'test/recovery_worker.dart',
      extraFiles: ['test/recovery_fixture.dart'],
    );
    final source = Directory('${dir.path}/source')..createSync();
    Directory('${source.path}/current').createSync();
    final db = await seedRecovery(
      File('${source.path}/current/shop.sqlite'),
      2000,
    );
    await db.close();
    final candidate = Directory('${dir.path}/candidate');
    final manifest = await backups.create(
      File('${source.path}/current/shop.sqlite'),
      candidate,
    );
    RestoreRequest request({String id = 'repair-crash'}) => RestoreRequest(
      id,
      'manager',
      'Synthetic crash repair',
      manifest.databaseSha256,
      repair: true,
    );
    ApplicationDatabase owner(Directory home) => ApplicationDatabase(
      home,
      sql,
      restoreAuthority: (r) async {
        if (r.actor != 'manager') throw StateError('Denied');
      },
    );
    Future<void> crash(String mode, Directory home, String phase) async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/recovery_worker.dart',
        mode,
        home.path,
        candidate.path,
        phase,
        manifest.databaseSha256,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          '$mode/$phase: ${result.exitCode} ${result.stdout} ${result.stderr}',
        );
      exits++;
    }

    Future<void> finances(ApplicationDatabase app) async {
      await app.use((db) async {
        Future<int> n(String q) async =>
            (await db.customSelect(q).getSingle()).data.values.single as int;
        if (await n(
                  "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                ) !=
                52000 ||
            await n(
                  "SELECT balance_paisa FROM party_balances WHERE party_id='b'",
                ) !=
                50000 ||
            await n(
                  "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
                ) !=
                162000 ||
            await n(
                  "SELECT balance_paisa FROM expected_money WHERE account_id='bank'",
                ) !=
                640900 ||
            await n(
                  "SELECT value_paisa FROM stock_balances WHERE product_id='rice'",
                ) !=
                250470 ||
            await n('SELECT waiver_loss_paisa FROM recorded_earnings') != 10000)
          throw StateError('Repaired financial state differs');
        final count = await n('SELECT count(*) FROM money_events');
        await PositiveStockWriter(db, (_, _, _) async {}).collect(
          requestId: 'collection',
          actor: 'manager',
          date: '2026-10-28',
          customerId: 'a',
          accountId: 'bank',
          tenderPaisa: 450000,
          confirmed: true,
        );
        if (await n('SELECT count(*) FROM money_events') != count)
          throw StateError('Repair lost duplicate-submit history');
      });
    }

    Future<void> preserved(Directory archive, String original) async {
      if (await rawDescription(Directory('${archive.path}/previous')) !=
              original ||
          jsonEncode(
                jsonDecode(
                  File('${archive.path}/original.json').readAsStringSync(),
                ),
              ) !=
              original)
        throw StateError('Original bytes not preserved');
      if ((await backups.validate(
            Directory('${archive.path}/repair-candidate'),
          )).databaseSha256 !=
          manifest.databaseSha256)
        throw StateError('Approved retained backup differs');
    }

    for (final kind in ['absent', 'sidecars']) {
      for (final phase in RepairBoundary.values.take(10)) {
        final home = await damagedHome(dir, '$kind-${phase.name}', kind);
        final original = await rawDescription(
          Directory('${home.path}/current'),
        );
        await crash('repair', home, phase.name);
        final app = owner(home);
        try {
          if (phase.index < RepairBoundary.intentSaved.index) {
            var failed = false;
            try {
              await app.start();
            } catch (_) {
              failed = true;
            }
            if (!failed ||
                await rawDescription(Directory('${home.path}/current')) !=
                    original)
              throw StateError(
                'Uncommitted repair opened or modified original',
              );
            failed = false;
            try {
              await app.use((db) => db.customSelect('SELECT 1').get());
            } catch (_) {
              failed = true;
            }
            if (!failed)
              throw StateError('Posting exposed before repair intent');
            if (phase != RepairBoundary.originalObserved &&
                (await app.repair(
                      Directory('${dir.path}/missing'),
                      request(),
                    )).outcome !=
                    RestoreOutcome.rolledBack)
              throw StateError('Aborted attempt changed result');
            final installed = await app.repair(
              candidate,
              request(id: 'new-reviewed-attempt'),
            );
            if (installed.outcome != RestoreOutcome.installed)
              throw StateError('New repair attempt failed');
            await preserved(installed.archive, original);
          } else {
            await app.start();
            final saved = await app.repair(
              Directory('${dir.path}/missing'),
              request(),
            );
            if (saved.outcome != RestoreOutcome.installed)
              throw StateError('Repair did not finish forward');
            await preserved(saved.archive, original);
          }
          await finances(app);
          await app.use(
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
          final id = phase.index < RepairBoundary.intentSaved.index
              ? 'new-reviewed-attempt'
              : 'repair-crash';
          await app.repair(Directory('${dir.path}/missing'), request(id: id));
          final dues = await app.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                        )
                        .getSingle())
                    .data
                    .values
                    .single,
          );
          if (dues != 51000)
            throw StateError('Retry erased later actual receipt');
        } finally {
          await app.dispose();
        }
        cases++;
      }
      stdout.writeln(
        'Completed ten actual repair crash/restart scenarios: $kind',
      );
    }
    for (final phase in RepairBoundary.values.skip(10)) {
      final home = await damagedHome(dir, 'recovery-${phase.name}', 'sidecars');
      final original = await rawDescription(Directory('${home.path}/current'));
      await crash('repair', home, 'originalPreserved');
      await crash('recover', home, phase.name);
      final app = owner(home);
      try {
        await app.start();
        await finances(app);
        final result = await app.repair(
          Directory('${dir.path}/missing'),
          request(),
        );
        await preserved(result.archive, original);
      } finally {
        await app.dispose();
      }
      cases++;
    }
    final damaged = await damagedHome(dir, 'damaged-installed', 'sidecars');
    final original = await rawDescription(Directory('${damaged.path}/current'));
    await crash('repair', damaged, 'committed');
    await File(
      '${damaged.path}/current/shop.sqlite',
    ).writeAsString('Corrupt installed repair candidate', flush: true);
    final app = owner(damaged);
    try {
      await app.start();
      await finances(app);
      final result = await app.repair(
        Directory('${dir.path}/missing'),
        request(),
      );
      await preserved(result.archive, original);
    } finally {
      await app.dispose();
    }
    cases++;
    // A healthy DB whose latest committed history is still only in WAL must be
    // recognized as healthy. Detached diagnostics must read WAL, not just main.
    final healthy = Directory('${dir.path}/healthy-wal')..createSync();
    Directory('${healthy.path}/current').createSync();
    await crash('healthy-wal', healthy, 'none');
    final healthyOriginal = await rawDescription(
      Directory('${healthy.path}/current'),
    );
    final coordinator = RestoreCoordinator(
      healthy,
      backups,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: applicationReopen,
    );
    var refused = false;
    try {
      await coordinator.repair(candidate, request());
    } catch (_) {
      refused = true;
    }
    if (!refused ||
        await rawDescription(Directory('${healthy.path}/current')) !=
            healthyOriginal)
      throw StateError('Healthy committed WAL misclassified or mutated');
    final healthyApp = owner(healthy);
    try {
      await healthyApp.start();
      final dues = await healthyApp.use(
        (db) async =>
            (await db
                    .customSelect(
                      "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                    )
                    .getSingle())
                .data
                .values
                .single,
      );
      if (dues != 51000) throw StateError('Startup discarded committed WAL');
    } finally {
      await healthyApp.dispose();
    }
    cases++;
    stdout.writeln(
      'PASS: $cases explicit-repair process-crash scenarios; $exits actual child exits, fifteen distinct repair/recovery boundaries, forensic bytes and healthy committed-WAL preservation.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
