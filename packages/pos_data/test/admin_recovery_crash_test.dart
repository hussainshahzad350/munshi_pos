import 'dart:convert';
import 'dart:io';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
import 'auth_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final dir = Directory.current.createTempSync(
    'synthetic_recovery_admin_crash_',
  );
  var cases = 0;
  final sql = authenticationSql();
  final old = RecoverySchema(recoverySql());
  try {
    final source = Directory('${dir.path}/source')..createSync();
    Directory('${source.path}/current').createSync();
    final initial = await seedRecovery(
      File('${source.path}/current/shop.sqlite'),
      1000,
    );
    await initial.close();
    final owner = ApplicationDatabase(
      source,
      sql,
      restoreAuthority: (_) async {},
    );
    await owner.start();
    String? code;
    late BackupManifest manifest;
    try {
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        code = (await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic Admin',
          pin: '468135',
        )).recoveryCode;
        final admin = await auth.login('owner', '468135');
        await auth.createUser(
          adminSession: admin,
          requestId: 'cashier',
          id: 'cashier',
          username: 'cashier',
          name: 'Synthetic Cashier',
          role: 'cashier',
          pin: '468135',
        );
        await auth.login(
          'cashier',
          '468135',
        ); // Recovery must revoke more than the Admin session.
      });
      manifest = await owner.backup(Directory('${dir.path}/template'));
    } finally {
      await owner.dispose();
    }
    final financial = old.preservedContent(
      File('${dir.path}/template/shop.sqlite'),
    );
    final worker = await prepareCrashWorker(
      dir,
      workerFile: 'test/admin_recovery_worker.dart',
      extraFiles: ['test/auth_fixture.dart', 'test/recovery_fixture.dart'],
      cachedWindowsSqlite: true,
    );
    Future<Directory> clone(String name) async {
      final home = Directory('${dir.path}/$name')..createSync();
      Directory('${home.path}/current').createSync();
      await File(
        '${dir.path}/template/shop.sqlite',
      ).copy('${home.path}/current/shop.sqlite');
      final fence = Directory('${home.path}/security-generations')
        ..createSync();
      // Clone the entire pre-operation synthetic security state. This is test
      // fixture setup, not the product's database restore operation.
      for (final file in Directory(
        '${source.path}/security-generations',
      ).listSync().whereType<File>())
        await file.copy('${fence.path}/${file.uri.pathSegments.last}');
      return home;
    }

    Future<void> crash(String mode, Directory home, String phase) async {
      final process = await Process.start(Platform.resolvedExecutable, [
        'run',
        'test/admin_recovery_worker.dart',
        mode,
        home.path,
        phase,
        '${dir.path}/template',
        manifest.databaseSha256,
      ], workingDirectory: worker.path);
      final out = process.stdout.transform(utf8.decoder).join();
      final err = process.stderr.transform(utf8.decoder).join();
      if (mode == 'reset') process.stdin.writeln(code);
      await process.stdin.close();
      final exit = await process.exitCode;
      final stdout = await out;
      final stderr = await err;
      if (exit != 70) throw StateError('$mode/$phase: $exit $stdout $stderr');
    }

    for (final phase in AdminRecoveryBoundary.values) {
      final home = await clone('reset-${phase.name}');
      await crash('reset', home, phase.name);
      final db = authenticationOpen(File('${home.path}/current/shop.sqlite'));
      try {
        Future<int> n(String q) async =>
            (await db.customSelect(q).getSingle()).data.values.single as int;
        final committed = phase == AdminRecoveryBoundary.afterCommit;
        if (await n(
                  "SELECT credential_revision FROM auth_users WHERE id='admin'",
                ) !=
                (committed ? 2 : 1) ||
            await n(
                  'SELECT count(*) FROM auth_recovery_codes WHERE consumed_ms IS NOT NULL',
                ) !=
                (committed ? 1 : 0))
          throw StateError('Partial Admin reset survived');
        if (!committed &&
            await n('SELECT count(*) FROM auth_sessions WHERE revoked=0') != 2)
          throw StateError('Failed reset revoked sessions');
        if (committed &&
            await n('SELECT count(*) FROM auth_sessions WHERE revoked=0') != 0)
          throw StateError('Committed reset left live sessions');
        final auth = Authentication(db, AuthRuntime());
        final recovery = AdminRecovery(auth);
        Future<String> reset() => recovery.recover(
          requestId: 'recover-crash',
          username: 'owner',
          code: code!,
          newPin: '246802',
        );
        if (await reset() != 'admin' ||
            await reset() != 'admin' ||
            await n(
                  "SELECT credential_revision FROM auth_users WHERE id='admin'",
                ) !=
                2 ||
            await n(
                  "SELECT count(*) FROM auth_events WHERE action='admin_recovery'",
                ) !=
                1)
          throw StateError('Reset replayed');
        var rejected = false;
        try {
          await recovery.recover(
            requestId: 'different-request',
            username: 'owner',
            code: code!,
            newPin: '135790',
          );
        } catch (_) {
          rejected = true;
        }
        if (!rejected) throw StateError('Spent code reused');
        if ((await auth.current(await auth.login('owner', '246802'))).role !=
                'admin' ||
            old.preservedContent(File('${home.path}/current/shop.sqlite')) !=
                financial)
          throw StateError('Bad reset or changed financial rows');
        if ((await db.customSelect('PRAGMA foreign_key_check').get())
                .isNotEmpty ||
            (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                .isNotEmpty)
          throw StateError('Integrity');
      } finally {
        await db.close();
      }
      cases++;
    }
    for (final phase in ['committed', 'archivePrepared']) {
      final home = await clone('restore-$phase');
      // First consume the code, then crash while restoring its unused SQL row.
      final db = authenticationOpen(File('${home.path}/current/shop.sqlite'));
      try {
        await AdminRecovery(Authentication(db, AuthRuntime())).recover(
          requestId: 'used-before-restore',
          username: 'owner',
          code: code!,
          newPin: '246802',
        );
      } finally {
        await db.close();
      }
      await crash('restore', home, phase);
      final app = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async {},
      );
      try {
        await app.start();
        await app.use((db) async {
          if ((await db
                      .customSelect(
                        'SELECT count(*) n FROM auth_recovery_codes WHERE consumed_ms IS NULL',
                      )
                      .getSingle())
                  .read<int>('n') !=
              1)
            throw StateError('Expected restored unused row');
          var rejected = false;
          try {
            await AdminRecovery(Authentication(db, AuthRuntime())).recover(
              requestId: 'revived',
              username: 'owner',
              code: code!,
              newPin: '135790',
            );
          } catch (_) {
            rejected = true;
          }
          if (!rejected)
            throw StateError('Restore crash revived recovery code');
          if (old.preservedContent(app.dataFile) != financial)
            throw StateError('Restore changed financial rows');
        });
      } finally {
        await app.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual offline-Admin-recovery/restore process-crash cases; seven atomic reset boundaries and two restore anti-replay cutover gaps, no plaintext code in argv/storage.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
