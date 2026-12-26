import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/purchase_sources.dart';
import 'account_fixture.dart';
import 'purchase_sources_test.dart' show command;

Future<void> main(List<String> args) async {
  final owner = ApplicationDatabase(
    Directory(args[0]),
    accountSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  await owner.start();
  await owner.use((db) async {
    final auth = Authentication(db, AuthRuntime());
    if (await auth.needsSetup()) {
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
    }
    final token = await auth.login('owner', '468135');
    final service = PurchaseSources(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    );
    await db.customStatement(
      "INSERT INTO parties VALUES ('supplier','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO products VALUES ('rice','Rice premium','g')",
    );
    final purchase = command();
    await service.stage(token, purchase);
    await service.post(token, purchase);
  });
  throw StateError('Expected process exit');
}
