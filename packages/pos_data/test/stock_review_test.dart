import 'dart:convert';
import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/stock_review.dart';
import 'price_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(Future<Object?> Function() action) async {
  try {
    await action();
  } catch (_) {
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_stock_review_',
  );
  final home = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    home,
    priceSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  try {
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
      final session = await auth.login('owner', '468135');
      final service = StockReviews(auth);
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g'),('oil','Oil 1 L','pc')",
      );
      var review = await service.read(session, 'rice');
      equal(review.hasMovements, false);
      equal(review.positions.length, 2);
      equal(review.positions.first.quantityBase, 0);
      equal(review.movements.length, 0);
      await rejects(() => service.read(session, 'missing'));
      await rejects(() => service.read(session, 'rice', limit: 0));
      await rejects(() => service.read(session, 'rice', limit: 101));
      final writer = PositiveStockWriter(db, (_, _, _) async {});
      await writer.openingStock(
        requestId: 'first',
        actor: 'admin',
        date: '2026-11-01',
        productId: 'rice',
        quantityBase: 2000,
        valuePaisa: 50000,
      );
      await writer.loseStock(
        requestId: 'loss',
        actor: 'admin',
        date: '2026-11-03',
        productId: 'rice',
        quantityBase: 500,
        reason: 'damaged',
      );
      await writer.openingStock(
        requestId: 'oil',
        actor: 'admin',
        date: '2026-11-02',
        productId: 'oil',
        quantityBase: 1,
        valuePaisa: 35000,
      );
      Future<String> financial() async => jsonEncode([
        for (final table in [
          'documents',
          'requests',
          'audit_events',
          'stock_movements',
          'stock_balances',
          'stock_openings',
          'money_events',
          'party_entries',
        ])
          (await db.customSelect('SELECT * FROM $table ORDER BY 1').get())
              .map((r) => r.data)
              .toList(),
      ]);
      final before = await financial();
      review = await service.read(session, 'rice', limit: 1);
      equal(review.product.baseUnit, 'g');
      equal(review.hasMovements, true);
      equal(review.positions.first.quantityBase, 1500);
      equal(review.positions.first.valuePaisa, 37500);
      equal(review.movements.single.quantityBase, -500);
      equal(review.movements.single.valuePaisa, -12500);
      equal(review.movements.single.date, '2026-11-03');
      equal(review.movements.single.actor, 'admin');
      equal(review.movements.single.role, 'loss');
      final older = await service.read(
        session,
        'rice',
        limit: 1,
        afterId: review.nextId,
      );
      equal(older.movements.single.quantityBase, 2000);
      equal(older.movements.single.valuePaisa, 50000);
      equal(older.nextId, null);
      equal(older.positions.first.quantityBase, 1500);
      await rejects(() => service.read(session, 'oil', afterId: review.nextId));
      equal(await financial(), before);
      for (final role in ['manager', 'cashier']) {
        await auth.createUser(
          adminSession: session,
          requestId: role,
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
        final token = await auth.login(role, '246802');
        if (role == 'manager') {
          equal((await service.read(token, 'rice')).movements.length, 2);
        } else {
          await rejects(() => service.read(token, 'rice'));
        }
        await auth.logout(token);
        await rejects(() => service.read(token, 'rice'));
      }
      await db.customStatement(
        "DELETE FROM stock_balances WHERE product_id='rice'",
      );
      await rejects(() => service.read(session, 'rice'));
      equal(
        (await db
                .customSelect(
                  "SELECT * FROM stock_balances WHERE product_id='rice'",
                )
                .get())
            .length,
        0,
      );
      await db.customStatement(
        "INSERT INTO stock_balances VALUES ('rice','saleable',1500,37500)",
      );
      await db.customStatement(
        "INSERT INTO stock_balances VALUES ('oil','quarantine',0,0)",
      );
      await rejects(() => service.read(session, 'oil'));
      await db.customStatement(
        "DELETE FROM stock_balances WHERE product_id='oil' AND bucket='quarantine'",
      );
      await db.customStatement(
        "UPDATE stock_balances SET value_paisa=37499 WHERE product_id='rice'",
      );
      await rejects(() => service.read(session, 'rice'));
      await db.customStatement(
        "UPDATE stock_balances SET value_paisa=37500 WHERE product_id='rice'",
      );
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      priceSql(),
      restoreAuthority: (_) async => throw StateError('Denied'),
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      final session = await auth.login('owner', '468135');
      final review = await StockReviews(auth).read(session, 'rice');
      equal(review.positions.first.valuePaisa, 37500);
      equal(review.movements.length, 2);
      await auth.logout(session);
      await rejects(() => StockReviews(auth).read(session, 'rice'));
    });
    print(
      'PASS: $checks actual SQLite stock review assertions: posted opening/loss costs, stable pages, authority, missing/orphan/mismatched cache rejection, unchanged ledgers and restart. No new posting facade certified.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
