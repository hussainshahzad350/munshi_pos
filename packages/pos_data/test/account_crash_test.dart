import 'dart:io';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/account_request_journal.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/shop_setup.dart';
import 'account_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_account_crash_',
  );
  var cases = 0;
  try {
    final seed = Directory('${root.path}/seed');
    var app = ApplicationDatabase(
      seed,
      accountSql(),
      restoreAuthority: (_) async {},
    );
    await app.start();
    try {
      await app.use((db) async {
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
        await AccountSetup(auth).reviewLimit(session, 'cap', 125050);
      });
      await app.backup(Directory('${root.path}/template'));
    } finally {
      await app.dispose();
    }
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/account_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final phase in [
      'intent',
      ...AccountSetupBoundary.values.map((b) => b.name),
    ]) {
      final home = Directory('${root.path}/$phase')..createSync();
      Directory('${home.path}/current').createSync();
      await File(
        '${root.path}/template/shop.sqlite',
      ).copy('${home.path}/current/shop.sqlite');
      final fence = Directory('${home.path}/security-generations')
        ..createSync();
      for (final file in Directory(
        '${seed.path}/security-generations',
      ).listSync().whereType<File>()) {
        await file.copy('${fence.path}/${file.uri.pathSegments.last}');
      }
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/account_worker.dart',
        home.path,
        phase,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          '$phase: ${result.exitCode} ${result.stdout} ${result.stderr}',
        );
      app = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async {},
      );
      try {
        await app.start();
        await app.use((db) async {
          Future<int> n(String q) async =>
              (await db.customSelect(q).getSingle()).data.values.single as int;
          final committed = phase == 'afterCommit';
          if (await n('SELECT count(*) FROM account_openings') !=
                  (committed ? 1 : 0) ||
              await n('SELECT count(*) FROM money_account_metadata') !=
                  (committed ? 1 : 0) ||
              await n('SELECT count(*) FROM account_setup_openings') !=
                  (committed ? 1 : 0) ||
              await n(
                    'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
                  ) !=
                  (committed ? 1 : 0) ||
              await n('SELECT count(*) FROM money_accounts') !=
                  (committed ? 2 : 1))
            throw StateError('Partial opening survived process death');
          final auth = Authentication(db, AuthRuntime());
          final session = await auth.login('owner', '468135');
          final setup = AccountSetup(auth),
              journal = AccountRequestJournal(home);
          final pending = journal.read()!;
          if (pending.actorId != 'admin' ||
              journal.pending.readAsStringSync().contains('468135'))
            throw StateError('Bad non-secret intent');
          final command = pending.command;
          final saved = await setup.committed(session, command);
          if ((saved != null) != committed)
            throw StateError('Wrong uncertain-result resolution');
          final id =
              saved ??
              await setup.post(
                session,
                command,
                approval: await setup.approve(session, '468135', command),
              );
          if (await setup.post(session, command) != id ||
              await n('SELECT count(*) FROM account_openings') != 1 ||
              await n('SELECT count(*) FROM money_events') != 0 ||
              await n(
                    "SELECT balance_paisa FROM expected_money WHERE account_id='wallet'",
                  ) !=
                  125050 ||
              await n(
                    'SELECT count(*) FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
                  ) !=
                  1 ||
              (await db
                      .customSelect(
                        'SELECT * FROM account_setup_reconciliation',
                      )
                      .get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty)
            throw StateError('Unsafe opening replay');
          journal.complete('admin', command, id);
          if (journal.read() != null)
            throw StateError('Resolved intent not archived');
        });
      } finally {
        await app.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual original-account-opening process-crash cases; durable intent plus nine posting boundaries, no partial metadata/approval/ledger, restart resolves saved result or requires fresh approval, no money movement duplication.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
