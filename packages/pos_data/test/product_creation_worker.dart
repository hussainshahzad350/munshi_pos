import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/product_creation.dart';
import 'account_fixture.dart';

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
    final service = ProductCreation(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    );
    final command = ProductCommand(
      'product-00000000000000000000000000000001',
      'Synthetic sealed bag 25 kg',
      'pc',
      templateId: 'sealed-item',
      templateRevision: 1,
    );
    await service.stage(token, command);
    await service.post(token, command);
  });
  throw StateError('Expected process exit');
}
