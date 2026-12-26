import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/supplier_opening.dart';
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
    'synthetic_recovery_supplier_opening_crash_',
  );
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/supplier_opening_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final point in SupplierOpeningBoundary.values) {
      final home = Directory('${root.path}/${point.name}');
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/supplier_opening_worker.dart',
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
          final service = SupplierOpenings(auth),
              pending = (await SupplierOpenings(auth).pending(token))!;
          equal(pending.saved, point == SupplierOpeningBoundary.afterCommit);
          equal(pending.command.amountPaisa, -200000);
          equal(pending.command.position, 'advance');
          equal(pending.command.magnitudePaisa, 200000);
          final approval = pending.saved
              ? null
              : await service.approve(token, '468135', pending.command);
          await service.post(token, pending.command, approval: approval);
          await service.post(token, pending.command);
          equal(
            (await db
                    .customSelect(
                      "SELECT * FROM party_entries WHERE role='opening'",
                    )
                    .get())
                .length,
            1,
          );
          equal(
            (await db.customSelect('SELECT * FROM stock_movements').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM requests').get()).length,
            1,
          );
          equal(
            (await db.customSelect('SELECT * FROM documents').get()).length,
            1,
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
              (await db
                      .customSelect(
                        "SELECT * FROM party_balances WHERE party_id='supplier'",
                      )
                      .get())
                  .single;
          equal(balance.read<int>('balance_paisa'), -200000);
          equal(
            (await db.customSelect('SELECT * FROM stock_balances').get())
                .length,
            0,
          );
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
            1,
          );
          await service.dismiss(token, pending.command, saved: true);
          equal(await service.pending(token), null);
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks supplier-opening crash assertions across ${SupplierOpeningBoundary.values.length} actual process exits, exact recovery and one opening/approval/ledger/request.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
