import 'dart:io';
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
  final root = Directory.current.createTempSync('synthetic_recovery_schedule_'),
      home = Directory.current.createTempSync(
        'synthetic_recovery_schedule_home_',
      );
  Directory('${home.path}/current').createSync();
  final seed = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await seed.close();
  var owner = ApplicationDatabase(
    home,
    accountSql(),
    restoreAuthority: (_) async {},
  );
  var now = 1800000000000;
  var runtime = AuthRuntime();
  var local = LocalBackups(owner, runtime),
      scheduler = BackupSchedule(
        LocalBackups(owner, runtime),
        nowMillis: () => now,
      );
  late String session;
  try {
    await owner.start();
    equal((await scheduler.tick()).phase, 'unconfigured');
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
      for (final role in ['manager', 'cashier']) {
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
    equal((await scheduler.status(session)).enabled, false);
    for (final role in ['manager', 'cashier']) {
      final token = await owner.use(
        (db) => Authentication(db, runtime).login(role, '246802'),
      );
      await rejects(() => scheduler.status(token));
      await rejects(
        () => scheduler.review(
          token,
          'denied-$role',
          enabled: true,
          minutes: 15,
          expectedRevision: 0,
        ),
      );
    }
    await rejects(
      () => scheduler.review(
        session,
        'invalid',
        enabled: true,
        minutes: 1,
        expectedRevision: 0,
      ),
    );
    final disabled = await scheduler.review(
      session,
      'disable',
      enabled: false,
      minutes: 30,
      expectedRevision: 0,
    );
    equal(disabled.phase, 'disabled');
    equal((await scheduler.tick()).phase, 'disabled');
    equal(
      (await scheduler.review(
        session,
        'disable',
        enabled: false,
        minutes: 30,
        expectedRevision: 0,
      )).revision,
      disabled.revision,
    );
    final configured = await scheduler.review(
      session,
      'enable',
      enabled: true,
      minutes: 15,
      expectedRevision: disabled.revision,
    );
    await rejects(
      () => scheduler.review(
        session,
        'stale',
        enabled: false,
        minutes: 30,
        expectedRevision: disabled.revision,
      ),
    );
    await rejects(
      () => scheduler.review(
        session,
        'enable',
        enabled: true,
        minutes: 60,
        expectedRevision: disabled.revision,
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
    var result = await scheduler.tick();
    equal(result.phase, 'verified');
    equal(result.lastSuccessUtc != null, true);
    equal((await local.status(session)).verifiedCount, 1);
    final due = DateTime.parse(result.nextDueUtc!).millisecondsSinceEpoch;
    equal(due, now + 15 * 60000);
    now = due - 1;
    await scheduler.tick();
    equal((await local.status(session)).verifiedCount, 1);
    await owner.use((db) => Authentication(db, runtime).logout(session));
    final before = await owner.use(
      (db) async =>
          (await db.customSelect('SELECT * FROM auth_state').getSingle()).data
              .toString(),
    );
    now = due;
    await Future.wait([scheduler.tick(), scheduler.tick(), scheduler.tick()]);
    equal(
      await owner.use(
        (db) async =>
            (await db.customSelect('SELECT * FROM auth_state').getSingle()).data
                .toString(),
      ),
      before,
    );
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    equal((await local.status(session)).verifiedCount, 2);
    now -= 1000;
    equal((await scheduler.tick()).phase, 'clock');
    equal((await local.status(session)).verifiedCount, 2);
    now += 86400000;
    await scheduler.tick();
    equal((await local.status(session)).verifiedCount, 3);
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    runtime = AuthRuntime();
    local = LocalBackups(owner, runtime);
    scheduler = BackupSchedule(local, nowMillis: () => now);
    equal((await scheduler.tick()).phase, 'verified');
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    equal((await local.status(session)).verifiedCount, 3);
    for (final boundary in [
      ScheduleBoundary.pendingSaved,
      ScheduleBoundary.backupFinished,
      ScheduleBoundary.resultSaved,
    ]) {
      now += 15 * 60000;
      final faulty = BackupSchedule(
        local,
        nowMillis: () => now,
        fault: (at) {
          if (at == boundary) throw StateError('Synthetic fault');
        },
      );
      result = await faulty.tick();
      equal(
        result.phase,
        boundary == ScheduleBoundary.resultSaved ? 'verified' : 'failed',
      );
      if (result.phase == 'failed') {
        final count = (await local.status(session)).verifiedCount;
        now += 59999;
        equal((await scheduler.tick()).phase, 'failed');
        equal((await local.status(session)).verifiedCount, count);
        now++;
        equal((await scheduler.tick()).phase, 'verified');
        equal((await local.status(session)).verifiedCount, count + 1);
      }
    }
    // Removing operational state cannot resurrect a previously completed key.
    final state = File('${home.path}/local-backups/schedule-state.json');
    final countBefore = (await local.status(session)).verifiedCount;
    state.deleteSync();
    await scheduler.tick();
    equal((await local.status(session)).verifiedCount, countBefore + 1);
    final saved = state.readAsStringSync();
    state.writeAsStringSync('{');
    await rejects(() => scheduler.tick());
    equal(state.readAsStringSync(), '{');
    state.writeAsStringSync(saved);
    final current = await scheduler.status(session);
    await rejects(
      () =>
          BackupSchedule(
            local,
            nowMillis: () => now,
            fault: (at) {
              if (at == ScheduleBoundary.configured)
                throw StateError('Lost config response');
            },
          ).review(
            session,
            'lost-config',
            enabled: false,
            minutes: 60,
            expectedRevision: current.revision,
          ),
    );
    result = await scheduler.review(
      session,
      'lost-config',
      enabled: false,
      minutes: 60,
      expectedRevision: current.revision,
    );
    equal(result.phase, 'disabled');
    now += 86400000;
    equal((await scheduler.tick()).phase, 'disabled');
    result = await scheduler.review(
      session,
      'reenable',
      enabled: true,
      minutes: 30,
      expectedRevision: result.revision,
    );
    final snapshot = Directory('${root.path}/restore-candidate');
    final manifest = await owner.backup(snapshot);
    await owner.restore(
      snapshot,
      RestoreRequest(
        'schedule-restore',
        'admin',
        'Synthetic schedule restore',
        manifest.databaseSha256,
      ),
    );
    equal((await scheduler.tick()).phase, 'paused');
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    result = await scheduler.review(
      session,
      'review-after-restore',
      enabled: true,
      minutes: 30,
      expectedRevision: result.revision,
    );
    equal((await scheduler.tick()).phase, 'verified');
    await owner.use((db) async {
      final auth = Authentication(db, runtime);
      await auth.createUser(
        adminSession: session,
        requestId: 'other-admin',
        id: 'other',
        username: 'other',
        name: 'Synthetic other',
        role: 'admin',
        pin: '135790',
      );
      await auth.changeUser(session, 'admin', active: false);
    });
    now += 30 * 60000;
    equal((await scheduler.tick()).phase, 'paused');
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
      equal(
        Authentication(db, runtime).recoveryGeneration.stamp() == fence,
        false,
      );
    });
    equal(configured.intervalMinutes, 15);
    print(
      'PASS: $checks actual automatic-backup database assertions; reviewed authority, synthetic-clock cadence, locked-session execution, no timer refresh, concurrent ticks, restart/catch-up, faults, corruption, restore fencing and preserved earnings.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(home);
    deleteSyntheticRecovery(root);
  }
}
