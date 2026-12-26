import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/stock_opening.dart';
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
    final service = StockOpenings(
      auth,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    );
    await service.reviewLimit(token, 'limit', 'admin', 50000);
    final command = StockOpeningCommand(
      'stock-opening-00000000000000000000000000000001',
      'rice',
      'Rice premium',
      'g',
      '2',
      'kg',
      50000,
      '2026-11-07',
      'Synthetic evidenced cost',
    );
    await service.stage(token, command);
    final approval = await service.approve(token, '468135', command);
    await service.post(token, command, approval: approval);
  });
  throw StateError('Expected process exit');
}
