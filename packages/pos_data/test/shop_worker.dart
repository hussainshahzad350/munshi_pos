import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/shop_setup.dart';
import 'shop_fixture.dart';
import 'account_fixture.dart';

Future<void> main(List<String> args) async {
  final mode = args[0];
  final app = ApplicationDatabase(
    Directory(args[1]),
    mode == 'upgrade10' ? accountSql() : shopSql(),
    restoreAuthority: (_) async => throw StateError('No ordinary restore'),
    upgradeFault: (at) {
      if (mode.startsWith('upgrade') &&
          args[2] == 'prepare' &&
          at.name == args[3])
        exit(70);
    },
    upgradeRestoreFault: (at) {
      if (mode.startsWith('upgrade') &&
          args[2] == 'cutover' &&
          at.name == args[3])
        exit(70);
    },
  );
  await app.start();
  if (mode == 'shop') {
    await app.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      final session = await auth.login('owner', '468135');
      await ShopSetup(
        auth,
        fault: (at) {
          if (at.name == args[2]) exit(70);
        },
      ).save(
        session: session,
        requestId: 'shop-crash',
        name: 'Synthetic shop',
        phone: '',
        registerName: 'Main register',
      );
    });
  }
  throw StateError('Requested shop/upgrade crash was not reached');
}
