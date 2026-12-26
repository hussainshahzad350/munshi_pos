import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'catalogue_fixture.dart';

Future<void> main(List<String> args) async {
  final owner = ApplicationDatabase(
    Directory(args[0]),
    catalogueSql(),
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
    final token = await auth.login('owner', '468135'),
        products = ProductCreation(auth);
    final product = ProductCommand(
      'product-00000000000000000000000000000001',
      'Synthetic scanner item',
      'pc',
    );
    await products.stage(token, product);
    await products.post(token, product);
    await products.dismiss(token, product);
    final command = CatalogueCommand(
      'catalogue-00000000000000000000000000000001',
      'barcode',
      '0000123',
      productId: product.productId,
    );
    await CatalogueMetadata(auth).stage(token, command);
    if (args[1] == 'staged') exit(70);
    await CatalogueMetadata(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    ).apply(token, command);
  });
  throw StateError('Expected process exit');
}
