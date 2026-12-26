import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f) async {
  var failed = false;
  try {
    await f();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_local_backups_',
  );
  final home = Directory('${root.path}/home');
  Directory('${home.path}/current').createSync(recursive: true);
  final seeded = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await seeded.close();
  var owner = ApplicationDatabase(
    home,
    accountSql(),
    restoreAuthority: (_) async => throw StateError('Live restore disabled'),
  );
  final runtime = AuthRuntime(
    wallMillis: () => 1800000000000,
    elapsedMillis: () => 0,
  );
  late String session;
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, runtime);
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      session = await auth.login('owner', '468135');
      for (final role in ['cashier', 'manager']) {
        await auth.createUser(
          adminSession: session,
          requestId: 'create-$role',
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
      }
    });
    var backups = LocalBackups(owner, runtime);
    equal((await backups.status(session)).lastVerifiedUtc, null);
    equal((await backups.status(session)).verifiedCount, 0);
    for (final role in ['cashier', 'manager']) {
      final token = await owner.use(
        (db) => Authentication(db, runtime).login(role, '246802'),
      );
      await rejects(() => backups.status(token));
      await rejects(() => backups.create(token, 'denied-$role'));
    }
    final original = owner.schema.inspect(owner.dataFile);
    final fence = Directory(
      '${home.path}/security-generations',
    ).listSync().map((e) => e.path).join('|');
    var status = await backups.create(session, 'first');
    equal(status.latestAttemptVerified, true);
    equal(status.verifiedCount, 1);
    equal(status.failedCount, 0);
    equal(status.lastVerifiedUtc != null, true);
    equal(owner.schema.inspect(owner.dataFile), original);
    equal(
      Directory(
        '${home.path}/security-generations',
      ).listSync().map((e) => e.path).join('|'),
      fence,
    );
    equal(
      Directory('${home.path}/local-backups/restore-tests').listSync().length,
      0,
    );
    equal((await backups.create(session, 'first')).verifiedCount, 1);
    final snapshots = Directory(status.location);
    equal(snapshots.listSync().length, 1);
    for (final boundary in LocalBackupBoundary.values) {
      final request = 'fault-${boundary.name}';
      await rejects(
        () => LocalBackups(
          owner,
          runtime,
          fault: (at) {
            if (at == boundary) throw StateError('Synthetic backup fault');
          },
        ).create(session, request),
      );
      status = await backups.status(session);
      equal(
        status.latestAttemptVerified,
        boundary == LocalBackupBoundary.resultSaved,
      );
      equal(owner.schema.inspect(owner.dataFile), original);
      status = await backups.create(session, request);
      equal(status.latestAttemptVerified, true);
      equal(status.failedCount, 0);
      equal(
        (await backups.create(session, request)).verifiedCount,
        status.verifiedCount,
      );
    }
    equal(status.verifiedCount, 5);
    final beforeCount = status.verifiedCount;
    // Different authenticated Admin cannot adopt an existing request key.
    final second = await owner.use((db) async {
      final auth = Authentication(db, runtime);
      await auth.createUser(
        adminSession: session,
        requestId: 'second-admin',
        id: 'other',
        username: 'other',
        name: 'Synthetic second Admin',
        role: 'admin',
        pin: '135790',
      );
      return auth.login('other', '135790');
    });
    await rejects(() => backups.create(second, 'first'));
    equal((await backups.status(session)).verifiedCount, beforeCount);
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async => throw StateError('No live restore'),
    );
    await owner.start();
    backups = LocalBackups(owner, runtime);
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    equal((await backups.status(session)).verifiedCount, 5);
    equal((await backups.create(session, 'first')).verifiedCount, 5);
    final latestKey = sha256
        .convert(utf8.encode('fault-resultSaved'))
        .toString();
    final candidate = Directory('${snapshots.path}/$latestKey');
    final file = File('${candidate.path}/shop.sqlite');
    final saved = file.readAsBytesSync();
    await file.writeAsString('Synthetic damaged snapshot', flush: true);
    status = await backups.status(session);
    equal(status.verifiedCount, 4);
    equal(status.failedCount, 1);
    equal(status.latestAttemptVerified, false);
    equal(status.lastVerifiedUtc != null, true);
    await rejects(() => backups.create(session, 'fault-resultSaved'));
    equal((await backups.create(session, 'new-after-damage')).verifiedCount, 5);
    // Restore original test bytes; a record alone never certifies damaged files.
    await file.writeAsBytes(saved, flush: true);
    equal((await backups.status(session)).verifiedCount, 6);
    final records = Directory('${home.path}/local-backups/records');
    final bad = File('${records.path}/bad.json')..writeAsStringSync('{');
    await rejects(() => backups.status(session));
    equal(bad.readAsStringSync(), '{');
    bad.deleteSync();
    await rejects(() => backups.create(session, ''));
    await owner.use((db) async {
      equal(
        (await db.customSelect('SELECT * FROM auth_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    print(
      'PASS: $checks actual protected local-backup assertions; isolated application restore, canonical content preservation, role denial, fault/retry/restart, corruption detection and unchanged active financial/security generation.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
