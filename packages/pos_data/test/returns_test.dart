import 'dart:io';
import 'dart:convert';
import 'package:pos_core/posting.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f) async {
  bool rejected = false;
  try {
    await f();
  } catch (_) {
    rejected = true;
  }
  equal(rejected, true);
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_returns_');
  final file = File('${dir.path}/shop.sqlite');
  MunshiDatabase open({bool enableReturns = true, bool enableCash = false}) =>
      MunshiDatabase(
        file,
        File('sql/001_foundation.sql').readAsStringSync(),
        positiveStockMigration: File(
          'sql/002_positive_stock.sql',
        ).readAsStringSync(),
        returnsMigration: enableReturns
            ? File('sql/003_returns.sql').readAsStringSync()
            : null,
        cashMigration: enableCash
            ? File('sql/004_cash_collections.sql').readAsStringSync()
            : null,
      );
  var db = open(enableReturns: false);
  Future<void> authority(String actor, String action, String payload) async {
    if (actor != 'manager') throw StateError('Manager required');
  }

  var writer = PositiveStockWriter(db, authority);
  Future<int> n(String sql, String col) async =>
      (await db.customSelect(sql).getSingle()).read<int>(col);
  Future<String> returned({
    String key = 'return',
    int qty = 1,
    String bucket = 'saleable',
    String actor = 'manager',
  }) => writer.returnLine(
    requestId: key,
    actor: actor,
    date: '2026-10-28',
    saleId: 'sale:sale',
    lineNumber: 0,
    quantityBase: qty,
    bucket: bucket,
    reason: 'Synthetic original-linked return',
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('c','customer','Synthetic customer'),('s','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO products VALUES ('p','Synthetic item','pc')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('wallet','Shop wallet','wallet',1)",
    );
    final source = await writer.savePurchase(
      requestId: 'source',
      actor: 'manager',
      date: '2026-10-28',
      supplierId: 's',
      productId: 'p',
      quantityBase: 3,
      totalCostPaisa: 100,
    );
    await writer.accept(
      requestId: 'receipt',
      actor: 'manager',
      date: '2026-10-28',
      sourceId: source,
      quantityBase: 3,
    );
    await writer.sell(
      requestId: 'sale',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'c',
      items: [const SaleItem('p', 3, 'pc', 100)],
      paidPaisa: 240,
      accountId: 'wallet',
      confirmed: true,
    );
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(
      (await db.customSelect('PRAGMA user_version').getSingle())
          .data
          .values
          .single,
      3,
    );
    equal(await n('SELECT total_paisa FROM sales', 'total_paisa'), 300);
    equal(await n('SELECT cogs_paisa FROM sales', 'cogs_paisa'), 100);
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
      await rejects(() => returned());
      equal(await n('SELECT count(*) n FROM sale_returns', 'n'), 0);
      equal(await n('SELECT count(*) n FROM refund_obligations', 'n'), 0);
      equal(
        await n('SELECT value_paisa FROM stock_balances', 'value_paisa'),
        0,
      );
      equal(
        await n(
          "SELECT balance_paisa FROM party_balances WHERE party_id='c'",
          'balance_paisa',
        ),
        60,
      );
    }
    writer = PositiveStockWriter(db, authority);
    await rejects(() => returned(actor: 'cashier'));
    await rejects(() => returned(qty: 4));
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        if (at == WriteBoundary.afterCommit) throw StateError('Lost response');
      },
    );
    await rejects(() => returned());
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await returned(), 'sale_return:return');
    equal(
      await n(
        "SELECT balance_paisa FROM party_balances WHERE party_id='c'",
        'balance_paisa',
      ),
      0,
    );
    equal(
      await n('SELECT remaining_paisa FROM refund_balances', 'remaining_paisa'),
      40,
    );
    equal(await n('SELECT cogs_paisa FROM sale_returns', 'cogs_paisa'), 33);
    equal(await n('SELECT count(*) n FROM money_events', 'n'), 1);
    await writer.sell(
      requestId: 'later-bill',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'c',
      items: [const SaleItem('p', 1, 'pc', 100)],
    );
    equal(
      await n('SELECT remaining_paisa FROM refund_balances', 'remaining_paisa'),
      40,
    ); // no advance use
    await returned(key: 'second', bucket: 'quarantine');
    equal(
      await n(
        "SELECT value_paisa FROM stock_balances WHERE bucket='quarantine'",
        'value_paisa',
      ),
      34,
    );
    await returned(key: 'third');
    equal(
      await n(
        "SELECT sum(cogs_paisa) n FROM sale_returns WHERE sale_id='sale:sale'",
        'n',
      ),
      100,
    );
    await rejects(() => returned(key: 'over'));
    await db.customStatement(
      "UPDATE money_accounts SET receive_enabled=0 WHERE id='wallet'",
    );
    Future<String> refund({String key = 'refund', int amount = 40}) =>
        writer.refund(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          obligationId: 'sale_return:return',
          amountPaisa: amount,
          accountId: 'wallet',
          confirmed: true,
        );
    for (final boundary in [
      WriteBoundary.document,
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
      await rejects(() => refund());
      equal(
        await n(
          "SELECT remaining_paisa FROM refund_balances WHERE document_id='sale_return:return'",
          'remaining_paisa',
        ),
        40,
      );
    }
    writer = PositiveStockWriter(db, authority);
    final simultaneous = await Future.wait(List.generate(8, (_) => refund()));
    equal(simultaneous.toSet().length, 1);
    await rejects(() => refund(key: 'double'));
    await rejects(() => refund(amount: 39));
    equal(
      await n(
        "SELECT remaining_paisa FROM refund_balances WHERE document_id='sale_return:return'",
        'remaining_paisa',
      ),
      0,
    );
    equal(
      await n(
        "SELECT balance_paisa FROM expected_money WHERE account_id='wallet'",
        'balance_paisa',
      ),
      200,
    );
    final preserved = <String, String>{};
    for (final table in [
      'refund_obligations',
      'refund_payments',
      'sale_returns',
      'party_entries',
    ]) {
      preserved[table] = jsonEncode(
        (await db.customSelect('SELECT * FROM $table ORDER BY 1').get())
            .map((row) => row.data)
            .toList(),
      );
    }
    await db.close();
    db = open(enableCash: true);
    writer = PositiveStockWriter(db, authority);
    for (final table in preserved.keys) {
      equal(
        jsonEncode(
          (await db.customSelect('SELECT * FROM $table ORDER BY 1').get())
              .map((row) => row.data)
              .toList(),
        ),
        preserved[table],
      );
    }
    equal(
      (await db.customSelect('PRAGMA foreign_key_check').get()).isEmpty,
      true,
    );
    for (final sql in [
      "UPDATE sale_returns SET credit_paisa=1",
      "DELETE FROM refund_obligations",
      "UPDATE refund_payments SET amount_paisa=1",
    ]) {
      await rejects(() => db.customStatement(sql));
    }
    await rejects(
      () => db.customStatement(
        "INSERT INTO sale_returns VALUES ('sale:sale','sale:sale',0,1,'saleable',100,33,0,'overreturn')",
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO refund_payments VALUES ('sale:sale','sale_return:return','sale:sale:payment',1,'wallet')",
      ),
    );
    for (final view in [
      'stock_reconciliation',
      'return_reconciliation',
      'refund_reconciliation',
    ]) {
      equal(await n('SELECT count(*) n FROM $view', 'n'), 0);
    }
    stdout.writeln(
      'PASS $checks return/refund Drift assertions; original allocations, dues-first, quarantine, retry, rollback and duplicate refund',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
