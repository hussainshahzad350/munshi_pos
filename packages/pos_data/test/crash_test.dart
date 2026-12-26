import 'dart:io';
import 'package:pos_data/database.dart';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/positive_stock.dart';

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_crash_');
  final schema = File('sql/001_foundation.sql').readAsStringSync();
  final migration = File('sql/002_positive_stock.sql').readAsStringSync();
  var checked = 0;
  try {
    // A separate package owns the child's DLL; Windows locks loaded native files.
    final worker = Directory('${dir.path}/worker')..createSync();
    for (final folder in ['lib', 'sql', 'test']) {
      Directory('${worker.path}/$folder').createSync();
    }
    for (final source in Directory('lib').listSync().whereType<File>()) {
      source.copySync('${worker.path}/lib/${source.uri.pathSegments.last}');
    }
    File(
      'test/crash_worker.dart',
    ).copySync('${worker.path}/test/crash_worker.dart');
    File(
      'sql/001_foundation.sql',
    ).copySync('${worker.path}/sql/001_foundation.sql');
    File('pubspec.lock').copySync('${worker.path}/pubspec.lock');
    File(
      'sql/002_positive_stock.sql',
    ).copySync('${worker.path}/sql/002_positive_stock.sql');
    final core = Directory('../pos_core').absolute.path.replaceAll('\\', '/');
    File('${worker.path}/pubspec.yaml').writeAsStringSync(
      File('pubspec.yaml').readAsStringSync().replaceFirst('../pos_core', core),
    );
    final resolve = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: worker.path);
    if (resolve.exitCode != 0)
      throw StateError(
        'Worker dependencies: ${resolve.stdout} ${resolve.stderr}',
      );
    for (final mode in ['opening', 'receipt', 'sale']) {
      for (final boundary in [
        'document',
        if (mode != 'opening') 'stock',
        'ledger',
        if (mode == 'sale') 'money',
        'audit',
        'request',
        'beforeCommit',
        'afterCommit',
      ]) {
        final file = File('${dir.path}/$mode-$boundary.sqlite');
        var db = MunshiDatabase(
          file,
          schema,
          positiveStockMigration: mode == 'opening' ? null : migration,
        );
        await db.customStatement(
          "INSERT INTO parties VALUES ('c','customer','Synthetic customer')",
        );
        if (mode != 'opening') {
          await db.customStatement(
            "INSERT INTO parties VALUES ('s','supplier','Synthetic supplier')",
          );
          await db.customStatement(
            "INSERT INTO products VALUES ('rice','Synthetic rice','g')",
          );
          await db.customStatement(
            "INSERT INTO money_accounts VALUES ('wallet','Shop wallet','wallet',1)",
          );
          final stock = PositiveStockWriter(db, (_, _, _) async {});
          final source = await stock.savePurchase(
            requestId: 'source',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            supplierId: 's',
            productId: 'rice',
            quantityBase: 10000,
            totalCostPaisa: 250000,
          );
          if (mode == 'sale')
            await stock.accept(
              requestId: 'accepted',
              actor: 'synthetic-manager',
              date: '2026-10-28',
              sourceId: source,
              quantityBase: 10000,
            );
        }
        await db.close();
        final result = await Process.run(Platform.resolvedExecutable, [
          'run',
          'test/crash_worker.dart',
          file.path,
          boundary,
          mode,
        ], workingDirectory: worker.path);
        if (result.exitCode != 70)
          throw StateError(
            'Crash worker $boundary: ${result.exitCode} ${result.stdout} ${result.stderr}',
          );
        db = MunshiDatabase(
          file,
          schema,
          positiveStockMigration: mode == 'opening' ? null : migration,
        );
        try {
          final writer = CustomerOpeningWriter(db, (_, _, _) async {});
          final recovered = await writer.recover('crash');
          if ((recovered != null) != (boundary == 'afterCommit'))
            throw StateError('Wrong recovery at $boundary');
          final stock = PositiveStockWriter(db, (_, _, _) async {});
          final id = mode == 'receipt'
              ? await stock.accept(
                  requestId: 'crash',
                  actor: 'synthetic-manager',
                  date: '2026-10-28',
                  sourceId: 'purchase_source:source',
                  quantityBase: 10000,
                )
              : mode == 'sale'
              ? await stock.sell(
                  requestId: 'crash',
                  actor: 'synthetic-manager',
                  date: '2026-10-28',
                  customerId: 'c',
                  items: [const SaleItem('rice', 3000, 'kg', 30000)],
                  paidPaisa: 50000,
                  accountId: 'wallet',
                  confirmed: true,
                )
              : await writer.post(
                  requestId: 'crash',
                  actorId: 'synthetic-manager',
                  customerId: 'c',
                  amountPaisa: 200000,
                  effectiveDate: '2026-10-28',
                  note: 'Synthetic crash test',
                );
          final expectedId = mode == 'receipt'
              ? 'accepted_receipt:crash'
              : mode == 'sale'
              ? 'sale:crash'
              : 'opening:crash';
          if (id != expectedId) throw StateError('Wrong retry result');
          for (final table in [
            'documents',
            'party_entries',
            'requests',
            'audit_events',
          ]) {
            final count =
                (await db
                        .customSelect('SELECT count(*) n FROM $table')
                        .getSingle())
                    .read<int>('n');
            final expected = mode == 'opening'
                ? 1
                : mode == 'receipt'
                ? (table == 'party_entries' ? 1 : 2)
                : 3;
            if (count != expected)
              throw StateError('Duplicate/partial $table at $boundary');
          }
          if (mode != 'opening') {
            final quantity =
                (await db
                        .customSelect(
                          'SELECT quantity_base FROM stock_balances',
                        )
                        .getSingle())
                    .read<int>('quantity_base');
            if (quantity != (mode == 'receipt' ? 10000 : 7000))
              throw StateError('Wrong recovered stock');
            if ((await db
                    .customSelect('SELECT * FROM stock_reconciliation')
                    .get())
                .isNotEmpty)
              throw StateError('Recovered stock mismatch');
            final money =
                (await db
                        .customSelect('SELECT count(*) n FROM money_events')
                        .getSingle())
                    .read<int>('n');
            if (money != (mode == 'sale' ? 1 : 0))
              throw StateError('Duplicate/missing actual money');
          }
          if ((await db.customSelect('PRAGMA integrity_check').getSingle())
                  .data
                  .values
                  .single !=
              'ok')
            throw StateError('Integrity');
          checked++;
        } finally {
          await db.close();
        }
      }
      stdout.writeln('Completed process-crash/retry checks for $mode');
    }
    stdout.writeln(
      'PASS $checked actual child-process termination/reopen/retry boundaries; opening, accepted receipt and sale/payment',
    );
  } finally {
    dir.deleteSync(recursive: true);
  }
}
