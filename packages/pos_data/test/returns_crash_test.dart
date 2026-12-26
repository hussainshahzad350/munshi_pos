import 'dart:io';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

Future<String> post(PositiveStockWriter writer, String mode) => mode == 'return'
    ? writer.returnLine(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        saleId: 'sale:original',
        lineNumber: 0,
        quantityBase: 1000,
        bucket: 'saleable',
        reason: 'Synthetic crash return',
      )
    : writer.refund(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        obligationId: 'sale_return:original-return',
        amountPaisa: 10000,
        accountId: 'wallet',
        confirmed: true,
      );

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_return_crash_');
  var cases = 0;
  final schemas = [
    for (final file in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
    ])
      File('sql/$file').readAsStringSync(),
  ];
  MunshiDatabase open(File file) => MunshiDatabase(
    file,
    schemas[0],
    positiveStockMigration: schemas[1],
    returnsMigration: schemas[2],
  );
  try {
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
    if (resolved.exitCode != 0)
      throw StateError('Worker resolution: ${resolved.stderr}');
    for (final mode in ['return', 'refund']) {
      for (final boundary in [
        'document',
        if (mode == 'return') 'stock',
        if (mode == 'return') 'ledger',
        if (mode == 'refund') 'money',
        'audit',
        'request',
        'beforeCommit',
        'afterCommit',
      ]) {
        final file = File('${dir.path}/$mode-$boundary.sqlite');
        var db = open(file);
        await db.customStatement(
          "INSERT INTO parties VALUES ('c','customer','Synthetic customer'),('s','supplier','Synthetic supplier')",
        );
        await db.customStatement(
          "INSERT INTO products VALUES ('rice','Synthetic rice','g')",
        );
        await db.customStatement(
          "INSERT INTO money_accounts VALUES ('wallet','Shop wallet','wallet',1)",
        );
        var writer = PositiveStockWriter(db, (_, _, _) async {});
        final source = await writer.savePurchase(
          requestId: 'source',
          actor: 'synthetic-manager',
          date: '2026-10-28',
          supplierId: 's',
          productId: 'rice',
          quantityBase: 10000,
          totalCostPaisa: 250000,
        );
        await writer.accept(
          requestId: 'receipt',
          actor: 'synthetic-manager',
          date: '2026-10-28',
          sourceId: source,
          quantityBase: 10000,
        );
        await writer.sell(
          requestId: 'original',
          actor: 'synthetic-manager',
          date: '2026-10-28',
          customerId: 'c',
          items: [const SaleItem('rice', 3000, 'kg', 30000)],
          paidPaisa: 90000,
          accountId: 'wallet',
          confirmed: true,
        );
        if (mode == 'refund')
          await writer.returnLine(
            requestId: 'original-return',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            saleId: 'sale:original',
            lineNumber: 0,
            quantityBase: 1000,
            bucket: 'saleable',
            reason: 'Synthetic crash return',
          );
        final tables = [
          'documents',
          'requests',
          'audit_events',
          'party_entries',
          'stock_movements',
          'money_events',
          'sale_returns',
          'refund_obligations',
          'refund_payments',
        ];
        final before = <String, int>{};
        for (final table in tables) {
          before[table] =
              (await db
                      .customSelect('SELECT count(*) n FROM $table')
                      .getSingle())
                  .read<int>('n');
        }
        await db.close();
        final crash = await Process.run(Platform.resolvedExecutable, [
          'run',
          'test/crash_worker.dart',
          file.path,
          boundary,
          mode,
        ], workingDirectory: worker.path);
        if (crash.exitCode != 70)
          throw StateError(
            'Worker $mode/$boundary: ${crash.exitCode} ${crash.stdout} ${crash.stderr}',
          );
        db = open(file);
        try {
          final recovered = await db
              .customSelect("SELECT * FROM requests WHERE id='crash'")
              .get();
          if (recovered.isNotEmpty != (boundary == 'afterCommit'))
            throw StateError('Wrong commit visibility');
          writer = PositiveStockWriter(db, (_, _, _) async {});
          final id = await post(writer, mode);
          if (await post(writer, mode) != id)
            throw StateError('Retry changed result');
          final changed = mode == 'return'
              ? [
                  'party_entries',
                  'stock_movements',
                  'sale_returns',
                  'refund_obligations',
                ]
              : ['money_events', 'refund_payments'];
          for (final table in tables) {
            final count =
                (await db
                        .customSelect('SELECT count(*) n FROM $table')
                        .getSingle())
                    .read<int>('n');
            final expected =
                before[table]! +
                ([
                      'documents',
                      'requests',
                      'audit_events',
                      ...changed,
                    ].contains(table)
                    ? 1
                    : 0);
            if (count != expected)
              throw StateError(
                'Partial/duplicate $mode/$boundary/$table $count != $expected',
              );
          }
          for (final view in [
            'stock_reconciliation',
            'return_reconciliation',
            'refund_reconciliation',
          ]) {
            if ((await db.customSelect('SELECT * FROM $view').get()).isNotEmpty)
              throw StateError('Reconciliation $view');
          }
          final remaining =
              (await db
                      .customSelect(
                        'SELECT remaining_paisa FROM refund_balances',
                      )
                      .getSingle())
                  .read<int>('remaining_paisa');
          if (remaining != (mode == 'return' ? 30000 : 20000))
            throw StateError('Wrong refund residual');
          cases++;
        } finally {
          await db.close();
        }
      }
      stdout.writeln('Completed actual crash/reopen/retry checks for $mode');
    }
    stdout.writeln('PASS $cases actual return/refund process-crash boundaries');
  } finally {
    dir.deleteSync(recursive: true);
  }
}
