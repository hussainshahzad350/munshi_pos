import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_local_backup_crash_',
  );
  var cases = 0;
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/local_backup_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final phase in LocalBackupBoundary.values) {
      final home = Directory('${root.path}/${phase.name}');
      Directory('${home.path}/current').createSync(recursive: true);
      final seed = await seedRecovery(
        File('${home.path}/current/shop.sqlite'),
        1000,
      );
      await seed.close();
      var owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      await owner.start();
      final old = await owner.use((db) async {
        await Authentication(db, AuthRuntime()).bootstrap(
          requestId: 'admin',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic owner',
          pin: '468135',
        );
        return (await db
                .customSelect('SELECT * FROM recorded_earnings')
                .getSingle())
            .data
            .toString();
      });
      await owner.dispose();
      final child = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/local_backup_worker.dart',
        home.path,
        phase.name,
      ], workingDirectory: worker.path);
      if (child.exitCode != 70)
        throw StateError(
          'Wrong backup crash: ${phase.name} ${child.exitCode} ${child.stdout} ${child.stderr}',
        );
      owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      try {
        await owner.start();
        final runtime = AuthRuntime();
        final session = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        final backups = LocalBackups(owner, runtime);
        final status = await backups.status(session);
        if (status.latestAttemptVerified !=
            (phase == LocalBackupBoundary.resultSaved))
          throw StateError('False verified status after ${phase.name}');
        final recovered = await backups.create(session, 'crash-backup');
        if (recovered.verifiedCount != 1 ||
            !recovered.latestAttemptVerified ||
            recovered.failedCount != 0 ||
            Directory(
                  recovered.location,
                ).listSync().whereType<Directory>().length !=
                1)
          throw StateError('Unsafe backup retry');
        await owner.use((db) async {
          if ((await db
                          .customSelect('SELECT * FROM recorded_earnings')
                          .getSingle())
                      .data
                      .toString() !=
                  old ||
              (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty)
            throw StateError('Backup changed active financial integrity');
        });
      } finally {
        await owner.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual local-backup process-crash cases; intent/snapshot/restore-test/result interruptions, truthful restart status, one retained snapshot on retry and preserved active earnings/integrity.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
