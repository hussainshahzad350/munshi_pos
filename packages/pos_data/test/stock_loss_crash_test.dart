import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/stock_loss.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';
import 'crash_support.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_stock_loss_crash_',
  );
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/stock_loss_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final point in StockLossBoundary.values) {
      final home = Directory('${root.path}/${point.name}');
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/stock_loss_worker.dart',
        home.absolute.path,
        point.name,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          'Worker ${point.name}: ${result.exitCode} / ${result.stdout} / ${result.stderr}',
        );
      checks++;
      final owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      try {
        await owner.start();
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime()),
              token = await auth.login('owner', '468135');
          final service = StockLosses(auth),
              pending = (await StockLosses(auth).pending(token))!;
          equal(pending.saved, point == StockLossBoundary.afterCommit);
          equal(pending.command.quantityBase, 500);
          equal(pending.command.unit, 'kg');
          equal(pending.command.valuePaisa, 12500);
          final approval = pending.saved
              ? null
              : await service.approve(token, '468135', pending.command);
          await service.post(token, pending.command, approval: approval);
          await service.post(token, pending.command);
          equal(
            (await db.customSelect('SELECT * FROM stock_losses').get()).length,
            1,
          );
          equal(
            (await db.customSelect('SELECT * FROM stock_movements').get())
                .length,
            2,
          );
          equal(
            (await db.customSelect('SELECT * FROM requests').get()).length,
            2,
          );
          equal(
            (await db.customSelect('SELECT * FROM documents').get()).length,
            2,
          );
          equal(
            (await db
                    .customSelect(
                      'SELECT * FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
                    )
                    .get())
                .length,
            1,
          );
          final balance =
              (await db.customSelect('SELECT * FROM stock_balances').get())
                  .single;
          equal(balance.read<int>('quantity_base'), 1500);
          equal(balance.read<int>('value_paisa'), 37500);
          equal(
            (await db.customSelect('SELECT * FROM stock_reconciliation').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM money_events').get()).length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM party_entries').get()).length,
            0,
          );
          equal(
            (await db
                    .customSelect(
                      'SELECT stock_loss_paisa FROM recorded_earnings',
                    )
                    .getSingle())
                .read<int>('stock_loss_paisa'),
            12500,
          );
          await service.dismiss(token, pending.command, saved: true);
          equal(await service.pending(token), null);
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks stock-loss crash assertions across ${StockLossBoundary.values.length} actual process exits, exact recovery and one loss/approval/request, separate seed opening and single earnings effect.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
