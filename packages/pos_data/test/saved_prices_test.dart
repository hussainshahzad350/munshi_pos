import 'dart:io';
import 'dart:convert';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/saved_prices.dart';
import 'package:pos_data/positive_stock.dart';
import 'price_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(Future<Object?> Function() action, [Type? type]) async {
  try {
    await action();
  } catch (e) {
    if (type != null && e.runtimeType != type) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

Future<void> rejectsText(
  Future<Object?> Function() action,
  String fragment,
) async {
  try {
    await action();
  } catch (e) {
    equal(e.toString().contains(fragment), true);
    return;
  }
  throw StateError('Expected database constraint rejection');
}

String key(int n) => 'price-${n.toRadixString(16).padLeft(32, '0')}';
Future<void> main() async {
  final root = Directory.current.createTempSync(
        'synthetic_recovery_saved_prices_',
      ),
      home = Directory('${root.path}/home');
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
      final admin = await auth.login('owner', '468135'),
          prices = SavedPrices(auth);
      for (final role in ['manager', 'cashier'])
        await auth.createUser(
          adminSession: admin,
          requestId: role,
          id: role,
          username: role,
          name: role,
          role: role,
          pin: '246802',
        );
      var manager = await auth.login('manager', '246802');
      final cashier = await auth.login('cashier', '246802');
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Synthetic premium rice','g'),('oil','Synthetic oil 1 L','pc')",
      );
      await db.customStatement(
        "INSERT INTO parties VALUES ('c','customer','Synthetic customer')",
      );
      Future<int> count(String table) async =>
          (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
              .read<int>('n');
      equal(await prices.current(cashier, 'rice'), null);
      final first = PriceCommand(
        key(1),
        'rice',
        25000,
        'kg',
        'Initial reviewed shelf price',
        0,
      );
      for (final rate in [0, -1, 1000000000001])
        await rejects(
          () async =>
              PriceCommand(key(99), 'rice', rate, 'kg', 'Invalid rate', 0),
          ArgumentError,
        );
      await rejects(() => prices.stage(cashier, first), AuthenticationFailure);
      await rejects(
        () => prices.history(cashier, 'rice'),
        AuthenticationFailure,
      );
      await rejects(() => prices.apply(admin, first), StateError);
      await prices.stage(admin, first);
      final requests = await count('auth_requests'),
          events = await count('auth_events');
      for (final point in [
        PriceBoundary.history,
        PriceBoundary.request,
        PriceBoundary.audit,
        PriceBoundary.beforeCommit,
      ]) {
        await rejects(
          () => SavedPrices(
            auth,
            fault: (at) {
              if (at == point) throw StateError('Synthetic interruption');
            },
          ).apply(admin, first),
          StateError,
        );
        equal(await count('product_price_changes'), 0);
        equal(await count('auth_requests'), requests);
        equal(await count('auth_events'), events);
      }
      await rejects(
        () => SavedPrices(
          auth,
          fault: (at) {
            if (at == PriceBoundary.afterCommit)
              throw StateError('Lost response');
          },
        ).apply(admin, first),
        StateError,
      );
      await Future.wait([
        for (var i = 0; i < 4; i++) prices.apply(admin, first),
      ]);
      equal(await count('product_price_changes'), 1);
      equal((await prices.current(cashier, 'rice'))!.ratePaisa, 25000);
      equal((await prices.pending(admin))!.saved, true);
      await prices.dismiss(admin, first);
      final writer = PositiveStockWriter(db, (_, _, _) async {});
      await writer.openingStock(
        requestId: 'stock',
        actor: 'admin',
        date: '2026-11-02',
        productId: 'rice',
        quantityBase: 2000,
        valuePaisa: 20000,
      );
      await writer.sell(
        requestId: 'old-sale',
        actor: 'admin',
        date: '2026-11-02',
        customerId: 'c',
        items: [const SaleItem('rice', 500, 'kg', 25000)],
      );
      equal(
        (await db
                .customSelect('SELECT amount_paisa FROM sale_lines')
                .getSingle())
            .read<int>('amount_paisa'),
        12500,
      );
      equal(
        (await db.customSelect('SELECT cogs_paisa FROM sale_lines').getSingle())
            .read<int>('cogs_paisa'),
        5000,
      );
      Future<String> financial() async => jsonEncode({
        for (final table in [
          'documents',
          'requests',
          'audit_events',
          'stock_movements',
          'stock_balances',
          'sales',
          'sale_lines',
          'party_entries',
          'money_events',
        ])
          table: (await db.customSelect('SELECT * FROM $table').get())
              .map((r) => r.data)
              .toList(),
      });
      final before = await financial();
      final change = PriceCommand(
        key(2),
        'rice',
        26500,
        'kg',
        'Reviewed new shelf price',
        1,
      );
      await prices.stage(manager, change);
      await rejects(() => prices.apply(admin, change), StateError);
      await Future.wait([
        for (var i = 0; i < 4; i++) prices.apply(manager, change),
      ]);
      equal((await prices.current(cashier, 'rice'))!.revision, 2);
      await prices.dismiss(manager, change);
      // Stale review remains stale even if the amount changes away and back.
      final stale = PriceCommand(
        key(3),
        'rice',
        29000,
        'kg',
        'Stale reviewed amount',
        2,
      );
      await prices.stage(admin, stale);
      for (final (id, rate, revision) in [(4, 25000, 2), (5, 26500, 3)]) {
        final command = PriceCommand(
          key(id),
          'rice',
          rate,
          'kg',
          'Independent shelf change',
          revision,
        );
        await prices.stage(manager, command);
        await prices.apply(manager, command);
        await prices.dismiss(manager, command);
      }
      await rejects(() => prices.apply(admin, stale), StateError);
      equal((await prices.current(admin, 'rice'))!.ratePaisa, 26500);
      await prices.dismiss(admin, stale);
      await prices.apply(admin, first);
      equal((await prices.current(cashier, 'rice'))!.revision, 4);
      final permission = PriceCommand(
        key(6),
        'rice',
        26550,
        'kg',
        'Reviewed fractional rupee price',
        4,
      );
      await prices.stage(manager, permission);
      await auth.changeUser(admin, 'manager', role: 'cashier', active: true);
      await rejects(
        () => prices.apply(manager, permission),
        AuthenticationFailure,
      );
      final demoted = await auth.login('manager', '246802');
      await rejects(
        () => prices.apply(demoted, permission),
        AuthenticationFailure,
      );
      await auth.changeUser(admin, 'manager', role: 'manager', active: true);
      manager = await auth.login('manager', '246802');
      await prices.apply(manager, permission);
      await prices.dismiss(manager, permission);
      equal(await financial(), before);
      final history = await prices.history(admin, 'rice');
      equal(history.length, 5);
      equal(history.first.oldRatePaisa, 26500);
      equal(history.first.ratePaisa, 26550);
      equal(history.last.oldRatePaisa, null);
      equal(history.last.oldUnit, null);
      // A bill-only explicit rate does not change the saved price/history.
      await writer.sell(
        requestId: 'bill-only',
        actor: 'admin',
        date: '2026-11-02',
        customerId: 'c',
        items: [const SaleItem('rice', 500, 'kg', 24000)],
      );
      equal((await prices.current(cashier, 'rice'))!.ratePaisa, 26550);
      equal((await prices.history(admin, 'rice')).length, 5);
      equal(
        (await db
                .customSelect(
                  "SELECT l.rate_paisa FROM sale_lines l JOIN documents d ON d.id=l.document_id WHERE d.request_id='old-sale'",
                )
                .getSingle())
            .read<int>('rate_paisa'),
        25000,
      );
      await rejects(
        () => prices.stage(
          admin,
          PriceCommand(key(7), 'rice', 1, 'L', 'Wrong dimension', 5),
        ),
        ArgumentError,
      );
      await rejects(
        () => prices.stage(
          admin,
          PriceCommand(key(7), 'rice', 26550, 'kg', 'No effective change', 5),
        ),
        ArgumentError,
      );
      final cancelled = PriceCommand(
        key(8),
        'rice',
        27000,
        'kg',
        'Cancelled price',
        5,
      );
      await prices.stage(admin, cancelled);
      await prices.dismiss(admin, cancelled);
      await rejects(() => prices.apply(admin, cancelled), StateError);
      await rejects(
        () =>
            db.customStatement('UPDATE product_price_changes SET rate_paisa=1'),
      );
      await rejects(
        () => db.customStatement('DELETE FROM product_price_changes'),
      );
      for (final (rate, revision, message) in [
        ('1.5', 'revision+1', 'REAL'),
        ('0', 'revision+1', 'CHECK'),
        ('27000', 'revision+2', 'Saved price review is stale'),
      ]) {
        await rejectsText(
          () => db.customStatement(
            "INSERT INTO product_price_changes SELECT 'invalid-sql',product_id,$revision,request_id,product_name,product_base_unit,rate_paisa,unit,$rate,unit,base_per_unit,'admin','Synthetic invalid SQL',entered_ms FROM current_product_prices WHERE product_id='rice'",
          ),
          message,
        );
      }
      final perGram = PriceCommand(
        key(10),
        'rice',
        27,
        'g',
        'Explicit price per gram',
        5,
      );
      await prices.stage(admin, perGram);
      await prices.apply(admin, perGram);
      await prices.dismiss(admin, perGram);
      final changedUnit = (await prices.history(admin, 'rice')).first;
      equal(changedUnit.oldUnit, 'kg');
      equal(changedUnit.unit, 'g');
      equal(changedUnit.oldRatePaisa, 26550);
      final oil = PriceCommand(
        key(9),
        'oil',
        35000,
        'pc',
        'Explicit sealed bottle price',
        0,
      );
      await prices.stage(admin, oil);
      await prices.apply(admin, oil);
      await rejects(
        () => db.customStatement(
          "UPDATE products SET base_unit='ml' WHERE id='oil'",
        ),
      );
      equal(
        (await db
                .customSelect('SELECT * FROM saved_price_reconciliation')
                .get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM sale_reconciliation').get())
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
      final auth = Authentication(db, AuthRuntime()),
          token = await Authentication(db, AuthRuntime()).needsSetup();
      equal(token, false);
      final session = await auth.login('owner', '468135'),
          prices = SavedPrices(auth);
      final pending = (await prices.pending(session))!;
      equal(pending.saved, true);
      equal(pending.command.ratePaisa, 35000);
      await prices.apply(session, pending.command);
      equal((await prices.history(session, 'oil')).length, 1);
      equal((await prices.current(session, 'rice'))!.ratePaisa, 27);
      equal((await prices.current(session, 'rice'))!.unit, 'g');
      await auth.logout(session);
      await rejects(
        () => prices.apply(session, pending.command),
        AuthenticationFailure,
      );
    });
    print(
      'PASS: $checks actual saved-price SQLite assertions; exact history, stale/ABA and role rejection, atomic retry, unchanged sale/COGS/stock/ledgers, restart.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
