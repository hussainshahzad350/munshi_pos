import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/positive_stock.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f) async {
  bool failed = false;
  try {
    await f();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_cash_');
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
    if (actor != 'manager' &&
        !(actor == 'cashier' && action == 'customer_collection'))
      throw StateError('Authority denied');
  }

  var writer = PositiveStockWriter(db, authority);
  Future<int> n(String query, String col) async =>
      (await db.customSelect(query).getSingle()).read<int>(col);
  Future<int> balance(String account) => n(
    "SELECT balance_paisa FROM expected_money WHERE account_id='$account'",
    'balance_paisa',
  );
  Future<int> dues(String customer) => n(
    "SELECT balance_paisa FROM party_balances WHERE party_id='$customer'",
    'balance_paisa',
  );
  Future<String> collect({
    String key = 'cash',
    String customer = 'c',
    String account = 'cash',
    int tender = 600000,
    int change = 100000,
    String? shift = 'shift_open:shift',
    bool confirmed = false,
  }) => writer.collect(
    requestId: key,
    actor: 'cashier',
    date: '2026-10-28',
    customerId: customer,
    accountId: account,
    tenderPaisa: tender,
    actualChangePaisa: change,
    shiftId: shift,
    confirmed: confirmed,
    reference: 'Synthetic',
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('c','customer','Synthetic cash customer'),('e','customer','Synthetic electronic customer')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1),('wallet','Shop wallet','wallet',1)",
    );
    final opening = CustomerOpeningWriter(db, (_, _, _) async {});
    for (final c in ['c', 'e']) {
      await opening.post(
        requestId: 'opening-$c',
        actorId: 'manager',
        customerId: c,
        amountPaisa: 500000,
        effectiveDate: '2026-10-28',
        note: 'Synthetic dues',
      );
    }
    await writer.accountOpening(
      requestId: 'cash-opening',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      amountPaisa: 500000,
    );
    await rejects(() => collect(shift: null));
    equal(await dues('c'), 500000);
    equal(await balance('cash'), 500000);
    final shift = await writer.openShift(
      requestId: 'shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 500000,
    );
    equal(shift, 'shift_open:shift');
    equal(await balance('cash'), 500000);
    await rejects(
      () => writer.openShift(
        requestId: 'second-shift',
        actor: 'manager',
        date: '2026-10-28',
        accountId: 'cash',
        countedPaisa: 500000,
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO money_events (id,document_id,role,account_id,amount_paisa) VALUES ('bypass','shift_open:shift','test','cash',1)",
      ),
    );
    for (final at in [
      WriteBoundary.document,
      WriteBoundary.money,
      WriteBoundary.ledger,
      WriteBoundary.audit,
      WriteBoundary.request,
      WriteBoundary.beforeCommit,
    ]) {
      writer = PositiveStockWriter(
        db,
        authority,
        fault: (boundary) {
          if (boundary == at) throw StateError('Injected');
        },
      );
      await rejects(() => collect());
      equal(await balance('cash'), 500000);
      equal(await dues('c'), 500000);
      equal(await n('SELECT count(*) n FROM customer_collections', 'n'), 0);
    }
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        if (at == WriteBoundary.afterCommit) throw StateError('Lost response');
      },
    );
    await rejects(() => collect());
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await collect(), 'customer_collection:cash');
    equal(await balance('cash'), 1000000);
    equal(await dues('c'), 0);
    equal(await n('SELECT count(*) n FROM money_events', 'n'), 1);
    equal(await n('SELECT count(*) n FROM refund_obligations', 'n'), 0);
    await rejects(() => collect(tender: 600001));
    await rejects(
      () => collect(
        key: 'electronic',
        customer: 'e',
        account: 'wallet',
        tender: 600000,
        change: 0,
        shift: null,
      ),
    );
    await collect(
      key: 'electronic',
      customer: 'e',
      account: 'wallet',
      tender: 600000,
      change: 0,
      shift: null,
      confirmed: true,
    );
    equal(await balance('wallet'), 600000);
    equal(await dues('e'), 0);
    equal(
      await n('SELECT remaining_paisa FROM refund_balances', 'remaining_paisa'),
      100000,
    );
    await writer.refund(
      requestId: 'excess-refund',
      actor: 'manager',
      date: '2026-10-28',
      obligationId: 'customer_collection:electronic',
      amountPaisa: 100000,
      accountId: 'wallet',
      confirmed: true,
    );
    equal(await balance('wallet'), 500000);
    equal(
      await n('SELECT remaining_paisa FROM refund_balances', 'remaining_paisa'),
      0,
    );
    await rejects(
      () => writer.refund(
        requestId: 'double',
        actor: 'manager',
        date: '2026-10-28',
        obligationId: 'customer_collection:electronic',
        amountPaisa: 1,
        accountId: 'wallet',
        confirmed: true,
      ),
    );
    // Retained excess without actual change is an obligation, never imaginary change.
    await collect(key: 'unreturned', tender: 100, change: 0);
    equal(await balance('cash'), 1000100);
    equal(
      await n(
        "SELECT remaining_paisa FROM refund_balances WHERE document_id='customer_collection:unreturned'",
        'remaining_paisa',
      ),
      100,
    );
    Future<String> close() => writer.closeShift(
      requestId: 'close',
      actor: 'manager',
      date: '2026-10-28',
      shiftId: shift,
      countedPaisa: 999100,
      reason: 'Synthetic shortage',
    );
    writer = PositiveStockWriter(db, (actor, action, payload) async {
      await authority(actor, action, payload);
      if (action == 'cash_variance')
        throw StateError('Variance authority denied');
    });
    await rejects(() => close());
    equal(await balance('cash'), 1000100);
    equal(await n('SELECT count(*) n FROM shift_closes', 'n'), 0);
    for (final at in [
      WriteBoundary.document,
      WriteBoundary.money,
      WriteBoundary.ledger,
      WriteBoundary.audit,
      WriteBoundary.request,
      WriteBoundary.beforeCommit,
    ]) {
      writer = PositiveStockWriter(
        db,
        authority,
        fault: (boundary) {
          if (boundary == at) throw StateError('Injected');
        },
      );
      await rejects(() => close());
      equal(await balance('cash'), 1000100);
      equal(await n('SELECT count(*) n FROM shift_closes', 'n'), 0);
    }
    writer = PositiveStockWriter(db, authority);
    final closes = await Future.wait(List.generate(8, (_) => close()));
    equal(closes.toSet().length, 1);
    equal(await balance('cash'), 999100);
    equal(
      await n('SELECT expected_paisa FROM shift_closes', 'expected_paisa'),
      1000100,
    );
    equal(
      await n('SELECT difference_paisa FROM shift_closes', 'difference_paisa'),
      -1000,
    );
    await rejects(() => collect(key: 'after-close', tender: 1, change: 0));
    await rejects(
      () => writer.closeShift(
        requestId: 'again',
        actor: 'manager',
        date: '2026-10-28',
        shiftId: shift,
        countedPaisa: 999100,
        reason: 'duplicate',
      ),
    );
    await writer.openShift(
      requestId: 'next-shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 999100,
    );
    equal(await balance('cash'), 999100);
    for (final query in [
      'UPDATE shifts SET opening_count_paisa=0',
      'DELETE FROM shift_closes',
      'UPDATE customer_collections SET retained_paisa=1',
    ]) {
      await rejects(() => db.customStatement(query));
    }
    equal(await n('SELECT count(*) n FROM collection_reconciliation', 'n'), 0);
    equal(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
          .data
          .values
          .single,
      'ok',
    );
    equal(
      (await db.customSelect('PRAGMA foreign_key_check').get()).isEmpty,
      true,
    );
    stdout.writeln(
      'PASS $checks cash/collection/close Drift assertions; actual change, excess refunds, shift attribution and carry-forward',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
