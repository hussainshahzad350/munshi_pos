import 'dart:io';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
import 'auth_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() action) async {
  var failed = false;
  try {
    await action();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_recovery_admin_');
  final home = Directory('${dir.path}/home')..createSync();
  Directory('${home.path}/current').createSync();
  final seeded = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await seeded.close();
  final before = RecoverySchema(
    recoverySql(),
  ).inspect(File('${home.path}/current/shop.sqlite'));
  final owner = ApplicationDatabase(
    home,
    authenticationSql(),
    restoreAuthority: (_) async {},
  );
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      final setup = await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic Admin',
        pin: '468135',
      );
      final code = setup.recoveryCode!;
      equal(RegExp(r'^MUNSHI(?:-[A-F0-9]{8}){8}$').hasMatch(code), true);
      equal(
        (await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic Admin',
          pin: '468135',
        )).recoveryCode,
        null,
      );
      var admin = await auth.login('owner', '468135');
      await auth.createUser(
        adminSession: admin,
        requestId: 'cashier',
        id: 'cashier',
        username: 'cashier',
        name: 'Synthetic Cashier',
        role: 'cashier',
        pin: '468135',
      );
      await auth.createUser(
        adminSession: admin,
        requestId: 'manager',
        id: 'manager',
        username: 'manager',
        name: 'Synthetic Manager',
        role: 'manager',
        pin: '975310',
      );
      await auth.reviewWaiverLimit(admin, 'manager', 10000);
      final cash = await auth.login('cashier', '468135');
      final approval = await auth.approveWaiver(
        actorSession: cash,
        approverUsername: 'manager',
        approverPin: '975310',
        requestId: 'before-reset',
        date: '2026-10-29',
        customerId: 'a',
        amountPaisa: 10000,
        reason: 'Synthetic pending approval',
      );
      final recovery = AdminRecovery(auth);
      Future<int> n(String q) async =>
          (await db.customSelect(q).getSingle()).data.values.single as int;
      Future<String> recover({
        String request = 'recover',
        String? material,
        String username = 'owner',
        String pin = '246802',
      }) => recovery.recover(
        requestId: request,
        username: username,
        code: material ?? code,
        newPin: pin,
      );
      await rejects(() => recover(material: 'invalid'));
      await rejects(
        () =>
            recover(material: 'MUNSHI-${List.filled(8, '00000000').join('-')}'),
      );
      await rejects(() => recover(username: 'cashier'));
      equal(
        await n(
          'SELECT count(*) FROM auth_recovery_codes WHERE consumed_ms IS NOT NULL',
        ),
        0,
      );
      // Every security change rolls back together; no half-reset or half-consumed code.
      for (final phase in AdminRecoveryBoundary.values.where(
        (p) => p != AdminRecoveryBoundary.afterCommit,
      )) {
        var hit = false;
        final failed = AdminRecovery(
          auth,
          fault: (at) {
            if (at == phase) {
              hit = true;
              throw StateError('Injected');
            }
          },
        );
        await rejects(
          () => failed.recover(
            requestId: 'recover',
            username: 'owner',
            code: code,
            newPin: '246802',
          ),
        );
        equal(hit, true);
        equal(
          await n(
            "SELECT credential_revision FROM auth_users WHERE id='admin'",
          ),
          1,
        );
        equal(
          await n(
            'SELECT count(*) FROM auth_recovery_codes WHERE consumed_ms IS NOT NULL',
          ),
          0,
        );
        equal(
          await n(
            "SELECT count(*) FROM auth_events WHERE action='admin_recovery'",
          ),
          0,
        );
        equal((await auth.current(admin)).role, 'admin');
        equal((await auth.current(cash)).role, 'cashier');
      }
      final lost = AdminRecovery(
        auth,
        fault: (at) {
          if (at == AdminRecoveryBoundary.afterCommit)
            throw StateError('Lost response');
        },
      );
      await rejects(
        () => lost.recover(
          requestId: 'recover',
          username: 'owner',
          code: code,
          newPin: '246802',
        ),
      );
      equal(await recover(), 'admin');
      equal(
        await n("SELECT credential_revision FROM auth_users WHERE id='admin'"),
        2,
      );
      equal(
        await n(
          'SELECT count(*) FROM auth_recovery_codes WHERE consumed_ms IS NOT NULL',
        ),
        1,
      );
      equal(
        await n(
          "SELECT count(*) FROM auth_events WHERE action='admin_recovery'",
        ),
        1,
      );
      equal(await n('SELECT count(*) FROM auth_sessions WHERE revoked=0'), 0);
      await rejects(() => auth.current(admin));
      await rejects(() => auth.current(cash));
      await rejects(() => recover(request: 'replay'));
      await rejects(() => recover(pin: '135790'));
      await rejects(() => auth.login('owner', '468135'));
      admin = await auth.login('owner', '246802');
      final newCash = await auth.login('cashier', '468135');
      await rejects(
        () => auth.waive(
          session: newCash,
          requestId: 'before-reset',
          date: '2026-10-29',
          customerId: 'a',
          amountPaisa: 10000,
          reason: 'Synthetic pending approval',
          approval: approval,
        ),
      );
      equal(
        RecoverySchema(recoverySql()).preservedContent(owner.dataFile),
        before,
      );
      await rejects(
        () => recovery.rotate(newCash, 'cashier-code', pin: '468135'),
      );
      await rejects(() => recovery.rotate(admin, 'wrong-pin', pin: '111111'));
      final issued = await recovery.rotate(admin, 'issue-new', pin: '246802');
      equal(issued.generation, 2);
      equal(issued.code != null, true);
      equal(
        (await recovery.rotate(admin, 'issue-new', pin: '246802')).code,
        null,
      );
      final rotated = await recovery.rotate(
        admin,
        'rotate-again',
        pin: '246802',
      );
      equal(rotated.generation, 3);
      await rejects(
        () => recovery.recover(
          requestId: 'revoked',
          username: 'owner',
          code: issued.code!,
          newPin: '135790',
        ),
      );
      equal(
        await recovery.recover(
          requestId: 'second-recovery',
          username: 'OWNER',
          code: rotated.code!.toLowerCase(),
          newPin: '135790',
        ),
        'admin',
      );
      equal(
        await n("SELECT credential_revision FROM auth_users WHERE id='admin'"),
        3,
      );
      equal(
        await n(
          'SELECT count(*) FROM auth_recovery_codes WHERE consumed_ms IS NOT NULL',
        ),
        2,
      );
      await rejects(
        () => db.customStatement('DELETE FROM auth_recovery_codes'),
      );
      // A recovery code never restores an account's former Admin privileges.
      admin = await auth.login('owner', '135790');
      await auth.createUser(
        adminSession: admin,
        requestId: 'second-admin',
        id: 'admin2',
        username: 'owner2',
        name: 'Synthetic second Admin',
        role: 'admin',
        pin: '864209',
      );
      final restricted = await recovery.rotate(
        admin,
        'restricted-code',
        pin: '135790',
      );
      final admin2 = await auth.login('owner2', '864209');
      await auth.changeUser(admin2, 'admin', role: 'manager');
      Future<String> restrictedReset() => recovery.recover(
        requestId: 'restricted-reset',
        username: 'owner',
        code: restricted.code!,
        newPin: '246802',
      );
      await rejects(restrictedReset);
      await auth.changeUser(admin2, 'admin', role: 'admin', active: false);
      await rejects(restrictedReset);
      equal(await n("SELECT active FROM auth_users WHERE id='admin'"), 0);
      await auth.changeUser(admin2, 'admin', active: true);
      final fence = auth.recoveryGeneration.directory;
      final retainedFence = await fence.rename(
        '${home.path}/retained-security',
      );
      await rejects(restrictedReset);
      equal(
        fence.existsSync(),
        false,
      ); // Unauthenticated recovery cannot repair it.
      await retainedFence.rename(fence.path);
      await rejects(
        () => db.customStatement(
          'UPDATE auth_recovery_codes SET consumed_ms=NULL WHERE consumed_ms IS NOT NULL',
        ),
      );
      final logs = await db
          .customSelect('SELECT detail FROM auth_events')
          .get();
      equal(
        logs.any(
          (r) =>
              r.read<String>('detail').contains('MUNSHI-') ||
              [
                '468135',
                '246802',
                '135790',
              ].any((pin) => r.read<String>('detail').contains(pin)),
        ),
        false,
      );
      final stored = await db
          .customSelect('SELECT code_hash FROM auth_recovery_codes')
          .get();
      equal(
        stored.every(
          (r) =>
              r.read<String>('code_hash').length == 64 &&
              !r.read<String>('code_hash').contains('MUNSHI'),
        ),
        true,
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
        RecoverySchema(recoverySql()).preservedContent(owner.dataFile),
        before,
      );
      print(
        'PASS: $checks offline Admin recovery database assertions; one-time hashed code, atomic reset/revocation/audit, lost response, rotation, fresh PIN challenge and unchanged financial history.',
      );
    });
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(dir);
  }
}
