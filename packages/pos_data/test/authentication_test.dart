import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/credentials.dart';
import 'auth_fixture.dart';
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
  final dir = Directory.current.createTempSync('synthetic_recovery_auth_');
  final home = Directory('${dir.path}/home')..createSync();
  Directory('${home.path}/current').createSync();
  final initial = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await initial.close();
  final owner = ApplicationDatabase(
    home,
    authenticationSql(),
    restoreAuthority: (_) async {},
  );
  var elapsed = 0;
  var wall = 1800000000000;
  final runtime = AuthRuntime(
    wallMillis: () => wall,
    elapsedMillis: () => elapsed,
  );
  String? rememberedAdmin;
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, runtime);
      Future<int> n(String q) async =>
          (await db.customSelect(q).getSingle()).data.values.single as int;
      equal(await auth.needsSetup(), true);
      equal(
        (await Future.wait([
          for (var submit = 0; submit < 2; submit++)
            auth.bootstrap(
              requestId: 'setup',
              id: 'admin',
              username: 'owner',
              name: 'Synthetic Admin',
              pin: '468135',
            ),
        ])).map((result) => result.id).toSet().single,
        'admin',
      );
      equal(await auth.needsSetup(), false);
      equal(await n('SELECT count(*) FROM auth_users'), 1);
      equal(
        (await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic Admin',
          pin: '468135',
        )).id,
        'admin',
      );
      await rejects(
        () => auth.bootstrap(
          requestId: 'second-setup',
          id: 'other',
          username: 'other',
          name: 'Other',
          pin: '468135',
        ),
      );
      var admin = await auth.login('OWNER', '468135');
      equal((await auth.current(admin)).role, 'admin');
      await rejects(() => auth.changeUser(admin, 'admin', active: false));
      await rejects(() => auth.changeUser(admin, 'admin', role: 'cashier'));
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
      final credentials = await db
          .customSelect(
            "SELECT * FROM auth_users WHERE id IN ('admin','cashier') ORDER BY id",
          )
          .get();
      equal(
        credentials.first.read<String>('salt') ==
            credentials.last.read<String>('salt'),
        false,
      );
      equal(
        credentials.first.read<String>('verifier') ==
            credentials.last.read<String>('verifier'),
        false,
      );
      equal(credentials.first.read<String>('algorithm'), credentialAlgorithm);
      var cash = await auth.login('cashier', '468135');
      await rejects(() => auth.reviewWaiverLimit(cash, 'manager', 10000));
      await rejects(
        () => auth.createUser(
          adminSession: cash,
          requestId: 'bad',
          id: 'bad',
          username: 'bad',
          name: 'Bad',
          role: 'admin',
          pin: '468135',
        ),
      );
      Future<String> approve(
        String key, {
        int amount = 10000,
        String approver = 'manager',
        String pin = '975310',
      }) => auth.approveWaiver(
        actorSession: cash,
        approverUsername: approver,
        approverPin: pin,
        requestId: key,
        date: '2026-10-29',
        customerId: 'a',
        amountPaisa: amount,
        reason: 'Synthetic reviewed waiver',
      );
      Future<String> waive(
        String key, {
        String? grant,
        String? token,
        int amount = 10000,
        String customer = 'a',
        String reason = 'Synthetic reviewed waiver',
        FaultInjector? fault,
      }) => auth.waive(
        session: token ?? cash,
        requestId: key,
        date: '2026-10-29',
        customerId: customer,
        amountPaisa: amount,
        reason: reason,
        approval: grant,
        fault: fault,
      );
      await rejects(() => approve('no-grant'));
      await auth.reviewWaiverLimit(
        admin,
        'manager',
        10000,
      ); // Synthetic reviewed values, not product defaults.
      await auth.reviewWaiverLimit(admin, 'cashier', 999999);
      await rejects(
        () => approve('cashier-approver', approver: 'cashier', pin: '468135'),
      );
      await rejects(() => approve('over-cap', amount: 10001));
      await rejects(() => waive('no-approval'));
      final grant = await approve('atomic'); // Inclusive Manager cap.
      await rejects(() => waive('other-request', grant: grant));
      await rejects(() => waive('atomic', grant: grant, amount: 9999));
      await rejects(() => waive('atomic', grant: grant, customer: 'b'));
      await rejects(
        () => waive('atomic', grant: grant, reason: 'Different effect'),
      );
      final otherSession = await auth.login('cashier', '468135');
      await rejects(() => waive('atomic', grant: grant, token: otherSession));
      final beforeMoney = await n('SELECT count(*) FROM money_events');
      final beforeDues = await n(
        "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
      );
      final beforeAudit = await n(
        "SELECT count(*) FROM auth_events WHERE action='consume_waiver'",
      );
      for (final entry in {
        WriteBoundary.document: 1,
        WriteBoundary.ledger: 2,
        WriteBoundary.audit: 1,
        WriteBoundary.request: 1,
        WriteBoundary.beforeCommit: 1,
      }.entries) {
        for (var target = 1; target <= entry.value; target++) {
          var hit = 0;
          await rejects(
            () => waive(
              'atomic',
              grant: grant,
              fault: (at) {
                if (at == entry.key && ++hit == target)
                  throw StateError('Injected');
              },
            ),
          );
          equal(hit, target);
          equal(
            await n(
              'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
            ),
            0,
          );
          equal(
            await n(
              "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
            ),
            beforeDues,
          );
          equal(await n('SELECT count(*) FROM money_events'), beforeMoney);
          equal(
            await n(
              "SELECT count(*) FROM auth_events WHERE action='consume_waiver'",
            ),
            beforeAudit,
          );
        }
      }
      await rejects(
        () => waive(
          'atomic',
          grant: grant,
          fault: (at) {
            if (at == WriteBoundary.afterCommit)
              throw StateError('Lost response');
          },
        ),
      );
      equal(
        (await Future.wait([
          for (var i = 0; i < 8; i++) waive('atomic'),
        ])).toSet().single,
        'customer_waiver:atomic',
      );
      equal(
        await n(
          'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
        ),
        1,
      );
      equal(
        await n("SELECT balance_paisa FROM party_balances WHERE party_id='a'"),
        beforeDues - 10000,
      );
      equal(await n('SELECT count(*) FROM money_events'), beforeMoney);
      equal(await n('SELECT waiver_loss_paisa FROM recorded_earnings'), 20000);
      final stalePolicy = await approve('stale-policy');
      await auth.reviewWaiverLimit(admin, 'manager', 10000);
      await rejects(() => waive('stale-policy', grant: stalePolicy));
      final staleStock = await approve('stale-context');
      await PositiveStockWriter(db, (_, _, _) async {}).collect(
        requestId: 'other-activity',
        actor: 'fixture',
        date: '2026-10-29',
        customerId: 'a',
        accountId: 'bank',
        tenderPaisa: 1,
        confirmed: true,
      );
      await rejects(() => waive('stale-context', grant: staleStock));
      final expired = await approve('expired');
      elapsed += 30000;
      wall -= 1000000000000;
      await rejects(() => waive('expired', grant: expired));
      elapsed += 300000;
      await rejects(() => auth.current(cash));
      await rejects(() => auth.current(admin));
      admin = await auth.login('owner', '468135');
      cash = await auth.login('cashier', '468135');
      final restart = Authentication(
        db,
        AuthRuntime(wallMillis: () => wall, elapsedMillis: () => 0),
      );
      await rejects(() => restart.current(cash));
      for (var i = 0; i < 5; i++)
        await rejects(() => auth.login('manager', '111111'));
      equal(
        await n("SELECT failed_attempts FROM auth_users WHERE id='manager'"),
        5,
      );
      await rejects(() => auth.login('manager', '975310'));
      await rejects(() => restart.login('manager', '975310'));
      elapsed += 60000;
      final unlocked = await auth.login('manager', '975310');
      equal((await auth.current(unlocked)).role, 'manager');
      equal(
        await n("SELECT failed_attempts FROM auth_users WHERE id='manager'"),
        0,
      );
      await auth.changeUser(admin, 'cashier', pin: '246802');
      await rejects(() => auth.current(cash));
      await rejects(() => auth.login('cashier', '468135'));
      cash = await auth.login('cashier', '246802');
      equal((await auth.current(cash)).id, 'cashier');
      // Durable retry after a new runtime/PIN login needs no second approval.
      equal(await waive('atomic'), 'customer_waiver:atomic');
      await auth.changeUser(admin, 'manager', active: false);
      await rejects(() => auth.login('manager', '975310'));
      await auth.changeUser(admin, 'manager', active: true);
      await rejects(
        () => auth.current(unlocked),
      ); // Reactivation cannot resurrect the old session.
      await auth.createUser(
        adminSession: admin,
        requestId: 'admin2',
        id: 'admin2',
        username: 'admin2',
        name: 'Synthetic Admin 2',
        role: 'admin',
        pin: '135790',
      );
      await auth.changeUser(admin, 'admin', active: false);
      await rejects(() => auth.current(admin));
      final admin2 = await auth.login('admin2', '135790');
      await rejects(() => auth.changeUser(admin2, 'admin2', role: 'cashier'));
      await rejects(
        () => db.customStatement("DELETE FROM auth_users WHERE id='admin2'"),
      );
      await rejects(
        () => db.customStatement("UPDATE auth_events SET detail='changed'"),
      );
      await rejects(() => db.customStatement("DELETE FROM auth_approvals"));
      await rejects(
        () => db.customStatement(
          "UPDATE auth_approvals SET consumed_document_id='customer_waiver:atomic' WHERE consumed_document_id IS NOT NULL",
        ),
      );
      await auth.logout(cash);
      await rejects(() => auth.current(cash));
      final texts = await db
          .customSelect('SELECT detail FROM auth_events')
          .get();
      equal(
        texts.any(
          (r) => [
            '468135',
            '975310',
            '246802',
            '135790',
          ].any((pin) => r.read<String>('detail').contains(pin)),
        ),
        false,
      );
      equal(
        (await db.customSelect('SELECT token_hash FROM auth_sessions').get())
            .any((r) => r.read<String>('token_hash') == cash),
        false,
      );
      for (final view in [
        'auth_reconciliation',
        'waiver_reconciliation',
        'stock_reconciliation',
      ])
        equal((await db.customSelect('SELECT * FROM $view').get()).length, 0);
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA integrity_check').getSingle())
            .data
            .values
            .single,
        'ok',
      );
      rememberedAdmin = admin2;
      equal(
        await n(
          "SELECT count(*) FROM auth_sessions WHERE user_id='admin2' AND revoked=0",
        ),
        1,
      );
    });
    await owner.dispose();
    final reopened = ApplicationDatabase(
      home,
      authenticationSql(),
      restoreAuthority: (_) async {},
    );
    try {
      await reopened.start();
      await reopened.use((db) async {
        final auth = Authentication(
          db,
          runtime,
        ); // Same process/runtime, new connection generation.
        await rejects(() => auth.current(rememberedAdmin!));
        equal(
          (await auth.current(await auth.login('admin2', '135790'))).role,
          'admin',
        );
      });
    } finally {
      await reopened.dispose();
    }
    print(
      'PASS: $checks real Argon2id authentication/approved-waiver database assertions; throttling, monotonic expiry, reviewed caps, action/session/version binding, atomic consumption, connection reauthentication and immutable security audit.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(dir);
  }
}
