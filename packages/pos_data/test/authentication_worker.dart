import 'dart:io';
import 'package:pos_data/authentication.dart';
import 'auth_fixture.dart';

Future<void> main(List<String> args) async {
  final db = authenticationOpen(File(args[0]));
  final auth = Authentication(db, AuthRuntime());
  final session = await auth.login('cashier', '468135');
  final approval = await auth.approveWaiver(
    actorSession: session,
    approverUsername: 'manager',
    approverPin: '975310',
    requestId: 'auth-crash',
    date: '2026-10-29',
    customerId: 'a',
    amountPaisa: 10000,
    reason: 'Synthetic approved crash waiver',
  );
  var hits = 0;
  await auth.waive(
    session: session,
    requestId: 'auth-crash',
    date: '2026-10-29',
    customerId: 'a',
    amountPaisa: 10000,
    reason: 'Synthetic approved crash waiver',
    approval: approval,
    fault: (at) {
      if (at.name == args[1] && ++hits == int.parse(args[2])) exit(70);
    },
  );
  throw StateError('Requested authorization crash was not reached');
}
