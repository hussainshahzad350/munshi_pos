import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/saved_prices.dart';
import 'price_fixture.dart';
import 'recovery_fixture.dart';
import 'crash_support.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_saved_price_crash_',
  );
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/saved_price_worker.dart',
      extraFiles: [
        'test/price_fixture.dart',
        'test/catalogue_fixture.dart',
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final point in PriceBoundary.values) {
      final home = Directory('${root.path}/${point.name}');
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/saved_price_worker.dart',
        home.absolute.path,
        point.name,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          'Worker ${point.name}: ${result.exitCode}\n${result.stdout}\n${result.stderr}',
        );
      checks++;
      final owner = ApplicationDatabase(
        home,
        priceSql(),
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      try {
        await owner.start();
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime()),
              token = await Authentication(db, AuthRuntime()).needsSetup();
          equal(token, false);
          final session = await auth.login('owner', '468135'),
              prices = SavedPrices(auth);
          final review = (await prices.pending(session))!;
          equal(review.saved, point == PriceBoundary.afterCommit);
          equal(
            (await prices.history(session, 'rice')).length,
            point == PriceBoundary.afterCommit ? 1 : 0,
          );
          await prices.apply(session, review.command);
          await prices.apply(session, review.command);
          equal((await prices.history(session, 'rice')).length, 1);
          equal((await prices.current(session, 'rice'))!.ratePaisa, 25000);
          equal((await prices.current(session, 'rice'))!.unit, 'kg');
          equal(
            (await db
                    .customSelect('SELECT * FROM saved_price_reconciliation')
                    .get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM documents').get()).length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM stock_movements').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          await prices.dismiss(session, review.command);
          equal(await prices.pending(session), null);
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks actual price SQLite assertions across 6 process exits; one immutable saved-price revision and recoverable review.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
