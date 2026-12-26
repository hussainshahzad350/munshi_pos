import 'dart:convert';
import 'dart:io';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

Future<String> post(PositiveStockWriter w) => w.equalExchange(
  requestId: 'crash',
  actor: 'synthetic-manager',
  date: '2026-10-29',
  saleId: 'sale:original',
  lineNumber: 0,
  quantityBase: 1,
  bucket: 'saleable',
  reason: 'Synthetic crash exchange',
  replacement: [const SaleItem('b', 1, 'pc', 10000)],
);

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_exchange_crash_');
  final schemas = [
    for (final name in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
      '005_equal_exchange.sql',
    ])
      File('sql/$name').readAsStringSync(),
  ];
  MunshiDatabase open(File file) => MunshiDatabase(
    file,
    schemas[0],
    positiveStockMigration: schemas[1],
    returnsMigration: schemas[2],
    cashMigration: schemas[3],
    exchangeMigration: schemas[4],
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
    // Separate native-hook output avoids Windows loaded sqlite3.dll replacement.
    final worker = Directory('${dir.path}/worker')..createSync();
    for (final folder in ['lib', 'sql', 'test']) {
      Directory('${worker.path}/$folder').createSync();
    }
    for (final folder in ['lib', 'sql']) {
      for (final source in Directory(folder).listSync().whereType<File>()) {
        source.copySync(
          '${worker.path}/$folder/${source.uri.pathSegments.last}',
        );
      }
    }
    File(
      'test/crash_worker.dart',
    ).copySync('${worker.path}/test/crash_worker.dart');
    File('pubspec.lock').copySync('${worker.path}/pubspec.lock');
    File('${worker.path}/pubspec.yaml').writeAsStringSync(
      File('pubspec.yaml').readAsStringSync().replaceFirst(
        '../pos_core',
        Directory('../pos_core').absolute.path.replaceAll('\\', '/'),
      ),
    );
    final resolved = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: worker.path);
    if (resolved.exitCode != 0) throw StateError('${resolved.stderr}');
    // Each repeated boundary is tested, including both released child savepoints.
    for (final entry in {
      'document': 3,
      'stock': 2,
      'ledger': 3,
      'audit': 3,
      'request': 3,
      'beforeCommit': 3,
      'afterCommit': 1,
    }.entries) {
      for (var occurrence = 1; occurrence <= entry.value; occurrence++) {
        final file = File('${dir.path}/${entry.key}-$occurrence.sqlite');
        var db = open(file);
        try {
          await db.customStatement(
            "INSERT INTO parties VALUES ('c','customer','Synthetic customer')",
          );
          await db.customStatement(
            "INSERT INTO products VALUES ('a','Original','pc'),('b','Replacement','pc')",
          );
          await db.customStatement(
            "INSERT INTO money_accounts VALUES ('bank','Synthetic bank','bank',1)",
          );
          final w = PositiveStockWriter(db, (_, _, _) async {});
          for (final product in ['a', 'b']) {
            await w.openingStock(
              requestId: 'opening-$product',
              actor: 'synthetic-manager',
              date: '2026-10-28',
              productId: product,
              quantityBase: 4,
              valuePaisa: product == 'a' ? 24000 : 32000,
            );
          }
          await w.sell(
            requestId: 'original',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            customerId: 'c',
            items: [const SaleItem('a', 3, 'pc', 10000)],
            paidPaisa: 30000,
            accountId: 'bank',
            confirmed: true,
          );
          final before = await snapshot(db);
          await db.close();
          final crashed = await Process.run(Platform.resolvedExecutable, [
            'run',
            'test/crash_worker.dart',
            file.path,
            entry.key,
            'exchange',
            '$occurrence',
          ], workingDirectory: worker.path);
          if (crashed.exitCode != 70)
            throw StateError(
              'Crash ${entry.key}/$occurrence: ${crashed.exitCode} ${crashed.stdout} ${crashed.stderr}',
            );
          db = open(file);
          if (entry.key != 'afterCommit' && await snapshot(db) != before)
            throw StateError('Partial child-savepoint effects survived');
          final recovered = await db
              .customSelect("SELECT * FROM requests WHERE id='crash'")
              .get();
          if (recovered.isNotEmpty != (entry.key == 'afterCommit'))
            throw StateError('Commit visibility');
          final retry = PositiveStockWriter(db, (_, _, _) async {});
          final id = await post(retry);
          final committed = await snapshot(db);
          if (await post(retry) != id || await snapshot(db) != committed)
            throw StateError('Duplicate effect');
          Future<int> n(String query) async =>
              (await db.customSelect(query).getSingle()).read<int>('n');
          if (await n('SELECT count(*) n FROM equal_exchanges') != 1 ||
              await n(
                    "SELECT balance_paisa n FROM party_balances WHERE party_id='c'",
                  ) !=
                  0 ||
              await n('SELECT sum(amount_paisa) n FROM money_events') !=
                  30000 ||
              await n('SELECT net_cogs_paisa n FROM recorded_earnings') !=
                  20000 ||
              await n('SELECT count(*) n FROM refund_obligations') != 0)
            throw StateError('Wrong exchange effects');
          for (final view in [
            'exchange_reconciliation',
            'sale_reconciliation',
            'return_reconciliation',
            'stock_reconciliation',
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
    print('PASS: $cases actual exchange process-crash/reopen/retry cases.');
  } finally {
    dir.deleteSync(recursive: true);
  }
}
