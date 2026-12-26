import 'dart:io';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/account_request_journal.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'account_fixture.dart';

Future<void> main(List<String> args) async {
  final home = Directory(args[0]);
  final app = ApplicationDatabase(
    home,
    accountSql(),
    restoreAuthority: (_) async {},
  );
  await app.start();
  await app.use((db) async {
    final auth = Authentication(db, AuthRuntime());
    final session = await auth.login('owner', '468135');
    final command = AccountOpeningCommand(
      requestId: 'opening-crash',
      date: '2026-11-01',
      accountId: 'wallet',
      name: 'JazzCash - Synthetic',
      kind: 'wallet',
      provider: 'JazzCash',
      note: 'Synthetic verified opening',
      receiveEnabled: true,
      create: true,
      amountPaisa: 125050,
    );
    AccountRequestJournal(home).stage('admin', command);
    if (args[1] == 'intent') exit(70);
    final setup = AccountSetup(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    );
    final approval = await setup.approve(session, '468135', command);
    await setup.post(session, command, approval: approval);
  });
  throw StateError('Requested account-opening crash not reached');
}
