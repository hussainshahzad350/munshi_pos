import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_schedule_crash_',
  );
  var cases = 0;
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/backup_schedule_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final phase in ScheduleBoundary.values) {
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
      var runtime = AuthRuntime();
      var session = await owner.use((db) async {
        final auth = Authentication(db, runtime);
        await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic owner',
          pin: '468135',
        );
        return auth.login('owner', '468135');
      });
      if (phase != ScheduleBoundary.configured)
        await BackupSchedule(
          LocalBackups(owner, runtime),
          nowMillis: () => 1800000000000,
        ).review(
          session,
          'crash-review',
          enabled: true,
          minutes: 15,
          expectedRevision: 0,
        );
      final earnings = await owner.use(
        (db) async =>
            (await db
                    .customSelect('SELECT * FROM recorded_earnings')
                    .getSingle())
                .data
                .toString(),
      );
      await owner.dispose();
      final child = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/backup_schedule_worker.dart',
        home.path,
        phase.name,
      ], workingDirectory: worker.path);
      if (child.exitCode != 70)
        throw StateError(
          'Unexpected schedule crash ${phase.name}: ${child.exitCode} ${child.stdout} ${child.stderr}',
        );
      owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      try {
        await owner.start();
        runtime = AuthRuntime();
        final local = LocalBackups(owner, runtime),
            schedule = BackupSchedule(
              LocalBackups(owner, runtime),
              nowMillis: () => 1800000000000,
            );
        // No logged-in session is supplied to recovery of the reviewed capability.
        if ((await schedule.tick()).phase != 'verified')
          throw StateError('Scheduled restart failed');
        session = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        final result = await local.status(session);
        if (result.verifiedCount != 1 ||
            !result.latestAttemptVerified ||
            result.failedCount != 0 ||
            Directory(
                  result.location,
                ).listSync().whereType<Directory>().length !=
                1)
          throw StateError('Duplicate or incomplete scheduled backup');
        await schedule.tick();
        if ((await local.status(session)).verifiedCount != 1)
          throw StateError('Repeated tick duplicated backup');
        await owner.use((db) async {
          if ((await db
                          .customSelect('SELECT * FROM recorded_earnings')
                          .getSingle())
                      .data
                      .toString() !=
                  earnings ||
              (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty)
            throw StateError('Schedule affected financial integrity');
        });
      } finally {
        await owner.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual automatic-backup process-crash cases; durable review/pending/backup/result, restart without login, stable pending request and one verified snapshot with preserved earnings.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
