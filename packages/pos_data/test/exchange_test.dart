import 'dart:convert';
import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(Future<Object?> Function() action) async {
  var failed = false;
  try {
    await action();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_exchange_');
  final sql = [
    for (final name in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
      '005_equal_exchange.sql',
    ])
      File('sql/$name').readAsStringSync(),
  ];
  MunshiDatabase open() => MunshiDatabase(
    File('${dir.path}/shop.sqlite'),
    sql[0],
    positiveStockMigration: sql[1],
    returnsMigration: sql[2],
    cashMigration: sql[3],
    exchangeMigration: sql[4],
  );
  var db = open();
  Future<void> authority(String actor, String action, String payload) async {
    if (actor != 'manager') throw StateError('Manager required');
  }

  var writer = PositiveStockWriter(db, authority);
  Future<int> n(String query, String col) async =>
      (await db.customSelect(query).getSingle()).read<int>(col);
  Future<String> snapshot() async {
    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
        )
        .get();
    return jsonEncode([
      for (final t in tables)
        [
          t.read<String>('name'),
          (await db
                  .customSelect(
                    'SELECT * FROM "${t.read<String>('name')}" ORDER BY rowid',
                  )
                  .get())
              .map((r) => r.data)
              .toList(),
        ],
    ]);
  }

  Future<String> exchange({
    String key = 'x',
    String actor = 'manager',
    int quantity = 1,
    int price = 10000,
    String product = 'b',
    String bucket = 'saleable',
  }) => writer.equalExchange(
    requestId: key,
    actor: actor,
    date: '2026-10-29',
    saleId: 'sale:original',
    lineNumber: 0,
    quantityBase: quantity,
    bucket: bucket,
    reason: 'Synthetic exchange',
    replacement: [SaleItem(product, 1, 'pc', price)],
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('c','customer','Synthetic customer')",
    );
    await db.customStatement(
      "INSERT INTO products VALUES ('a','Original item','pc'),('b','Replacement item','pc')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('bank','Synthetic bank','bank',1)",
    );
    for (final product in ['a', 'b']) {
      await writer.openingStock(
        requestId: 'opening-$product',
        actor: 'manager',
        date: '2026-10-28',
        productId: product,
        quantityBase: 4,
        valuePaisa: product == 'a' ? 24000 : 32000,
      );
    }
    await writer.sell(
      requestId: 'original',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'c',
      items: [SaleItem('a', 3, 'pc', 10000)],
      paidPaisa: 30000,
      accountId: 'bank',
      confirmed: true,
    );
    // An earlier excess belongs to its own obligation, never this exchange.
    await writer.collect(
      requestId: 'old-excess',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'c',
      accountId: 'bank',
      tenderPaisa: 500,
      confirmed: true,
    );
    final before = await snapshot();
    // A caller can choose arbitrary request IDs. Never silently adopt an
    // already posted standalone sale as a newly atomic exchange child.
    final rollback = Object();
    try {
      await db.transaction(() async {
        await writer.sell(
          requestId: 'equal_exchange:x:replacement',
          actor: 'manager',
          date: '2026-10-29',
          customerId: 'c',
          items: [const SaleItem('b', 1, 'pc', 10000)],
        );
        final collisionBefore = await snapshot();
        await rejects(() => exchange());
        equal(await snapshot(), collisionBefore);
        throw rollback;
      });
    } catch (error) {
      if (!identical(error, rollback)) rethrow;
    }
    equal(await snapshot(), before);
    await rejects(() => exchange(actor: 'cashier'));
    await rejects(() => exchange(price: 11000));
    await rejects(() => exchange(product: 'a'));
    await rejects(() => exchange(quantity: 4));
    equal(await snapshot(), before);
    // Discover every logical write occurrence on a rolled-back attempt, then
    // inject each occurrence (including both child savepoints and the parent).
    final occurrences = <WriteBoundary, int>{};
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        occurrences[at] = (occurrences[at] ?? 0) + 1;
        if (at == WriteBoundary.beforeCommit && occurrences[at] == 3)
          throw StateError('Discovery rollback');
      },
    );
    await rejects(() => exchange());
    equal(occurrences.containsKey(WriteBoundary.afterCommit), false);
    equal(await snapshot(), before);
    for (final entry in occurrences.entries) {
      for (var target = 1; target <= entry.value; target++) {
        var hit = 0;
        writer = PositiveStockWriter(
          db,
          authority,
          fault: (at) {
            if (at == entry.key && ++hit == target)
              throw StateError('Injected');
          },
        );
        await rejects(() => exchange());
        equal(hit, target);
        equal(await snapshot(), before);
      }
    }
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        if (at == WriteBoundary.afterCommit) throw StateError('Lost response');
      },
    );
    await rejects(() => exchange());
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await exchange(), 'equal_exchange:x');
    equal(
      (await Future.wait([
        for (var i = 0; i < 8; i++) exchange(),
      ])).toSet().length,
      1,
    );
    equal(await n('SELECT count(*) n FROM equal_exchanges', 'n'), 1);
    equal(
      await n(
        "SELECT balance_paisa n FROM party_balances WHERE party_id='c'",
        'n',
      ),
      0,
    );
    equal(await n('SELECT sum(amount_paisa) n FROM money_events', 'n'), 30500);
    equal(
      await n('SELECT sum(remaining_paisa) n FROM refund_balances', 'n'),
      500,
    );
    equal(
      await n('SELECT net_sales_paisa n FROM recorded_earnings', 'n'),
      30000,
    );
    equal(
      await n('SELECT net_cogs_paisa n FROM recorded_earnings', 'n'),
      20000,
    );
    // Original margin Rs120 -> Rs100: equal price, Rs20 higher replacement cost.
    equal(
      await n(
        "SELECT value_paisa n FROM stock_balances WHERE product_id='a'",
        'n',
      ),
      12000,
    );
    equal(
      await n(
        "SELECT value_paisa n FROM stock_balances WHERE product_id='b'",
        'n',
      ),
      24000,
    );
    await rejects(
      () => exchange(price: 9000),
    ); // Same request, changed payload.
    await rejects(
      () => db.customStatement("UPDATE equal_exchanges SET reason='changed'"),
    );
    await rejects(() => db.customStatement('DELETE FROM equal_exchanges'));
    await rejects(
      () => db.customStatement(
        "UPDATE documents SET effective_at='2026-10-29' WHERE id='sale:original'",
      ),
    );
    // A second partial exchange can quarantine the original unit.
    await exchange(key: 'x2', bucket: 'quarantine');
    equal(
      await n(
        "SELECT value_paisa n FROM stock_balances WHERE product_id='a' AND bucket='quarantine'",
        'n',
      ),
      6000,
    );
    await exchange(key: 'x3');
    await rejects(() => exchange(key: 'x4'));
    equal(await n('SELECT sum(quantity_base) n FROM sale_returns', 'n'), 3);
    equal(
      await n('SELECT net_cogs_paisa n FROM recorded_earnings', 'n'),
      24000,
    );
    for (final view in [
      'exchange_reconciliation',
      'sale_reconciliation',
      'return_reconciliation',
      'stock_reconciliation',
    ]) {
      equal((await db.customSelect('SELECT * FROM $view').get()).length, 0);
    }
    equal((await db.customSelect('PRAGMA foreign_key_check').get()).length, 0);
    equal(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
          .data
          .values
          .single,
      'ok',
    );
    print(
      'PASS: $checks linked-exchange database assertions; ${occurrences.values.fold<int>(0, (a, b) => a + b)} injected write occurrences.',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
