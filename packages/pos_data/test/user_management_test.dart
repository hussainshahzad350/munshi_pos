import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/user_management.dart';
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
  final root = Directory.current.createTempSync('synthetic_recovery_users_');
  final home = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    home,
    accountSql(),
    restoreAuthority: (_) async {},
  );
  late ManagedUser original;
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          users = UserManagement(Authentication(db, AuthRuntime()));
      // Use the same runtime: process-scoped sessions cannot cross runtimes.
      final service = UserManagement(auth);
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      final session = await auth.login('owner', '468135');
      Future<int> n(String q) async =>
          (await db.customSelect(q).getSingle()).data.values.single as int;
      equal((await service.list(session)).single.role, 'admin');
      await rejects(() => users.list(session));
      for (final role in ['manager', 'cashier']) {
        await Future.wait([
          for (var i = 0; i < 3; i++)
            auth.createUser(
              adminSession: session,
              requestId: 'create-$role',
              id: role,
              username: role,
              name: 'Synthetic $role',
              role: role,
              pin: '246802',
            ),
        ]);
        final token = await auth.login(role, '246802');
        await rejects(() => service.list(token));
        await rejects(
          () => auth.createUser(
            adminSession: token,
            requestId: 'forbidden',
            id: 'forbidden',
            username: 'forbidden',
            name: 'Forbidden',
            role: 'admin',
            pin: '135790',
          ),
        );
        final target = (await service.list(
          session,
        )).firstWhere((u) => u.id == role);
        await rejects(
          () => service.change(
            session: token,
            requestId: 'forbidden',
            expected: target,
            role: 'admin',
            active: true,
            reason: 'Forbidden',
          ),
        );
      }
      equal(await n('SELECT count(*) FROM auth_users'), 3);
      equal(await n('SELECT count(*) FROM auth_grants'), 0);
      equal(await n('SELECT count(*) FROM documents'), 0);
      equal(await n('SELECT count(*) FROM money_events'), 0);
      original = (await service.list(
        session,
      )).firstWhere((u) => u.id == 'cashier');
      final cashierSession = await auth.login('cashier', '246802');
      final admin = (await service.list(
        session,
      )).firstWhere((u) => u.id == 'admin');
      await rejects(
        () => service.change(
          session: session,
          requestId: 'last',
          expected: admin,
          role: 'cashier',
          active: true,
          reason: 'Cannot remove last Admin',
        ),
      );
      await rejects(
        () => service.change(
          session: session,
          requestId: 'last-off',
          expected: admin,
          role: 'admin',
          active: false,
          reason: 'Cannot disable last Admin',
        ),
      );
      for (final phase in UserChangeBoundary.values.where(
        (p) => p != UserChangeBoundary.afterCommit,
      )) {
        final beforeEvents = await n('SELECT count(*) FROM auth_events');
        final beforeRequests = await n('SELECT count(*) FROM auth_requests');
        await rejects(
          () =>
              UserManagement(
                auth,
                fault: (at) {
                  if (at == phase) throw StateError('Synthetic fault');
                },
              ).change(
                session: session,
                requestId: 'fault-${phase.name}',
                expected: original,
                role: 'manager',
                active: false,
                reason: 'Synthetic rollback',
              ),
        );
        equal(
          (await service.list(
            session,
          )).firstWhere((u) => u.id == 'cashier').role,
          'cashier',
        );
        equal(await n('SELECT count(*) FROM auth_events'), beforeEvents);
        equal(await n('SELECT count(*) FROM auth_requests'), beforeRequests);
        equal((await auth.current(cashierSession)).id, 'cashier');
      }
      await rejects(
        () =>
            UserManagement(
              auth,
              fault: (at) {
                if (at == UserChangeBoundary.afterCommit)
                  throw StateError('Lost response');
              },
            ).change(
              session: session,
              requestId: 'promote',
              expected: original,
              role: 'manager',
              active: true,
              reason: 'Reviewed promotion',
            ),
      );
      equal(
        (await service.list(session)).firstWhere((u) => u.id == 'cashier').role,
        'manager',
      );
      await rejects(() => auth.current(cashierSession));
      final events = await n(
        "SELECT count(*) FROM auth_events WHERE action='manage_user'",
      );
      await service.change(
        session: session,
        requestId: 'promote',
        expected: original,
        role: 'manager',
        active: true,
        reason: 'Reviewed promotion',
      );
      equal(
        await n("SELECT count(*) FROM auth_events WHERE action='manage_user'"),
        events,
      );
      await rejects(
        () => service.change(
          session: session,
          requestId: 'promote',
          expected: original,
          role: 'admin',
          active: true,
          reason: 'Different command',
        ),
      );
      await rejects(
        () => service.change(
          session: session,
          requestId: 'stale',
          expected: original,
          role: 'admin',
          active: true,
          reason: 'Stale review',
        ),
      );
      var current = (await service.list(
        session,
      )).firstWhere((u) => u.id == 'cashier');
      await rejects(
        () => service.change(
          session: session,
          requestId: 'blank',
          expected: current,
          role: 'admin',
          active: true,
          reason: ' ',
        ),
      );
      await rejects(
        () => service.change(
          session: session,
          requestId: 'noop',
          expected: current,
          role: 'manager',
          active: true,
          reason: 'No change',
        ),
      );
      final beforeRoundTrip = current;
      await service.change(
        session: session,
        requestId: 'round-up',
        expected: current,
        role: 'admin',
        active: true,
        reason: 'Synthetic role roundtrip',
      );
      current = (await service.list(
        session,
      )).firstWhere((u) => u.id == 'cashier');
      await service.change(
        session: session,
        requestId: 'round-down',
        expected: current,
        role: 'manager',
        active: true,
        reason: 'Synthetic role roundtrip',
      );
      await rejects(
        () => service.change(
          session: session,
          requestId: 'aba-stale',
          expected: beforeRoundTrip,
          role: 'cashier',
          active: true,
          reason: 'Old review must fail',
        ),
      );
      current = (await service.list(
        session,
      )).firstWhere((u) => u.id == 'cashier');
      await service.change(
        session: session,
        requestId: 'disable',
        expected: current,
        role: 'manager',
        active: false,
        reason: 'No longer employed',
      );
      await rejects(() => auth.login('cashier', '246802'));
      await rejects(
        () => db.customStatement(
          "DELETE FROM auth_events WHERE action='manage_user'",
        ),
      );
      equal(await n('SELECT count(*) FROM documents'), 0);
      equal(await n('SELECT count(*) FROM money_events'), 0);
      final audit =
          (await db
                  .customSelect(
                    "SELECT detail FROM auth_events WHERE action='manage_user'",
                  )
                  .get())
              .map((r) => r.read<String>('detail'))
              .join();
      equal(audit.contains('468135'), false);
      equal(audit.contains('246802'), false);
      equal(audit.contains('No longer employed'), true);
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          service = UserManagement(Authentication(db, AuthRuntime()));
      final session = await auth.login('owner', '468135');
      await rejects(() => service.list(session));
      final live = UserManagement(auth);
      await live.change(
        session: session,
        requestId: 'promote',
        expected: original,
        role: 'manager',
        active: true,
        reason: 'Reviewed promotion',
      );
      equal(
        (await live.list(session)).firstWhere((u) => u.id == 'cashier').active,
        false,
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
      'PASS: $checks actual user-management database assertions; Admin-only access, no default grants, last-Admin protection, rollback, stale review, session revocation and committed retry across restart.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
