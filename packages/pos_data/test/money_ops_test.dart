import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/database.dart';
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
  final dir = Directory.current.createTempSync('synthetic_money_');
  final sql = [
    for (final name in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
    ])
      File('sql/$name').readAsStringSync(),
  ];
  final db = MunshiDatabase(
    File('${dir.path}/shop.sqlite'),
    sql[0],
    positiveStockMigration: sql[1],
    returnsMigration: sql[2],
    cashMigration: sql[3],
  );
  Future<void> authority(String actor, String action, String payload) async {
    if (actor != 'manager') throw StateError('Denied');
  }

  var writer = PositiveStockWriter(db, authority);
  Future<int> n(String query, String col) async =>
      (await db.customSelect(query).getSingle()).read<int>(col);
  Future<String> transfer({
    bool confirmed = true,
    String destination = 'cash',
  }) => writer.transfer(
    requestId: 'transfer',
    actor: 'manager',
    date: '2026-10-28',
    sourceId: 'bank',
    destinationId: destination,
    amountPaisa: 100000,
    feePaisa: 2000,
    confirmed: confirmed,
    reference: 'Synthetic transfer',
    destinationShiftId: destination == 'cash' ? 'shift_open:shift' : null,
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('s','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1),('bank','Bank - Shop','bank',1)",
    );
    await writer.accountOpening(
      requestId: 'bank-open',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'bank',
      amountPaisa: 600000,
    );
    await writer.accountOpening(
      requestId: 'cash-open',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      amountPaisa: 400000,
    );
    await writer.openShift(
      requestId: 'shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 400000,
    );
    await rejects(() => transfer(confirmed: false));
    await rejects(() => transfer(destination: 'bank'));
    for (var write = 1; write <= 3; write++) {
      var calls = 0;
      writer = PositiveStockWriter(
        db,
        authority,
        fault: (at) {
          if (at == WriteBoundary.money && ++calls == write)
            throw StateError('Injected money leg');
        },
      );
      await rejects(() => transfer());
      equal(await n('SELECT count(*) n FROM money_events', 'n'), 0);
      equal(await n('SELECT count(*) n FROM paid_expenses', 'n'), 0);
      equal(
        await n(
          "SELECT balance_paisa FROM expected_money WHERE account_id='bank'",
          'balance_paisa',
        ),
        600000,
      );
    }
    writer = PositiveStockWriter(db, authority);
    final requests = await Future.wait(List.generate(8, (_) => transfer()));
    equal(requests.toSet().length, 1);
    equal(
      await n(
        "SELECT balance_paisa FROM expected_money WHERE account_id='bank'",
        'balance_paisa',
      ),
      498000,
    );
    equal(
      await n(
        "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
        'balance_paisa',
      ),
      500000,
    );
    equal(
      await n('SELECT sum(balance_paisa) n FROM expected_money', 'n'),
      998000,
    );
    equal(await n('SELECT sum(amount_paisa) n FROM paid_expenses', 'n'), 2000);
    await rejects(
      () => writer.payExpense(
        requestId: 'invalid',
        actor: 'manager',
        date: '2026-10-28',
        accountId: 'bank',
        amountPaisa: 10000,
        category: 'Other',
        description: '',
      ),
    );
    equal(await n('SELECT sum(amount_paisa) n FROM paid_expenses', 'n'), 2000);
    await writer.payExpense(
      requestId: 'rent',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'bank',
      amountPaisa: 10000,
      category: 'Rent',
      description: 'Synthetic rent',
    );
    await writer.paySupplier(
      requestId: 'advance',
      actor: 'manager',
      date: '2026-10-28',
      supplierId: 's',
      accountId: 'bank',
      amountPaisa: 200000,
      reason: 'Synthetic advance',
    );
    await writer.ownerWithdrawal(
      requestId: 'drawing',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'bank',
      amountPaisa: 50000,
      reason: 'Synthetic owner drawing',
    );
    equal(
      await n(
        "SELECT balance_paisa FROM party_balances WHERE party_id='s'",
        'balance_paisa',
      ),
      -200000,
    );
    equal(
      await n(
        'SELECT paid_expense_paisa FROM recorded_earnings',
        'paid_expense_paisa',
      ),
      12000,
    );
    equal(
      await n(
        "SELECT balance_paisa FROM expected_money WHERE account_id='bank'",
        'balance_paisa',
      ),
      238000,
    );
    await rejects(
      () => writer.ownerWithdrawal(
        requestId: 'overdraw',
        actor: 'manager',
        date: '2026-10-28',
        accountId: 'bank',
        amountPaisa: 238001,
        reason: 'Invalid overdraft',
      ),
    );
    await db.customStatement(
      "UPDATE money_accounts SET name='Renamed bank' WHERE id='bank'",
    );
    equal(
      (await db
              .customSelect(
                "SELECT account_name FROM money_event_snapshots WHERE money_event_id='transfer:transfer:out'",
              )
              .getSingle())
          .read<String>('account_name'),
      'Bank - Shop',
    );
    equal(await n('SELECT count(*) n FROM operation_reconciliation', 'n'), 0);
    for (final table in [
      'paid_expenses',
      'money_operations',
      'transfers',
      'money_event_snapshots',
    ])
      await rejects(() => db.customStatement('DELETE FROM $table'));
    stdout.writeln(
      'PASS $checks money-operation Drift assertions; transfer fee conservation, per-leg rollback, advances, expense classification and snapshots',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
