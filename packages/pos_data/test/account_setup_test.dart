import 'dart:io';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/account_request_journal.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/shop_setup.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f) async {
  var rejected = false;
  try {
    await f();
  } catch (_) {
    rejected = true;
  }
  equal(rejected, true);
}

AccountOpeningCommand command({
  String request = 'opening',
  String id = 'wallet',
  int amount = 125050,
  String note = 'Synthetic verified cutover',
  bool create = true,
  String name = 'JazzCash - Synthetic shop',
  String kind = 'wallet',
  String provider = 'JazzCash',
}) => AccountOpeningCommand(
  requestId: request,
  date: '2026-11-01',
  accountId: id,
  name: name,
  kind: kind,
  provider: provider,
  note: note,
  receiveEnabled: true,
  create: create,
  amountPaisa: amount,
);

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_account_setup_',
  );
  try {
    for (final phase in [null, ...AccountSetupBoundary.values]) {
      final home = Directory('${root.path}/${phase?.name ?? 'success'}');
      final app = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async {},
      );
      await app.start();
      try {
        await app.use((db) async {
          Future<int> n(String q) async =>
              (await db.customSelect(q).getSingle()).data.values.single as int;
          final auth = Authentication(db, AuthRuntime());
          await auth.bootstrap(
            requestId: 'admin',
            id: 'admin',
            username: 'owner',
            name: 'Synthetic',
            pin: '468135',
          );
          final session = await auth.login('owner', '468135');
          await ShopSetup(auth).save(
            session: session,
            requestId: 'shop',
            name: 'Synthetic',
            phone: '',
            registerName: 'Main',
          );
          final setup = AccountSetup(auth);
          final cmd = command();
          equal(await setup.reviewedLimit(session), null);
          await rejects(() => setup.approve(session, '468135', cmd));
          equal(await n('SELECT count(*) FROM account_openings'), 0);
          await setup.reviewLimit(session, 'review-cap', 125050);
          await setup.reviewLimit(session, 'review-cap', 125050);
          equal((await setup.reviewedLimit(session))!.revision, 1);
          await rejects(() => setup.reviewLimit(session, 'review-cap', 125051));
          await rejects(
            () => setup.approve(session, '468135', command(amount: 125051)),
          );
          await rejects(() => setup.approve(session, '111111', cmd));
          equal(
            await n("SELECT failed_attempts FROM auth_users WHERE id='admin'"),
            1,
          );
          final approval = await setup.approve(session, '468135', cmd);
          final journal = AccountRequestJournal(home);
          journal.stage('admin', cmd);
          equal(journal.read()!.command.amountPaisa, 125050);
          equal(journal.pending.readAsStringSync().contains('468135'), false);
          if (phase != null) {
            final failing = AccountSetup(
              auth,
              fault: (at) {
                if (at == phase) throw StateError('Injected opening failure');
              },
            );
            await rejects(() => failing.post(session, cmd, approval: approval));
            final committed = phase == AccountSetupBoundary.afterCommit;
            equal(
              await n('SELECT count(*) FROM account_openings'),
              committed ? 1 : 0,
            );
            equal(
              await n('SELECT count(*) FROM account_setup_openings'),
              committed ? 1 : 0,
            );
            equal(
              await n('SELECT count(*) FROM money_account_metadata'),
              committed ? 1 : 0,
            );
            equal(
              await n('SELECT count(*) FROM money_accounts'),
              committed ? 2 : 1,
            );
            equal(
              await n(
                'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
              ),
              committed ? 1 : 0,
            );
            equal(await n('SELECT count(*) FROM documents'), committed ? 1 : 0);
          }
          final id = await setup.post(session, cmd, approval: approval);
          equal(id, 'account_opening:opening');
          equal(await setup.post(session, cmd), id);
          equal(await setup.committed(session, cmd), id);
          final results = await Future.wait(
            List.generate(8, (_) => setup.post(session, cmd)),
          );
          equal(results.toSet().length, 1);
          equal(
            await n(
              "SELECT balance_paisa FROM expected_money WHERE account_id='wallet'",
            ),
            125050,
          );
          equal(await n('SELECT count(*) FROM money_events'), 0);
          equal(await n('SELECT count(*) FROM stock_movements'), 0);
          equal(await n('SELECT count(*) FROM party_entries'), 0);
          equal(await n('SELECT count(*) FROM shifts'), 0);
          final earnings =
              (await db
                      .customSelect('SELECT * FROM recorded_earnings')
                      .getSingle())
                  .data
                  .values;
          equal(earnings.every((value) => value == 0), true);
          equal(await n('SELECT count(*) FROM documents'), 1);
          equal(await n('SELECT count(*) FROM account_openings'), 1);
          equal(await n('SELECT count(*) FROM audit_events'), 1);
          equal(
            await n(
              'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
            ),
            1,
          );
          equal(
            (await db.customSelect('SELECT reason FROM documents').getSingle())
                .read<String>('reason'),
            cmd.note,
          );
          equal(
            (await setup.accounts(
              session,
            )).where((a) => a.id == 'cash-drawer').single.openingPaisa,
            null,
          );
          equal(
            (await setup.accounts(
              session,
            )).where((a) => a.id == 'wallet').single.provider,
            'JazzCash',
          );
          await rejects(
            () => setup.post(session, command(note: 'Changed note')),
          );
          await rejects(
            () => setup.post(
              session,
              command(request: 'another', id: 'other'),
              approval: approval,
            ),
          );
          await rejects(
            () => db.customStatement(
              "UPDATE account_setup_openings SET note='Changed'",
            ),
          );
          await rejects(
            () => db.customStatement('DELETE FROM money_account_metadata'),
          );
          await rejects(() async => journal.complete('other-admin', cmd, id));
          await rejects(
            () async => journal.stage('admin', command(id: 'other')),
          );
          journal.complete('admin', cmd, id);
          equal(journal.read(), null);
          equal(
            Directory('${home.path}/account-request-history').listSync().length,
            1,
          );
          await setup.reviewLimit(session, 'lower-cap', 0);
          equal(
            (await db
                    .customSelect('SELECT * FROM account_setup_reconciliation')
                    .get())
                .length,
            0,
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
          if (phase == null) {
            await auth.createUser(
              adminSession: session,
              requestId: 'manager',
              id: 'manager',
              username: 'manager',
              name: 'Synthetic Manager',
              role: 'manager',
              pin: '975310',
            );
            final manager = await auth.login('manager', '975310');
            await rejects(() => setup.reviewLimit(manager, 'denied', 100));
            await rejects(() => setup.accounts(manager));
            await rejects(
              () => setup.approve(manager, '975310', command(id: 'other')),
            );
            equal((await setup.reviewedLimit(session))!.maximumPaisa, 0);
            final zero = command(
              request: 'explicit-zero',
              id: 'cash-drawer',
              amount: 0,
              create: false,
              name: 'Cash drawer',
              kind: 'cash',
              provider: '',
            );
            final token = await setup.approve(session, '468135', zero);
            await setup.post(session, zero, approval: token);
            equal(
              await n(
                "SELECT amount_paisa FROM account_openings WHERE account_id='cash-drawer'",
              ),
              0,
            );
            equal(await n('SELECT count(*) FROM money_events'), 0);
          }
        });
      } finally {
        await app.dispose();
      }
      final restart = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async {},
      );
      try {
        await restart.start();
        await restart.use((db) async {
          final auth = Authentication(db, AuthRuntime());
          final session = await auth.login('owner', '468135');
          equal(
            await AccountSetup(auth).post(session, command()),
            'account_opening:opening',
          );
        });
      } finally {
        await restart.dispose();
      }
    }
    final home = Directory('${root.path}/binding');
    final app = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async {},
    );
    await app.start();
    try {
      await app.use((db) async {
        var elapsed = 0;
        final runtime = AuthRuntime(
          wallMillis: () => 1800000000000,
          elapsedMillis: () => elapsed,
        );
        final auth = Authentication(db, runtime);
        await auth.bootstrap(
          requestId: 'admin',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic',
          pin: '468135',
        );
        final session = await auth.login('owner', '468135');
        await ShopSetup(auth).save(
          session: session,
          requestId: 'shop',
          name: 'Synthetic',
          phone: '',
          registerName: 'Main',
        );
        final setup = AccountSetup(auth);
        await setup.reviewLimit(session, 'cap', 200000);
        final cmd = command();
        var token = await setup.approve(session, '468135', cmd);
        final otherSession = await auth.login('owner', '468135');
        await rejects(() => setup.post(otherSession, cmd, approval: token));
        await rejects(
          () => setup.post(session, command(amount: 125051), approval: token),
        );
        elapsed += 30000;
        await rejects(() => setup.post(session, cmd, approval: token));
        token = await setup.approve(session, '468135', cmd);
        await setup.reviewLimit(session, 'revised-cap', 200000);
        await rejects(() => setup.post(session, cmd, approval: token));
        token = await setup.approve(session, '468135', cmd);
        final delayed = AccountSetup(
          auth,
          fault: (at) {
            if (at == AccountSetupBoundary.identity) elapsed += 30000;
          },
        );
        await rejects(() => delayed.post(session, cmd, approval: token));
        equal(
          (await db
                  .customSelect('SELECT count(*) n FROM money_account_metadata')
                  .getSingle())
              .read<int>('n'),
          0,
        );
        token = await setup.approve(session, '468135', cmd);
        final interleaving = command(request: 'other-opening', id: 'another');
        final otherApproval = await setup.approve(
          session,
          '468135',
          interleaving,
        );
        await setup.post(session, interleaving, approval: otherApproval);
        await rejects(() => setup.post(session, cmd, approval: token));
        token = await setup.approve(session, '468135', cmd);
        await setup.post(session, cmd, approval: token);
        equal(
          (await db
                  .customSelect(
                    'SELECT sum(balance_paisa) n FROM expected_money',
                  )
                  .getSingle())
              .read<int>('n'),
          250100,
        );
        equal(
          (await db
                  .customSelect('SELECT * FROM account_setup_reconciliation')
                  .get())
              .length,
          0,
        );
        final journal = AccountRequestJournal(home);
        final abandoned = command(
          request: 'cancel-before-post',
          id: 'cancelled-wallet',
        );
        final unusedApproval = await setup.approve(
          session,
          '468135',
          abandoned,
        );
        journal.stage('admin', abandoned);
        await setup.cancel(
          session,
          abandoned,
          'Synthetic wrong account selected',
        );
        await setup.cancel(
          session,
          abandoned,
          'Synthetic wrong account selected',
        );
        equal(await setup.cancelled(session, abandoned), true);
        await rejects(
          () => setup.cancel(session, abandoned, 'Changed cancellation reason'),
        );
        await rejects(
          () => setup.post(session, abandoned, approval: unusedApproval),
        );
        await rejects(() => setup.approve(session, '468135', abandoned));
        await rejects(
          () => setup.cancel(session, cmd, 'Cannot cancel posted history'),
        );
        journal.archiveCancelled('admin', abandoned);
        equal(journal.read(), null);
        equal(
          (await db
                  .customSelect('SELECT count(*) n FROM account_openings')
                  .getSingle())
              .read<int>('n'),
          2,
        );
        final concurrent = command(
          request: 'concurrent-first-submit',
          id: 'concurrent-wallet',
          amount: 1,
        );
        final concurrentApproval = await setup.approve(
          session,
          '468135',
          concurrent,
        );
        final simultaneous = await Future.wait(
          List.generate(
            8,
            (_) =>
                setup.post(session, concurrent, approval: concurrentApproval),
          ),
        );
        equal(simultaneous.toSet().length, 1);
        equal(
          (await db
                  .customSelect('SELECT count(*) n FROM account_openings')
                  .getSingle())
              .read<int>('n'),
          3,
        );
        equal(
          (await db
                  .customSelect(
                    'SELECT sum(balance_paisa) n FROM expected_money',
                  )
                  .getSingle())
              .read<int>('n'),
          250101,
        );
        equal(
          (await db
                  .customSelect('SELECT * FROM account_setup_reconciliation')
                  .get())
              .length,
          0,
        );
        journal.pending.writeAsStringSync('{torn-intent');
        await rejects(() async => journal.read());
        await rejects(
          () async => journal.stage('admin', command(request: 'new')),
        );
        equal(journal.pending.readAsStringSync(), '{torn-intent');
      });
    } finally {
      await app.dispose();
    }
    print(
      'PASS: $checks protected original-account-opening database assertions; explicit caps, real fresh PIN, exact-effect/session/revision/expiry binding, atomic consumption/posting, all nine faults, durable non-secret intent and zero fabricated money movement.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
