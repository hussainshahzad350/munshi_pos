import 'dart:io';
import 'package:sqlite3/sqlite3.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/schema_upgrade.dart';
import 'auth_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final dir = Directory.current.createTempSync(
    'synthetic_recovery_upgrade_crash_',
  );
  final sql = authenticationSql();
  final old = RecoverySchema(recoverySql());
  var cases = 0;
  try {
    final worker = await prepareCrashWorker(
      dir,
      workerFile: 'test/schema_upgrade_worker.dart',
      extraFiles: ['test/auth_fixture.dart', 'test/recovery_fixture.dart'],
    );
    for (final entry in [
      for (final phase in UpgradeBoundary.values) ('prepare', phase.name),
      for (final phase in RestoreBoundary.values.take(12))
        ('cutover', phase.name),
    ]) {
      final home = Directory('${dir.path}/${entry.$1}-${entry.$2}')
        ..createSync();
      Directory('${home.path}/current').createSync();
      final file = File('${home.path}/current/shop.sqlite');
      final db = await seedRecovery(file, 1000);
      await db.close();
      final original = old.inspect(file);
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/schema_upgrade_worker.dart',
        home.path,
        entry.$1,
        entry.$2,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          '${entry.$1}/${entry.$2}: ${result.exitCode} ${result.stdout} ${result.stderr}',
        );
      if (entry.$1 == 'prepare') {
        if (old.inspect(file) != original)
          throw StateError('Preparation changed live source');
        if (entry.$2 == 'duringDdl') {
          final work = Directory(
            '${home.path}/upgrades',
          ).listSync().whereType<Directory>().single;
          final staged = sqlite3.open('${work.path}/working.sqlite');
          try {
            if (staged.userVersion != 7 ||
                staged
                    .select(
                      "SELECT name FROM sqlite_master WHERE name='auth_users'",
                    )
                    .isNotEmpty)
              throw StateError('Interrupted auth DDL committed partially');
          } finally {
            staged.close();
          }
        }
      }
      final app = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async {},
      );
      try {
        await app.start(upgradeAttempt: 'crash-retry');
        if (old.preservedContent(file) != original)
          throw StateError('Financial history changed after restart');
        await app.use((db) async {
          Future<int> n(String q) async =>
              (await db.customSelect(q).getSingle()).data.values.single as int;
          if (await n('PRAGMA user_version') != 8 ||
              await n('SELECT count(*) FROM auth_users') != 0 ||
              await n('SELECT count(*) FROM auth_grants') != 0 ||
              await n(
                    "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                  ) !=
                  51000)
            throw StateError('Unsafe upgraded startup');
          final money = await n('SELECT count(*) FROM money_events');
          await PositiveStockWriter(db, (_, _, _) async {}).collect(
            requestId: 'collection',
            actor: 'manager',
            date: '2026-10-28',
            customerId: 'a',
            accountId: 'bank',
            tenderPaisa: 450000,
            confirmed: true,
          );
          if (await n('SELECT count(*) FROM money_events') != money)
            throw StateError('Upgrade lost request identity');
          if ((await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty ||
              (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                  .isNotEmpty)
            throw StateError('Upgrade integrity');
        });
        final plans = Directory('${home.path}/upgrades')
            .listSync()
            .whereType<Directory>()
            .where((d) => File('${d.path}/plan.json').existsSync());
        if (plans.isEmpty) throw StateError('Verified upgrade plan missing');
        for (final plan in plans)
          if ((await BackupStore(
                old,
              ).validate(Directory('${plan.path}/before'))).contentSha256 !=
              original)
            throw StateError('Old safety backup differs');
      } finally {
        await app.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual staged-upgrade process-crash cases; eight preparation phases (including open DDL transaction) and twelve cross-version cutover phases, financial/request history preserved.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
