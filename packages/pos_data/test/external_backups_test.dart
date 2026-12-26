import 'dart:io';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/recovery.dart';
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
  final root = Directory.current.createTempSync('synthetic_recovery_external_'),
      home = Directory('${root.path}/home'),
      media = Directory('${root.path}/media')..createSync();
  Directory('${home.path}/current').createSync(recursive: true);
  final seed = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await seed.close();
  var owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async {},
      ),
      runtime = AuthRuntime();
  var now = 1800000000000;
  var local = LocalBackups(owner, runtime),
      external = ExternalBackups(
        LocalBackups(owner, runtime),
        nowMillis: () => now,
      );
  late String session;
  try {
    await owner.start();
    equal((await external.tick()).phase, 'unconfigured');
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
      for (final role in ['manager', 'cashier'])
        await auth.createUser(
          adminSession: session,
          requestId: 'create-$role',
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
    });
    for (final role in ['cashier', 'manager']) {
      final token = await owner.use(
        (db) => Authentication(db, runtime).login(role, '246802'),
      );
      await rejects(() => external.status(token));
      await rejects(
        () => external.review(
          token,
          'denied-$role',
          enabled: true,
          path: media.path,
          expectedRevision: 0,
        ),
      );
      await rejects(() => external.copyNow(token));
    }
    await rejects(
      () => external.review(
        session,
        'relative',
        enabled: true,
        path: 'relative',
        expectedRevision: 0,
      ),
    );
    await rejects(
      () => external.review(
        session,
        'inside',
        enabled: true,
        path: home.path,
        expectedRevision: 0,
      ),
    );
    await rejects(
      () => external.review(
        session,
        'missing',
        enabled: true,
        path: '${root.path}/missing',
        expectedRevision: 0,
      ),
    );
    equal(Directory('${root.path}/missing').existsSync(), false);
    var config = await external.review(
      session,
      'configure',
      enabled: true,
      path: media.path,
      expectedRevision: 0,
    );
    equal(config.enabled, true);
    equal(
      (await external.review(
        session,
        'configure',
        enabled: true,
        path: media.path,
        expectedRevision: 0,
      )).revision,
      config.revision,
    );
    await rejects(
      () => external.review(
        session,
        'stale',
        enabled: false,
        path: '',
        expectedRevision: 0,
      ),
    );
    final earnings = await owner.use(
      (db) async =>
          (await db.customSelect('SELECT * FROM recorded_earnings').getSingle())
              .data
              .toString(),
    );
    final fence = await owner.use(
      (db) async => Authentication(db, runtime).recoveryGeneration.stamp(),
    );
    var result = await external.tick();
    equal(result.phase, 'verified');
    equal(result.lastSuccessUtc != null, true);
    final snapshots = Directory('${config.destination}/snapshots');
    int published() => snapshots
        .listSync()
        .whereType<Directory>()
        .where(
          (d) => RegExp(
            r'^[a-f0-9]{64}$',
          ).hasMatch(d.uri.pathSegments.where((s) => s.isNotEmpty).last),
        )
        .length;
    equal(published(), 1);
    now += 86399999;
    await external.tick();
    equal(published(), 1);
    now++;
    await external.tick();
    equal(published(), 2);
    now--;
    equal((await external.tick()).phase, 'clock');
    now++;
    final localCount = (await local.status(session)).verifiedCount;
    final offline = Directory('${root.path}/offline');
    media.renameSync(offline.path);
    equal((await external.status(session)).phase, 'unavailable');
    now += 86400000;
    equal((await external.tick()).phase, 'failed');
    equal(media.existsSync(), false);
    equal((await local.status(session)).verifiedCount, localCount);
    offline.renameSync(media.path);
    now += 60000;
    equal((await external.tick()).phase, 'verified');
    final marker = File('${config.destination}/target.json'),
        originalMarker = marker.readAsStringSync();
    marker.writeAsStringSync('{"format":1,"shop":"wrong","nonce":"wrong"}');
    final count = published();
    equal((await external.copyNow(session)).phase, 'failed');
    equal(published(), count);
    marker.writeAsStringSync(originalMarker);
    now += 60000;
    equal((await external.tick()).phase, 'verified');
    // A published success record cannot hide later file damage.
    final state =
        jsonDecode(
              File(
                '${home.path}/local-backups/external-state.json',
              ).readAsStringSync(),
            )
            as Map;
    final latest = sha256
        .convert(utf8.encode(state['verifiedRequest'] as String))
        .toString();
    final copy = Directory('${snapshots.path}/$latest');
    final data = File('${copy.path}/shop.sqlite'),
        bytes = data.readAsBytesSync();
    data.writeAsStringSync('Synthetic corruption');
    await rejects(() => owner.backups.validate(copy));
    equal((await external.status(session)).phase, 'unavailable');
    equal((await external.tick()).phase, 'unavailable');
    data.writeAsBytesSync(bytes);
    equal((await external.status(session)).phase, 'verified');
    for (final phase in ExternalBackupBoundary.values.where(
      (p) => p != ExternalBackupBoundary.configured,
    )) {
      final faulty = ExternalBackups(
        local,
        nowMillis: () => now,
        fault: (at) {
          if (at == phase) throw StateError('Synthetic external fault');
        },
      );
      result = await faulty.copyNow(session);
      equal(
        result.phase,
        phase == ExternalBackupBoundary.resultSaved ? 'verified' : 'failed',
      );
      now += 60000;
      equal((await external.tick()).phase, 'verified');
    }
    equal(
      await owner.use(
        (db) async => Authentication(db, runtime).recoveryGeneration.stamp(),
      ),
      fence,
    );
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    runtime = AuthRuntime();
    local = LocalBackups(owner, runtime);
    external = ExternalBackups(local, nowMillis: () => now);
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    equal((await external.status(session)).phase, 'verified');
    final countBefore = published();
    await external.tick();
    equal(published(), countBefore);
    config = await external.status(session);
    final backup = Directory('${root.path}/restore-source'),
        manifest = await owner.backup(backup);
    await owner.restore(
      backup,
      RestoreRequest(
        'restore-external',
        'admin',
        'Synthetic destination restore',
        manifest.databaseSha256,
      ),
    );
    equal((await external.tick()).phase, 'paused');
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    config = await external.review(
      session,
      'review-after-restore',
      enabled: true,
      path: media.path,
      expectedRevision: config.revision,
    );
    equal((await external.tick()).phase, 'verified');
    await rejects(
      () =>
          ExternalBackups(
            local,
            nowMillis: () => now,
            fault: (at) {
              if (at == ExternalBackupBoundary.configured)
                throw StateError('Lost review response');
            },
          ).review(
            session,
            'disable',
            enabled: false,
            path: '',
            expectedRevision: config.revision,
          ),
    );
    final disabled = await external.review(
      session,
      'disable',
      enabled: false,
      path: '',
      expectedRevision: config.revision,
    );
    equal(disabled.phase, 'disabled');
    now += 86400000;
    equal((await external.tick()).phase, 'disabled');
    await owner.use((db) async {
      equal(
        (await db.customSelect('SELECT * FROM recorded_earnings').getSingle())
            .data
            .toString(),
        earnings,
      );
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
      'PASS: $checks actual configured-destination backup assertions; Admin review, daily cadence, missing/wrong media, staged checksum and application-restore verification, faults/restart, restore fencing and unchanged earnings. Synthetic sibling directories do not certify physical drive separation.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
