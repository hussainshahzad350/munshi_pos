import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_external_crash_',
  );
  var cases = 0;
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/external_backup_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final phase in ExternalBackupBoundary.values) {
      final group = Directory('${root.path}/${phase.name}')..createSync(),
          home = Directory('${group.path}/home'),
          media = Directory('${group.path}/media')..createSync();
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
      if (phase != ExternalBackupBoundary.configured)
        await ExternalBackups(
          LocalBackups(owner, runtime),
          nowMillis: () => 1800000000000,
        ).review(
          session,
          'review',
          enabled: true,
          path: media.path,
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
        'test/external_backup_worker.dart',
        home.path,
        phase.name,
        media.path,
      ], workingDirectory: worker.path);
      if (child.exitCode != 70)
        throw StateError(
          'Wrong external crash ${phase.name}: ${child.exitCode} ${child.stdout} ${child.stderr}',
        );
      owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      try {
        await owner.start();
        runtime = AuthRuntime();
        final external = ExternalBackups(
          LocalBackups(owner, runtime),
          nowMillis: () => 1800000000000,
        );
        final recovered = await external.tick();
        if (recovered.phase != 'verified')
          throw StateError('Restart did not verify copy');
        final snapshots = Directory('${recovered.destination}/snapshots');
        final published = snapshots
            .listSync()
            .whereType<Directory>()
            .where((d) => !d.path.contains('.partial-'))
            .toList();
        if (published.length != 1)
          throw StateError('Copy duplicated on restart');
        await owner.backups.validate(published.single);
        await external.tick();
        session = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        if ((await LocalBackups(
              owner,
              runtime,
            ).status(session)).verifiedCount !=
            1)
          throw StateError('Local source duplicated');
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
            throw StateError('External copy affected financial integrity');
        });
      } finally {
        await owner.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual configured-destination process-crash cases; review/intent/source/copy/validation/publication/result, restart without login, one local source and one published verified copy, unchanged earnings. Synthetic directories only.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
