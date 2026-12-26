import 'dart:io';
import 'package:pos_data/database.dart';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/positive_stock.dart';

Future<String> post(PositiveStockWriter writer, String mode) => switch (mode) {
  'shift' => writer.openShift(
    requestId: 'crash',
    actor: 'synthetic-manager',
    date: '2026-10-28',
    accountId: 'cash',
    countedPaisa: 500000,
  ),
  'collection' => writer.collect(
    requestId: 'crash',
    actor: 'synthetic-manager',
    date: '2026-10-28',
    customerId: 'c',
    accountId: 'cash',
    tenderPaisa: 600000,
    actualChangePaisa: 0,
    shiftId: 'shift_open:shift',
  ),
  _ => writer.closeShift(
    requestId: 'crash',
    actor: 'synthetic-manager',
    date: '2026-10-28',
    shiftId: 'shift_open:shift',
    countedPaisa: 999000,
    reason: 'Synthetic shortage',
  ),
};

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_cash_crash_');
  var cases = 0;
  final schemas = [
    for (final name in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
    ])
      File('sql/$name').readAsStringSync(),
  ];
  MunshiDatabase open(File file) => MunshiDatabase(
    file,
    schemas[0],
    positiveStockMigration: schemas[1],
    returnsMigration: schemas[2],
    cashMigration: schemas[3],
  );
  try {
    final worker = Directory('${dir.path}/worker')..createSync();
    for (final folder in ['lib', 'sql', 'test'])
      Directory('${worker.path}/$folder').createSync();
    for (final folder in ['lib', 'sql']) {
      for (final source in Directory(folder).listSync().whereType<File>())
        source.copySync(
          '${worker.path}/$folder/${source.uri.pathSegments.last}',
        );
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
    final resolution = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: worker.path);
    if (resolution.exitCode != 0)
      throw StateError('Worker dependencies: ${resolution.stderr}');
    for (final mode in ['shift', 'collection', 'close']) {
      for (final boundary in [
        'document',
        if (mode != 'shift') 'money',
        if (mode != 'shift') 'ledger',
        'audit',
        'request',
        'beforeCommit',
        'afterCommit',
      ]) {
        final file = File('${dir.path}/$mode-$boundary.sqlite');
        var db = open(file);
        await db.customStatement(
          "INSERT INTO parties VALUES ('c','customer','Synthetic cash customer')",
        );
        await db.customStatement(
          "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
        );
        await CustomerOpeningWriter(db, (_, _, _) async {}).post(
          requestId: 'dues',
          actorId: 'synthetic-manager',
          customerId: 'c',
          amountPaisa: 500000,
          effectiveDate: '2026-10-28',
          note: 'Synthetic',
        );
        var writer = PositiveStockWriter(db, (_, _, _) async {});
        await writer.accountOpening(
          requestId: 'opening',
          actor: 'synthetic-manager',
          date: '2026-10-28',
          accountId: 'cash',
          amountPaisa: 500000,
        );
        if (mode != 'shift')
          await writer.openShift(
            requestId: 'shift',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            accountId: 'cash',
            countedPaisa: 500000,
          );
        if (mode == 'close')
          await writer.collect(
            requestId: 'collection',
            actor: 'synthetic-manager',
            date: '2026-10-28',
            customerId: 'c',
            accountId: 'cash',
            tenderPaisa: 600000,
            actualChangePaisa: 100000,
            shiftId: 'shift_open:shift',
          );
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
            '$mode/$boundary worker: ${result.exitCode} ${result.stdout} ${result.stderr}',
          );
        db = open(file);
        try {
          final recovered = await db
              .customSelect("SELECT * FROM requests WHERE id='crash'")
              .get();
          if (recovered.isNotEmpty != (boundary == 'afterCommit'))
            throw StateError('Commit visibility');
          writer = PositiveStockWriter(db, (_, _, _) async {});
          final id = await post(writer, mode);
          if (await post(writer, mode) != id)
            throw StateError('Retry changed result');
          final balance =
              (await db
                      .customSelect(
                        "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
                      )
                      .getSingle())
                  .read<int>('balance_paisa');
          if (balance !=
              (mode == 'shift'
                  ? 500000
                  : mode == 'collection'
                  ? 1100000
                  : 999000))
            throw StateError('Cash balance');
          final dues =
              (await db
                      .customSelect(
                        "SELECT balance_paisa FROM party_balances WHERE party_id='c'",
                      )
                      .getSingle())
                  .read<int>('balance_paisa');
          if (dues != (mode == 'shift' ? 500000 : 0)) throw StateError('Dues');
          final count =
              (await db
                      .customSelect('SELECT count(*) n FROM money_events')
                      .getSingle())
                  .read<int>('n');
          if (count !=
              (mode == 'shift'
                  ? 0
                  : mode == 'collection'
                  ? 1
                  : 2))
            throw StateError('Duplicate/missing money');
          if (mode == 'collection') {
            final residual =
                (await db
                        .customSelect(
                          'SELECT remaining_paisa FROM refund_balances',
                        )
                        .getSingle())
                    .read<int>('remaining_paisa');
            if (residual != 100000) throw StateError('Refund residual');
          }
          if (mode == 'close') {
            final difference =
                (await db
                        .customSelect(
                          'SELECT difference_paisa FROM shift_closes',
                        )
                        .getSingle())
                    .read<int>('difference_paisa');
            if (difference != -1000) throw StateError('Variance snapshot');
          }
          for (final view in [
            'collection_reconciliation',
            'close_reconciliation',
          ])
            if ((await db.customSelect('SELECT * FROM $view').get()).isNotEmpty)
              throw StateError('Reconciliation');
          if ((await db.customSelect('PRAGMA integrity_check').getSingle())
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
      stdout.writeln('Completed actual process-crash/retry checks for $mode');
    }
    stdout.writeln(
      'PASS $cases cash shift/collection/close actual process-crash boundaries',
    );
  } finally {
    dir.deleteSync(recursive: true);
  }
}
