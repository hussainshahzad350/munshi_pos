import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/saved_prices.dart';
import 'price_fixture.dart';

Future<void> main(List<String> args) async {
  final owner = ApplicationDatabase(
    Directory(args[0]),
    priceSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  await owner.start();
  await owner.use((db) async {
    final auth = Authentication(db, AuthRuntime());
    await auth.bootstrap(
      requestId: 'setup',
      id: 'admin',
      username: 'owner',
      name: 'Synthetic owner',
      pin: '468135',
    );
    final token = await auth.login('owner', '468135');
    await db.customStatement(
      "INSERT INTO products VALUES ('rice','Synthetic rice','g')",
    );
    final command = PriceCommand(
      'price-00000000000000000000000000000001',
      'rice',
      25000,
      'kg',
      'Synthetic reviewed price',
      0,
    );
    await SavedPrices(auth).stage(token, command);
    if (args[1] == 'staged') exit(70);
    await SavedPrices(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    ).apply(token, command);
  });
  throw StateError('Expected process exit');
}
