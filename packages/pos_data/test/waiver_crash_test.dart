import 'dart:convert';
import 'dart:io';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';
import 'crash_support.dart';

Future<String> post(PositiveStockWriter w) => w.waiveCustomerDues(
  requestId: 'crash',
  actor: 'synthetic-manager',
  date: '2026-10-29',
  customerId: 'a',
  amountPaisa: 50000,
  reason: 'Synthetic crash waiver',
);

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_waiver_crash_');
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
  MunshiDatabase open(File file) => MunshiDatabase(
    file,
    sql[0],
    positiveStockMigration: sql[1],
    returnsMigration: sql[2],
    cashMigration: sql[3],
    exchangeMigration: sql[4],
    correctionMigration: sql[5],
    waiverMigration: sql[6],
  );
  Future<String> snapshot(MunshiDatabase db) async {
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

  var cases = 0;
  try {
    final worker = await prepareCrashWorker(dir);
    for (final entry in {
      'document': 1,
      'ledger': 2,
      'audit': 1,
      'request': 1,
      'beforeCommit': 1,
      'afterCommit': 1,
    }.entries) {
      for (var occurrence = 1; occurrence <= entry.value; occurrence++) {
        final file = File('${dir.path}/${entry.key}-$occurrence.sqlite');
        var db = open(file);
        try {
          await db.customStatement(
            "INSERT INTO parties VALUES ('a','customer','Synthetic A')",
          );
          await db.customStatement(
            "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
          );
          await CustomerOpeningWriter(db, (_, _, _) async {}).post(
            requestId: 'opening',
            actorId: 'synthetic-manager',
            customerId: 'a',
            amountPaisa: 500000,
            effectiveDate: '2026-10-28',
            note: 'Synthetic opening',
          );
          var w = PositiveStockWriter(db, (_, _, _) async {});
          await w.openShift(
            requestId: 'shift',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            accountId: 'cash',
            countedPaisa: 0,
          );
          await w.collect(
            requestId: 'receipt',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            customerId: 'a',
            accountId: 'cash',
            tenderPaisa: 450000,
            shiftId: 'shift_open:shift',
          );
          await w.closeShift(
            requestId: 'close',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            shiftId: 'shift_open:shift',
            countedPaisa: 450000,
            reason: 'Synthetic closing',
          );
          final before = await snapshot(db);
          await db.close();
          final result = await Process.run(Platform.resolvedExecutable, [
            'run',
            'test/crash_worker.dart',
            file.path,
            entry.key,
            'waiver',
            '$occurrence',
          ], workingDirectory: worker.path);
          if (result.exitCode != 70)
            throw StateError(
              'Crash ${entry.key}/$occurrence: ${result.exitCode} ${result.stdout} ${result.stderr}',
            );
          db = open(file);
          if (entry.key != 'afterCommit' && await snapshot(db) != before)
            throw StateError('Partial waiver survived');
          final recovered = await db
              .customSelect("SELECT * FROM requests WHERE id='crash'")
              .get();
          if (recovered.isNotEmpty != (entry.key == 'afterCommit'))
            throw StateError('Commit visibility');
          w = PositiveStockWriter(db, (_, _, _) async {});
          final id = await post(w);
          final committed = await snapshot(db);
          if (await post(w) != id || await snapshot(db) != committed)
            throw StateError('Duplicate effect');
          Future<int> n(String q) async =>
              (await db.customSelect(q).getSingle()).read<int>('n');
          if (await n('SELECT count(*) n FROM customer_waivers') != 1 ||
              await n(
                    "SELECT balance_paisa n FROM party_balances WHERE party_id='a'",
                  ) !=
                  0 ||
              await n('SELECT count(*) n FROM money_events') != 1 ||
              await n('SELECT sum(amount_paisa) n FROM money_events') !=
                  450000 ||
              await n('SELECT expected_paisa n FROM shift_closes') != 450000 ||
              await n('SELECT waiver_loss_paisa n FROM recorded_earnings') !=
                  50000 ||
              await n('SELECT count(*) n FROM refund_obligations') != 0)
            throw StateError('Wrong waiver effects');
          for (final view in [
            'waiver_reconciliation',
            'collection_reconciliation',
            'close_reconciliation',
          ]) {
            if ((await db.customSelect('SELECT * FROM $view').get()).isNotEmpty)
              throw StateError(view);
          }
          if ((await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA integrity_check').getSingle())
                      .data
                      .values
                      .single !=
                  'ok')
            throw StateError('Integrity');
          cases++;
        } finally {
          await db.close();
        }
      }
    }
    print(
      'PASS: $cases actual noncash-waiver process-crash/reopen/retry cases.',
    );
  } finally {
    dir.deleteSync(recursive: true);
  }
}
