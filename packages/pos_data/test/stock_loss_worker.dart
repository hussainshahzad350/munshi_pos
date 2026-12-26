import 'package:pos_data/positive_stock.dart';
import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/stock_loss.dart';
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
    await auth.bootstrap(
      requestId: 'setup',
      id: 'admin',
      username: 'owner',
      name: 'Synthetic Admin',
      pin: '468135',
    );
    final token = await auth.login('owner', '468135');
    await db.customStatement(
      "INSERT INTO products VALUES ('rice','Rice premium','g')",
    );
    final service = StockLosses(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    );
    await service.reviewLimit(token, 'limit', 'admin', 50000);
    final writer = PositiveStockWriter(db, (_, _, _) async {});
    await writer.openingStock(
      requestId: 'seed',
      actor: 'admin',
      date: '2026-11-01',
      productId: 'rice',
      quantityBase: 2000,
      valuePaisa: 50000,
    );
    final command = await service.prepare(
      token,
      StockLossInput(
        'stock-loss-00000000000000000000000000000001',
        'rice',
        '0.5',
        'kg',
        '2026-11-07',
        'damaged',
        'Synthetic counted loss',
      ),
    );
    final approval = await service.approve(token, '468135', command);
    await service.post(token, command, approval: approval);
  });
  throw StateError('Expected process exit');
}
