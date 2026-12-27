import 'dart:convert';
import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_core/settlement.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/positive_stock.dart';

int checks = 0;
void equal(Object? actual, Object? expected, String why) {
  checks++;
  if (actual != expected) throw StateError('$why: $actual != $expected');
}

Future<void> main() async {
  final fixture = jsonDecode(
    File(
      '../../Munshi_Codex_Handoff/fixtures/shop_day.json',
    ).readAsStringSync(),
  );
  final dir = Directory.current.createTempSync('synthetic_shop_day_');
  final file = File('${dir.path}/shop.sqlite');
  final sql = [
    for (final name in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
    ])
      File('sql/$name').readAsStringSync(),
  ];
  MunshiDatabase open() => MunshiDatabase(
    file,
    sql[0],
    positiveStockMigration: sql[1],
    returnsMigration: sql[2],
    cashMigration: sql[3],
  );
  var db = open();
  Future<void> authority(String actor, String action, String payload) async {
    if (actor != 'manager') throw StateError('Denied');
  }

  var writer = PositiveStockWriter(db, authority);
  Future<int> n(String query, String col) async =>
      (await db.customSelect(query).getSingle()).read<int>(col);
  Future<Map<String, int>> state() async => {
    'stock_qty_g': await n(
      "SELECT quantity_base FROM stock_balances WHERE bucket='saleable'",
      'quantity_base',
    ),
    'stock_value_paisa': await n(
      "SELECT value_paisa FROM stock_balances WHERE bucket='saleable'",
      'value_paisa',
    ),
    'cash_paisa': await n(
      "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
      'balance_paisa',
    ),
    'jazzcash_paisa': await n(
      "SELECT balance_paisa FROM expected_money WHERE account_id='wallet'",
      'balance_paisa',
    ),
    'customer_dues_paisa': await n(
      "SELECT balance_paisa FROM party_balances WHERE party_id='c'",
      'balance_paisa',
    ),
    'supplier_net_paisa': await n(
      "SELECT balance_paisa FROM party_balances WHERE party_id='s'",
      'balance_paisa',
    ),
  };
  Future<String> counts() async {
    final values = <int>[];
    for (final table in [
      'documents',
      'requests',
      'audit_events',
      'money_events',
      'stock_movements',
      'party_entries',
      'sales',
      'accepted_receipts',
      'stock_losses',
      'paid_expenses',
      'transfers',
      'shift_closes',
    ])
      values.add(await n('SELECT count(*) n FROM $table', 'n'));
    return jsonEncode(values);
  }

  Future<void> compare(Map<String, dynamic> expected, String why) async {
    final actual = await state();
    for (final key in expected.keys)
      equal(actual[key], expected[key], '$why/$key');
  }

  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('c','customer','Synthetic customer'),('s','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO products VALUES ('rice','Synthetic rice','g')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1),('wallet','JazzCash - Shop','wallet',1)",
    );
    final startingState = fixture['starting_state'] as Map<String, dynamic>;
    await writer.openingStock(
      requestId: 'opening-stock',
      actor: 'manager',
      date: '2026-10-28',
      productId: 'rice',
      quantityBase: startingState['stock_qty_g'] as int,
      valuePaisa: startingState['stock_value_paisa'] as int,
    );
    await writer.accountOpening(
      requestId: 'opening-cash',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      amountPaisa: startingState['cash_paisa'] as int,
    );
    await CustomerOpeningWriter(db, (_, _, _) async {}).post(
      requestId: 'opening-customer',
      actorId: 'manager',
      customerId: 'c',
      amountPaisa: startingState['customer_dues_paisa'] as int,
      effectiveDate: '2026-10-28',
      note: 'Synthetic cutover',
    );
    final shift = await writer.openShift(
      requestId: 'shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 500000,
    );
    final source = await writer.savePurchase(
      requestId: 'source',
      actor: 'manager',
      date: '2026-10-28',
      supplierId: 's',
      productId: 'rice',
      quantityBase: 20000,
      totalCostPaisa: 560000,
    );
    await compare(Map<String, dynamic>.from(startingState), 'Opening');
    for (final rawEvent in fixture['events'] as List<dynamic>) {
      final event = rawEvent as Map<String, dynamic>;
      final key = event['id'] as String, type = event['type'] as String;
      int v(String field) => event[field] as int;
      Future<String> post() => switch (type) {
        'supplier_payment' => writer.paySupplier(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          supplierId: 's',
          accountId: 'cash',
          amountPaisa: v('amount_paisa'),
          reason: 'Synthetic supplier advance',
          shiftId: shift,
        ),
        'receipt' => writer.accept(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          sourceId: source,
          quantityBase: v('qty_g'),
        ),
        'sale' => writer.sell(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          customerId: 'c',
          items: [SaleItem('rice', v('qty_g'), 'kg', 30000)],
          paidPaisa: v('cash_paid_paisa'),
          accountId: 'cash',
          cashTenderPaisa: v('cash_paid_paisa'),
          shiftId: shift,
        ),
        'customer_receipt' => writer.collect(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          customerId: 'c',
          accountId: 'wallet',
          tenderPaisa: v('amount_paisa'),
          confirmed: true,
        ),
        'sale_return' => writer.returnLine(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          saleId: 'sale:sale',
          lineNumber: 0,
          quantityBase: v('qty_g'),
          bucket: 'saleable',
          reason: 'Synthetic original-linked return',
        ),
        'stock_loss' => writer.loseStock(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          productId: 'rice',
          quantityBase: v('qty_g'),
          reason: 'spoiled',
        ),
        'expense' => writer.payExpense(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          accountId: 'cash',
          amountPaisa: v('amount_paisa'),
          category: 'Other',
          description: 'Synthetic paid expense',
          shiftId: shift,
        ),
        'owner_withdrawal' => writer.ownerWithdrawal(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          accountId: 'cash',
          amountPaisa: v('amount_paisa'),
          reason: 'Synthetic drawing',
          shiftId: shift,
        ),
        'transfer' => writer.transfer(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          sourceId: 'wallet',
          destinationId: 'cash',
          amountPaisa: v('amount_paisa'),
          confirmed: true,
          reference: 'Synthetic completed transfer',
          destinationShiftId: shift,
        ),
        'cash_count' => writer.closeShift(
          requestId: key,
          actor: 'manager',
          date: '2026-10-28',
          shiftId: shift,
          countedPaisa: v('counted_paisa'),
          reason: 'Synthetic approved shortage',
        ),
        _ => throw StateError('Unsupported fixture event'),
      };
      final before = await state(), beforeCounts = await counts();
      final boundaries = [
        WriteBoundary.document,
        WriteBoundary.audit,
        WriteBoundary.request,
        WriteBoundary.beforeCommit,
        if (['receipt', 'sale', 'sale_return', 'stock_loss'].contains(type))
          WriteBoundary.stock,
        if ([
          'supplier_payment',
          'receipt',
          'sale',
          'customer_receipt',
          'sale_return',
          'cash_count',
        ].contains(type))
          WriteBoundary.ledger,
        if ([
          'supplier_payment',
          'sale',
          'customer_receipt',
          'expense',
          'owner_withdrawal',
          'transfer',
          'cash_count',
        ].contains(type))
          WriteBoundary.money,
      ];
      for (final boundary in boundaries) {
        bool injected = false;
        writer = PositiveStockWriter(
          db,
          authority,
          fault: (at) {
            if (at == boundary) {
              injected = true;
              throw StateError('Injected');
            }
          },
        );
        bool failed = false;
        try {
          await post();
        } catch (_) {
          failed = true;
        }
        equal(injected, true, '$key hit $boundary');
        equal(failed, true, '$key rejects $boundary');
        await compare(before, '$key rollback $boundary');
        equal(await counts(), beforeCounts, '$key no partial rows');
      }
      writer = PositiveStockWriter(
        db,
        authority,
        fault: (at) {
          if (at == WriteBoundary.afterCommit)
            throw StateError('Lost response');
        },
      );
      bool lost = false;
      try {
        await post();
      } catch (_) {
        lost = true;
      }
      equal(lost, true, '$key lost response');
      await db.close();
      db = open();
      writer = PositiveStockWriter(db, authority);
      final id = await post();
      equal(await post(), id, '$key idempotent restart retry');
      await compare(Map<String, dynamic>.from(event['expected'] as Map), key);
      for (final view in [
        'stock_reconciliation',
        'sale_reconciliation',
        'receipt_reconciliation',
        'return_reconciliation',
        'collection_reconciliation',
        'close_reconciliation',
        'operation_reconciliation',
      ])
        equal(await n('SELECT count(*) n FROM $view', 'n'), 0, '$key/$view');
    }
    final earnings = (await db
        .customSelect('SELECT * FROM recorded_earnings')
        .getSingle());
    final expected = fixture['expected_result'];
    for (final field in [
      'net_sales_paisa',
      'net_cogs_paisa',
      'stock_loss_paisa',
      'paid_expense_paisa',
      'cash_variance_paisa',
    ])
      equal(earnings.read<int>(field), expected[field], field);
    equal(
      earnings.read<int>('net_sales_paisa') -
          earnings.read<int>('net_cogs_paisa'),
      expected['gross_profit_paisa'],
      'Gross profit',
    );
    equal(
      recordedOperatingResult(
        netSales: earnings.read<int>('net_sales_paisa'),
        netCogs: earnings.read<int>('net_cogs_paisa'),
        stockLoss: earnings.read<int>('stock_loss_paisa'),
        paidExpenses: earnings.read<int>('paid_expense_paisa'),
        waivers: 0,
        cashVariance: earnings.read<int>('cash_variance_paisa'),
        settlementLoss: 0,
      ),
      expected['operating_result_paisa'],
      'Recorded operating result',
    );
    equal(
      await n('SELECT sum(balance_paisa) n FROM expected_money', 'n'),
      expected['total_money_paisa'],
      'Total money',
    );
    await writer.openShift(
      requestId: 'next-shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 329000,
    );
    equal(
      await n(
        "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
        'balance_paisa',
      ),
      329000,
      'No second opening inflow',
    );
    equal(
      (await db.customSelect('PRAGMA foreign_key_check').get()).isEmpty,
      true,
      'Foreign keys',
    );
    equal(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
          .data
          .values
          .single,
      'ok',
      'Integrity',
    );
    stdout.writeln(
      'PASS $checks actual shop-day Drift assertions; all 11 database checkpoints, per-write rollback, lost-response/reopen/retry and recorded loss 31614 paisa',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
