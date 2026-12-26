import 'dart:convert';
import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_core/settlement.dart';
import 'package:pos_data/customer_opening.dart';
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
  final dir = Directory.current.createTempSync('synthetic_waiver_');
  final sql = [
    for (final name in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
      '005_equal_exchange.sql',
      '006_collection_corrections.sql',
      '007_customer_waivers.sql',
    ])
      File('sql/$name').readAsStringSync(),
  ];
  MunshiDatabase open({bool v7 = true}) => MunshiDatabase(
    File('${dir.path}/shop.sqlite'),
    sql[0],
    positiveStockMigration: sql[1],
    returnsMigration: sql[2],
    cashMigration: sql[3],
    exchangeMigration: sql[4],
    correctionMigration: sql[5],
    waiverMigration: v7 ? sql[6] : null,
  );
  var db = open(v7: false);
  final approvals = <String>[];
  Future<void> authority(String actor, String action, String payload) async {
    if (actor != 'manager') throw StateError('Manager required');
    if (action == 'customer_waiver') approvals.add(payload);
  }

  var writer = PositiveStockWriter(db, authority);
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

  Future<int> n(String query) async =>
      (await db.customSelect(query).getSingle()).data.values.single as int;
  Future<String> waive({
    String key = 'waive',
    String actor = 'manager',
    String customer = 'a',
    int amount = 50000,
    String reason = 'Synthetic reviewed waiver',
  }) => writer.waiveCustomerDues(
    requestId: key,
    actor: actor,
    date: '2026-10-29',
    customerId: customer,
    amountPaisa: amount,
    reason: reason,
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('a','customer','Synthetic A'),('b','customer','Synthetic B'),('s','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
    );
    await CustomerOpeningWriter(db, (_, _, _) async {}).post(
      requestId: 'opening',
      actorId: 'manager',
      customerId: 'a',
      amountPaisa: 500000,
      effectiveDate: '2026-10-28',
      note: 'Synthetic opening',
    );
    await writer.openShift(
      requestId: 'shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 0,
    );
    await writer.collect(
      requestId: 'receipt',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'a',
      accountId: 'cash',
      tenderPaisa: 450000,
      shiftId: 'shift_open:shift',
    );
    await writer.closeShift(
      requestId: 'close',
      actor: 'manager',
      date: '2026-10-28',
      shiftId: 'shift_open:shift',
      countedPaisa: 450000,
      reason: 'Synthetic closing',
    );
    final legacy = jsonDecode(await snapshot()) as List;
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await n('PRAGMA user_version'), 7);
    for (final t in legacy) {
      equal(
        jsonEncode(
          (await db
                  .customSelect('SELECT * FROM "${t[0]}" ORDER BY rowid')
                  .get())
              .map((r) => r.data)
              .toList(),
        ),
        jsonEncode(t[1]),
      );
    }
    final before = await snapshot();
    await rejects(() => waive(actor: 'cashier'));
    await rejects(() => waive(customer: 'b'));
    await rejects(() => waive(customer: 's'));
    await rejects(() => waive(customer: 'missing'));
    await rejects(() => waive(amount: 50001));
    await rejects(() => waive(amount: 0));
    await rejects(() => waive(amount: -1));
    await rejects(() => waive(reason: ' '));
    equal(await snapshot(), before);
    equal(
      await n(
        "SELECT balance_paisa n FROM expected_money WHERE account_id='cash'",
      ),
      450000,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='a'"),
      50000,
    );
    // A paid receipt remains real even when the separate waiver is denied.
    equal(await n('SELECT count(*) n FROM money_events'), 1);
    final occurrences = <WriteBoundary, int>{};
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        occurrences[at] = (occurrences[at] ?? 0) + 1;
        if (at == WriteBoundary.beforeCommit)
          throw StateError('Discover rollback');
      },
    );
    await rejects(() => waive());
    equal(await snapshot(), before);
    for (final entry in occurrences.entries) {
      for (var target = 1; target <= entry.value; target++) {
        var hits = 0;
        writer = PositiveStockWriter(
          db,
          authority,
          fault: (at) {
            if (at == entry.key && ++hits == target)
              throw StateError('Injected');
          },
        );
        await rejects(() => waive());
        equal(hits, target);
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
    await rejects(() => waive());
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await waive(), 'customer_waiver:waive');
    equal(
      (await Future.wait([for (var i = 0; i < 8; i++) waive()])).toSet().length,
      1,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='a'"),
      0,
    );
    equal(await n('SELECT sum(amount_paisa) n FROM money_events'), 450000);
    equal(await n('SELECT count(*) n FROM money_events'), 1);
    equal(await n('SELECT amount_paisa n FROM customer_waivers'), 50000);
    equal(await n('SELECT count(*) n FROM customer_waivers'), 1);
    equal(await n('SELECT count(*) n FROM refund_obligations'), 0);
    equal(await n('SELECT expected_paisa n FROM shift_closes'), 450000);
    equal(await n('SELECT counted_paisa n FROM shift_closes'), 450000);
    final e =
        (await db.customSelect('SELECT * FROM recorded_earnings').getSingle())
            .data;
    equal(e['waiver_loss_paisa'], 50000);
    equal(
      recordedOperatingResult(
        netSales: e['net_sales_paisa'] as int,
        netCogs: e['net_cogs_paisa'] as int,
        stockLoss: e['stock_loss_paisa'] as int,
        paidExpenses: e['paid_expense_paisa'] as int,
        waivers: e['waiver_loss_paisa'] as int,
        cashVariance: e['cash_variance_paisa'] as int,
        settlementLoss: 0,
      ),
      -50000,
    );
    equal(
      (jsonDecode(approvals.last) as List).join('|'),
      'customer_waiver|manager|2026-10-29|a|50000|Synthetic reviewed waiver',
    );
    final posted = await snapshot();
    await rejects(() => waive(key: 'different-request-same-dues'));
    await rejects(() => waive(amount: 1)); // Same request/different payload.
    await rejects(
      () => db.customStatement('UPDATE customer_waivers SET amount_paisa=1'),
    );
    await rejects(() => db.customStatement('DELETE FROM customer_waivers'));
    await rejects(
      () => db.customStatement(
        "INSERT INTO party_entries VALUES ('extra','customer_waiver:waive','a','receipt',-1)",
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO money_events (id,document_id,role,account_id,amount_paisa) VALUES ('fake','customer_waiver:waive','fictional','cash',50000)",
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO refund_obligations VALUES ('customer_waiver:waive','a',1)",
      ),
    );
    equal(await snapshot(), posted);
    // Direct SQL cannot write off more than live dues, even with matching roles.
    await rejects(
      () => db.transaction<void>(() async {
        await db.customStatement(
          "INSERT INTO documents VALUES ('bad','bad','receipt','manager','2026-10-29','2026-10-29','Asia/Karachi','Synthetic direct',NULL)",
        );
        await db.customStatement(
          "INSERT INTO party_entries VALUES ('bad-entry','bad','a','waiver',-1)",
        );
        await db.customStatement(
          "INSERT INTO customer_waivers VALUES ('bad','a',1,'Synthetic direct','Synthetic A')",
        );
      }),
    );
    equal(await snapshot(), posted);
    await db.customStatement("UPDATE parties SET name='Renamed' WHERE id='a'");
    equal(
      (await db
              .customSelect('SELECT customer_name FROM customer_waivers')
              .getSingle())
          .read<String>('customer_name'),
      'Synthetic A',
    );
    equal(
      (await db.customSelect('SELECT * FROM waiver_reconciliation').get())
          .length,
      0,
    );
    equal(
      (await db.customSelect('SELECT * FROM collection_reconciliation').get())
          .length,
      0,
    );
    equal(
      (await db.customSelect('SELECT * FROM close_reconciliation').get())
          .length,
      0,
    );
    equal((await db.customSelect('PRAGMA foreign_key_check').get()).length, 0);
    equal(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
          .data
          .values
          .single,
      'ok',
    );
    print(
      'PASS: $checks waiver database assertions; ${occurrences.values.fold<int>(0, (a, b) => a + b)} injected write occurrences; AC-LG-10 actual money 450000, waiver 50000, dues 0.',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
