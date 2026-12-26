import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'auth_fixture.dart';

Future<void> main(List<String> args) async {
  final app = ApplicationDatabase(
    Directory(args[0]),
    authenticationSql(),
    restoreAuthority: (_) async {
      throw StateError('No ordinary restore authorized');
    },
    upgradeFault: (at) {
      if (args[1] == 'prepare' && at.name == args[2]) exit(70);
    },
    upgradeRestoreFault: (at) {
      if (args[1] == 'cutover' && at.name == args[2]) exit(70);
    },
  );
  await app.start();
  throw StateError('Requested upgrade crash was not reached');
}
