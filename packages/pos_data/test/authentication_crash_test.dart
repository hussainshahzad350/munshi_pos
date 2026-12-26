import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'auth_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final dir = Directory.current.createTempSync(
    'synthetic_recovery_auth_crash_',
  );
  var cases = 0;
  try {
    final sql = authenticationSql();
    final source = Directory('${dir.path}/source')..createSync();
    Directory('${source.path}/current').createSync();
    final original = await seedRecovery(
      File('${source.path}/current/shop.sqlite'),
      1000,
    );
    await original.close();
    final owner = ApplicationDatabase(
      source,
      sql,
      restoreAuthority: (_) async {},
    );
    await owner.start();
    try {
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic Admin',
          pin: '468135',
        );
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
      });
      await owner.backup(Directory('${dir.path}/template'));
    } finally {
      await owner.dispose();
    }
    final worker = await prepareCrashWorker(
      dir,
      workerFile: 'test/authentication_worker.dart',
      extraFiles: ['test/auth_fixture.dart', 'test/recovery_fixture.dart'],
    );
    for (final entry in {
      'document': 1,
      'ledger': 2,
      'audit': 1,
      'request': 1,
      'beforeCommit': 1,
      'afterCommit': 1,
    }.entries) {
      for (var occurrence = 1; occurrence <= entry.value; occurrence++) {
        final file = File('${dir.path}/${entry.key}-$occurrence.sqlite');
        await File('${dir.path}/template/shop.sqlite').copy(file.path);
        final result = await Process.run(Platform.resolvedExecutable, [
          'run',
          'test/authentication_worker.dart',
          file.path,
          entry.key,
          '$occurrence',
        ], workingDirectory: worker.path);
        if (result.exitCode != 70)
          throw StateError(
            'Auth ${entry.key}/$occurrence: ${result.exitCode} ${result.stdout} ${result.stderr}',
          );
        final db = authenticationOpen(file);
        try {
          Future<int> n(String q) async =>
              (await db.customSelect(q).getSingle()).data.values.single as int;
          final committed = entry.key == 'afterCommit';
          if (await n(
                    'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
                  ) !=
                  (committed ? 1 : 0) ||
              await n(
                    "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                  ) !=
                  (committed ? 41000 : 51000))
            throw StateError('Partial approval or waiver survived');
          final money = await n('SELECT count(*) FROM money_events');
          final auth = Authentication(db, AuthRuntime());
          final session = await auth.login('cashier', '468135');
          final approval = committed
              ? null
              : await auth.approveWaiver(
                  actorSession: session,
                  approverUsername: 'manager',
                  approverPin: '975310',
                  requestId: 'auth-crash',
                  date: '2026-10-29',
                  customerId: 'a',
                  amountPaisa: 10000,
                  reason: 'Synthetic approved crash waiver',
                );
          Future<String> post() => auth.waive(
            session: session,
            requestId: 'auth-crash',
            date: '2026-10-29',
            customerId: 'a',
            amountPaisa: 10000,
            reason: 'Synthetic approved crash waiver',
            approval: approval,
          );
          final id = await post();
          if (await post() != id) throw StateError('Retry changed result');
          if (await n(
                    "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                  ) !=
                  41000 ||
              await n(
                    'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
                  ) !=
                  1 ||
              await n('SELECT count(*) FROM money_events') != money ||
              await n('SELECT waiver_loss_paisa FROM recorded_earnings') !=
                  20000)
            throw StateError('Duplicate authorization/economic effects');
          for (final view in ['auth_reconciliation', 'waiver_reconciliation'])
            if ((await db.customSelect('SELECT * FROM $view').get()).isNotEmpty)
              throw StateError(view);
          if ((await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA integrity_check').getSingle())
                      .data
                      .values
                      .single !=
                  'ok')
            throw StateError('Integrity');
        } finally {
          await db.close();
        }
        cases++;
      }
    }
    print(
      'PASS: $cases actual credential/approval-to-waiver process-crash cases; no orphaned consumption, once-only loss/dues effect, reauthentication and committed retry without new approval.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
