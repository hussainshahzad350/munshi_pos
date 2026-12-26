import 'dart:convert';
import 'dart:io';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
import 'auth_fixture.dart';

Future<void> main(List<String> args) async {
  final mode = args[0];
  final home = Directory(args[1]);
  final phase = args[2];
  if (mode == 'reset') {
    final code = await stdin
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first;
    final db = authenticationOpen(File('${home.path}/current/shop.sqlite'));
    await AdminRecovery(
      Authentication(db, AuthRuntime()),
      fault: (at) {
        if (at.name == phase) exit(70);
      },
    ).recover(
      requestId: 'recover-crash',
      username: 'owner',
      code: code,
      newPin: '246802',
    );
  } else {
    final store = BackupStore(RecoverySchema(authenticationSql()));
    await RestoreCoordinator(
      home,
      store,
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: (file) async {
        final db = authenticationOpen(file);
        try {
          await db.customSelect('SELECT * FROM recorded_earnings').getSingle();
        } finally {
          await db.close();
        }
      },
      fault: (at) {
        if (at.name == phase) exit(70);
      },
    ).restore(
      Directory(args[3]),
      RestoreRequest(
        'code-restore-crash',
        'manager',
        'Synthetic code restore',
        args[4],
      ),
    );
  }
  throw StateError('Requested Admin recovery crash not reached');
}
