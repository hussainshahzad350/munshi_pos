import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/customer_opening.dart';

var assertions = 0;
void check(bool valid, String why) {
  assertions++;
  if (!valid) throw StateError(why);
}

Future<void> rejects(Future<Object?> Function() f) async {
  var failed = false;
  try {
    await f();
  } catch (_) {
    failed = true;
  }
  check(failed, 'Expected rejection');
}

Future<void> main() async {
  final temp = Directory.current.createTempSync('synthetic_stock_');
  final schema = File('sql/001_foundation.sql').readAsStringSync();
  final migration = File('sql/002_positive_stock.sql').readAsStringSync();
  final file = File('${temp.path}/shop.sqlite');
  var db = MunshiDatabase(file, schema);
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('c','customer','Synthetic اردو customer'),('s','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO products VALUES ('rice','Synthetic rice','g')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('wallet','Wallet - Shop','wallet',1),('cash','Cash drawer','cash',1)",
    );
    await db.customStatement(
      "INSERT INTO parties VALUES ('old','customer','Existing v1 customer')",
    );
    await CustomerOpeningWriter(db, (_, _, _) async {}).post(
      requestId: 'prior-opening',
      actorId: 'manager',
      customerId: 'old',
      amountPaisa: 12345,
      effectiveDate: '2026-10-01',
      note: 'Synthetic prior-version opening',
    );
    await db.close();
    db = MunshiDatabase(file, schema, positiveStockMigration: migration);
    check(
      (await db.customSelect('PRAGMA user_version').getSingle())
              .data
              .values
              .single ==
          2,
      'v1 migration',
    );
    check(
      (await db
                  .customSelect(
                    "SELECT balance_paisa FROM party_balances WHERE party_id='old'",
                  )
                  .getSingle())
              .read<int>('balance_paisa') ==
          12345,
      'Migration preserves posted opening',
    );
    check(
      (await db
                  .customSelect(
                    "SELECT effective_at FROM documents WHERE id='opening:prior-opening'",
                  )
                  .getSingle())
              .read<String>('effective_at') ==
          '2026-10-01',
      'Migration preserves original date',
    );
    Future<void> authority(String actor, String action, String payload) async {
      if (actor != 'manager' && !(actor == 'cashier' && action == 'sale'))
        throw StateError('Denied');
    }

    var writer = PositiveStockWriter(db, authority);
    Future<String> source(String key, int qty, int cost) => writer.savePurchase(
      requestId: key,
      actor: 'manager',
      date: '2026-10-28',
      supplierId: 's',
      productId: 'rice',
      quantityBase: qty,
      totalCostPaisa: cost,
    );
    Future<int> scalar(String sql, String name) async =>
        (await db.customSelect(sql).getSingle()).read<int>(name);
    final first = await source('p1', 10000, 250000);
    await rejects(
      () => db.customStatement(
        "INSERT INTO party_entries VALUES ('illegal-source-charge',?,'s','charge',250000)",
        [first],
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO stock_movements VALUES ('illegal-source-stock',?,'rice','saleable','accepted',10000,250000)",
        [first],
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO money_events VALUES ('illegal-source-money',?,'receipt','wallet',250000)",
        [first],
      ),
    );
    check(
      await scalar('SELECT count(*) n FROM stock_movements', 'n') == 0,
      'Source does not create inventory',
    );
    check(
      await scalar(
            'SELECT balance_paisa FROM party_balances WHERE party_id=\'s\'',
            'balance_paisa',
          ) ==
          0,
      'Source does not charge supplier',
    );
    for (final boundary in [
      WriteBoundary.document,
      WriteBoundary.stock,
      WriteBoundary.ledger,
      WriteBoundary.audit,
      WriteBoundary.request,
      WriteBoundary.beforeCommit,
    ]) {
      writer = PositiveStockWriter(
        db,
        authority,
        fault: (at) {
          if (at == boundary) throw StateError('Injected');
        },
      );
      await rejects(
        () => writer.accept(
          requestId: 'r1',
          actor: 'manager',
          date: '2026-10-28',
          sourceId: first,
          quantityBase: 10000,
        ),
      );
      check(
        await scalar('SELECT count(*) n FROM accepted_receipts', 'n') == 0,
        'Receipt rollback $boundary',
      );
      check(
        await scalar('SELECT count(*) n FROM stock_movements', 'n') == 0,
        'Stock rollback $boundary',
      );
      check(
        await scalar(
              "SELECT count(*) n FROM party_entries WHERE party_id='s'",
              'n',
            ) ==
            0,
        'Liability rollback $boundary',
      );
      check(
        await scalar('SELECT count(*) n FROM stock_balances', 'n') == 0,
        'Cache rollback $boundary',
      );
    }
    writer = PositiveStockWriter(db, authority);
    await writer.accept(
      requestId: 'r1',
      actor: 'manager',
      date: '2026-10-28',
      sourceId: first,
      quantityBase: 10000,
    );
    final second = await source('p2', 20000, 560000);
    await writer.accept(
      requestId: 'r2',
      actor: 'manager',
      date: '2026-10-28',
      sourceId: second,
      quantityBase: 15000,
    );
    check(
      await scalar(
            'SELECT balance_paisa FROM party_balances WHERE party_id=\'s\'',
            'balance_paisa',
          ) ==
          670000,
      'Only accepted supplier charge',
    );
    await writer.accept(
      requestId: 'r3',
      actor: 'manager',
      date: '2026-10-28',
      sourceId: second,
      quantityBase: 5000,
    );
    check(
      await scalar('SELECT value_paisa FROM stock_balances', 'value_paisa') ==
          810000,
      'AC-P-02 inventory cost',
    );
    check(
      await scalar(
            'SELECT quantity_base FROM stock_balances',
            'quantity_base',
          ) ==
          30000,
      'AC-P-02 quantity',
    );
    await rejects(
      () => writer.accept(
        requestId: 'overreceipt',
        actor: 'manager',
        date: '2026-10-28',
        sourceId: second,
        quantityBase: 1,
      ),
    );
    Future<String> sale({
      String key = 'sale',
      int qty = 3000,
      int rate = 30000,
      String unit = 'kg',
      String account = 'wallet',
      bool confirmed = true,
      String actor = 'cashier',
    }) => writer.sell(
      requestId: key,
      actor: actor,
      date: '2026-10-28',
      customerId: 'c',
      items: [SaleItem('rice', qty, unit, rate)],
      paidPaisa: 50000,
      accountId: account,
      confirmed: confirmed,
    );
    for (final boundary in [
      WriteBoundary.document,
      WriteBoundary.stock,
      WriteBoundary.ledger,
      WriteBoundary.money,
      WriteBoundary.audit,
      WriteBoundary.request,
      WriteBoundary.beforeCommit,
    ]) {
      writer = PositiveStockWriter(
        db,
        authority,
        fault: (at) {
          if (at == boundary) throw StateError('Injected');
        },
      );
      await rejects(() => sale());
      check(
        await scalar('SELECT count(*) n FROM sales', 'n') == 0,
        'Sale rollback $boundary',
      );
      check(
        await scalar('SELECT count(*) n FROM money_events', 'n') == 0,
        'Money rollback $boundary',
      );
      check(
        await scalar(
              'SELECT quantity_base FROM stock_balances',
              'quantity_base',
            ) ==
            30000,
        'Sale stock rollback $boundary',
      );
      check(
        await scalar('SELECT count(*) n FROM stock_reconciliation', 'n') == 0,
        'Reconcile rollback $boundary',
      );
    }
    writer = PositiveStockWriter(db, authority);
    await rejects(() => sale(confirmed: false));
    await rejects(() => sale(account: 'cash'));
    await rejects(() => sale(unit: 'L'));
    await rejects(() => sale(qty: 31000));
    await rejects(() => sale(rate: 10000));
    await rejects(() => sale(actor: 'unknown'));
    await db.customStatement(
      "UPDATE money_accounts SET receive_enabled=0 WHERE id='wallet'",
    );
    await rejects(() => sale());
    await db.customStatement(
      "UPDATE money_accounts SET receive_enabled=1 WHERE id='wallet'",
    );
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        if (at == WriteBoundary.afterCommit) throw StateError('Lost response');
      },
    );
    await rejects(() => sale());
    await db.close();
    db = MunshiDatabase(file, schema, positiveStockMigration: migration);
    writer = PositiveStockWriter(db, authority);
    check(await sale() == 'sale:sale', 'Lost response retry');
    final submitted = await Future.wait(List.generate(8, (_) => sale()));
    check(submitted.every((id) => id == 'sale:sale'), 'Duplicate retry');
    await rejects(() => sale(qty: 2000));
    check(await scalar('SELECT count(*) n FROM sales', 'n') == 1, 'One sale');
    check(
      await scalar('SELECT count(*) n FROM money_events', 'n') == 1,
      'One canonical payment',
    );
    check(
      await scalar(
            "SELECT amount_paisa FROM party_entries WHERE party_id='c' AND role='charge'",
            'amount_paisa',
          ) ==
          90000,
      'Full charge',
    );
    check(
      await scalar(
            "SELECT amount_paisa FROM party_entries WHERE party_id='c' AND role='receipt'",
            'amount_paisa',
          ) ==
          -50000,
      'Separate receipt',
    );
    check(
      await scalar(
            "SELECT balance_paisa FROM party_balances WHERE party_id='c'",
            'balance_paisa',
          ) ==
          40000,
      'Running dues',
    );
    check(
      await scalar('SELECT cogs_paisa FROM sales', 'cogs_paisa') == 81000,
      'Historical COGS',
    );
    check(
      await scalar('SELECT value_paisa FROM stock_balances', 'value_paisa') ==
          729000,
      'Remaining value',
    );
    check(
      await scalar('SELECT count(*) n FROM stock_reconciliation', 'n') == 0,
      'Ledger/cache match',
    );
    await db.customStatement(
      "UPDATE products SET name='Renamed rice' WHERE id='rice'",
    );
    await db.customStatement(
      "UPDATE parties SET name='Renamed customer' WHERE id='c'",
    );
    await db.customStatement(
      "UPDATE money_accounts SET name='Renamed wallet' WHERE id='wallet'",
    );
    check(
      (await db
                  .customSelect(
                    'SELECT product_name,unit,rate_paisa FROM sale_lines',
                  )
                  .getSingle())
              .read<String>('product_name') ==
          'Synthetic rice',
      'Item snapshot',
    );
    check(
      (await db.customSelect('SELECT customer_name FROM sales').getSingle())
              .read<String>('customer_name') ==
          'Synthetic اردو customer',
      'Customer snapshot',
    );
    check(
      (await db
                  .customSelect('SELECT account_name FROM sale_payments')
                  .getSingle())
              .read<String>('account_name') ==
          'Wallet - Shop',
      'Account snapshot',
    );
    for (final sql in [
      "UPDATE sales SET total_paisa=1",
      "DELETE FROM sale_lines",
      "UPDATE accepted_receipts SET cost_paisa=1",
      "UPDATE sale_payments SET account_name='fake'",
    ]) {
      await rejects(() => db.customStatement(sql));
    }
    await rejects(
      () => db.customStatement(
        "INSERT INTO sale_lines VALUES ('sale:sale',1,'rice','rice',1,'kg',1000,12.5,1,1)",
      ),
    );
    check(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
              .data
              .values
              .single ==
          'ok',
      'Integrity',
    );
    check(
      (await db.customSelect('PRAGMA foreign_key_check').get()).isEmpty,
      'Foreign keys',
    );
    check(
      await scalar('SELECT count(*) n FROM sale_reconciliation', 'n') == 0,
      'Sale components reconcile',
    );
    check(
      await scalar('SELECT count(*) n FROM receipt_reconciliation', 'n') == 0,
      'Receipt components reconcile',
    );
    // Fresh simultaneous submissions (not merely retry of a committed request).
    final fresh = await Future.wait(
      List.generate(8, (_) => sale(key: 'fresh')),
    );
    check(fresh.every((id) => id == 'sale:fresh'), 'Concurrent fresh key');
    check(
      await scalar('SELECT count(*) n FROM sales', 'n') == 2,
      'Exactly one fresh sale',
    );
    // Different requests see live balances: only one competing 17kg cart fits.
    final competing = await Future.wait(
      ['a', 'b'].map((key) async {
        try {
          await sale(key: key, qty: 17000);
          return true;
        } catch (_) {
          return false;
        }
      }),
    );
    check(
      competing.where((ok) => ok).length == 1,
      'Stale carts cannot oversell',
    );
    check(
      await scalar(
            'SELECT quantity_base FROM stock_balances',
            'quantity_base',
          ) ==
          7000,
      'Conserved stock after competing sales',
    );
    await writer.sell(
      requestId: 'drain',
      actor: 'cashier',
      date: '2026-10-28',
      customerId: 'c',
      items: [const SaleItem('rice', 7000, 'kg', 30000)],
    );
    check(
      await scalar('SELECT value_paisa FROM stock_balances', 'value_paisa') ==
          0,
      'Last removal drains stock value',
    );
    check(
      await scalar('SELECT count(*) n FROM stock_reconciliation', 'n') == 0,
      'Final reconciliation',
    );
    // A draft edit during async submission must not change the committed payload.
    final tinySource = await source('identity-source', 1, 1);
    await writer.accept(
      requestId: 'identity-receipt',
      actor: 'manager',
      date: '2026-10-28',
      sourceId: tinySource,
      quantityBase: 1,
    );
    final draft = [const SaleItem('rice', 1, 'g', 2)];
    final pending = writer.sell(
      requestId: 'identity-sale',
      actor: 'cashier',
      date: '2026-10-28',
      customerId: 'c',
      items: draft,
    );
    draft.clear();
    await pending;
    check(
      await scalar(
            "SELECT total_paisa FROM sales WHERE document_id='sale:identity-sale'",
            'total_paisa',
          ) ==
          2,
      'In-flight cart retains original payload',
    );
    stdout.writeln(
      'PASS $assertions positive-stock Drift assertions; receipts, sale/payment, migration, rollback and retry',
    );
  } finally {
    await db.close();
    temp.deleteSync(recursive: true);
  }
}
