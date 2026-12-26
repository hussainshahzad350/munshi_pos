import 'dart:io';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_recovery_crash_');
  final schema = RecoverySchema(recoverySql());
  final backups = BackupStore(schema);
  var cases = 0;
  var terminations = 0;
  try {
    final worker = await prepareCrashWorker(
      dir,
      workerFile: 'test/recovery_worker.dart',
      extraFiles: ['test/recovery_fixture.dart'],
    );
    Future<void> crash(
      String mode,
      Directory home,
      Directory destination,
      String phase,
      String digest,
    ) async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/recovery_worker.dart',
        mode,
        home.path,
        destination.path,
        phase,
        digest,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          '$mode/$phase: ${result.exitCode} ${result.stdout} ${result.stderr}',
        );
      terminations++;
    }

    RestoreCoordinator coordinator(Directory home) => RestoreCoordinator(
      home,
      backups,
      authority: (r) async {
        if (r.actor != 'manager') throw StateError('Denied');
      },
      closeConnections: () async {},
      verifyReopen: applicationReopen,
    );
    Future<Directory> seed(String name, int marker) async {
      final home = Directory('${dir.path}/$name')..createSync();
      Directory('${home.path}/current').createSync();
      final db = await seedRecovery(
        File('${home.path}/current/shop.sqlite'),
        marker,
      );
      await db.close();
      return home;
    }

    Future<void> financial(File file, int marker) async {
      final db = recoveryOpen(file);
      try {
        Future<int> n(String q) async =>
            (await db.customSelect(q).getSingle()).data.values.single as int;
        if (await n(
                  "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                ) !=
                50000 + marker ||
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
          throw StateError('Restored financial state differs');
        final before = await n('SELECT count(*) FROM money_events');
        await PositiveStockWriter(db, (_, _, _) async {}).collect(
          requestId: 'collection',
          actor: 'manager',
          date: '2026-10-28',
          customerId: 'a',
          accountId: 'bank',
          tenderPaisa: 450000,
          confirmed: true,
        );
        if (await n('SELECT count(*) FROM money_events') != before)
          throw StateError('Restore lost posting request identity');
      } finally {
        await db.close();
      }
    }

    final candidateHome = await seed('candidate-source', 2000);
    final candidate = Directory('${dir.path}/candidate');
    final manifest = await backups.create(
      File('${candidateHome.path}/current/shop.sqlite'),
      candidate,
    );
    for (final phase in BackupBoundary.values) {
      final home = await seed('backup-${phase.name}', 1000);
      final file = File('${home.path}/current/shop.sqlite');
      final old = schema.inspect(file);
      final destination = Directory('${dir.path}/saved-${phase.name}');
      await crash('backup', home, destination, phase.name, '');
      if (destination.existsSync() != (phase == BackupBoundary.published))
        throw StateError('Partial backup was published');
      if (!destination.existsSync()) await backups.create(file, destination);
      if ((await backups.validate(destination)).contentSha256 != old ||
          schema.inspect(file) != old)
        throw StateError('Backup crash changed source');
      final result = await coordinator(home).restore(
        destination,
        RestoreRequest(
          'backup-check',
          'manager',
          'Actual restore of recovered backup',
          (await backups.validate(destination)).databaseSha256,
        ),
      );
      if (result.outcome != RestoreOutcome.installed)
        throw StateError('Recovered backup did not restore');
      await financial(file, 1000);
      cases++;
    }
    stdout.writeln(
      'Completed five actual backup crash/publication/restore scenarios',
    );
    for (final phase in RestoreBoundary.values.take(12)) {
      final home = await seed('restore-${phase.name}', 1000);
      final file = File('${home.path}/current/shop.sqlite');
      final old = schema.inspect(file);
      await crash(
        'restore',
        home,
        candidate,
        phase.name,
        manifest.databaseSha256,
      );
      final result = await coordinator(home).recover();
      final installed = [
        RestoreBoundary.committed,
        RestoreBoundary.archivePrepared,
        RestoreBoundary.archived,
      ].contains(phase);
      if (schema.inspect(file) != (installed ? manifest.contentSha256 : old))
        throw StateError('Wrong recovery outcome after ${phase.name}');
      await financial(file, installed ? 2000 : 1000);
      if (await coordinator(home).recover() != null)
        throw StateError('Recovery repeated changes');
      if (phase.index >= RestoreBoundary.requestSaved.index) {
        final retry = await coordinator(home).restore(
          Directory('${dir.path}/missing'),
          RestoreRequest(
            'crash',
            'manager',
            'Synthetic crash restore',
            manifest.databaseSha256,
          ),
        );
        if (retry.outcome !=
            (installed ? RestoreOutcome.installed : RestoreOutcome.rolledBack))
          throw StateError('Retry changed restore result');
        if (phase.index >= RestoreBoundary.safetyReady.index &&
            (await backups.validate(
                  Directory('${retry.archive.path}/safety'),
                )).contentSha256 !=
                old)
          throw StateError('Safety snapshot not retained');
      } else if (result != null) {
        throw StateError('Pre-request crash invented a restore result');
      }
      cases++;
    }
    stdout.writeln(
      'Completed twelve actual restore cutover/reopen/commit crash scenarios',
    );
    for (final phase in [
      RestoreBoundary.rollbackPreserved,
      RestoreBoundary.rollbackInstalled,
      RestoreBoundary.rollbackVerified,
      RestoreBoundary.recoveryArchived,
    ]) {
      final home = await seed('recover-${phase.name}', 1000);
      final file = File('${home.path}/current/shop.sqlite');
      final old = schema.inspect(file);
      await crash(
        'restore',
        home,
        candidate,
        'candidateInstalled',
        manifest.databaseSha256,
      );
      await crash(
        'recover',
        home,
        candidate,
        phase.name,
        manifest.databaseSha256,
      );
      await coordinator(home).recover();
      if (schema.inspect(file) != old)
        throw StateError(
          'Recovery itself could not restart after ${phase.name}',
        );
      await financial(file, 1000);
      cases++;
    }
    // A corrupt installed DB must not be accepted solely because a commit marker exists.
    final damaged = await seed('damaged-cutover', 1000);
    final damagedFile = File('${damaged.path}/current/shop.sqlite');
    final original = schema.inspect(damagedFile);
    await crash(
      'restore',
      damaged,
      candidate,
      'committed',
      manifest.databaseSha256,
    );
    await damagedFile.writeAsString(
      'Synthetic corruption after cutover',
      flush: true,
    );
    final recovered = await coordinator(damaged).recover();
    if (recovered?.outcome != RestoreOutcome.rolledBack ||
        schema.inspect(damagedFile) != original)
      throw StateError('Corrupt installed DB was accepted');
    await financial(damagedFile, 1000);
    cases++;
    stdout.writeln(
      'PASS: $cases backup/restore recovery scenarios; $terminations actual child-process exits, 21 distinct crash boundaries, plus corrupt committed-candidate recovery.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
