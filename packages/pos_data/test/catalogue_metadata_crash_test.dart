import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/catalogue.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'catalogue_fixture.dart';
import 'recovery_fixture.dart';
import 'crash_support.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_metadata_crash_',
  );
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/catalogue_metadata_worker.dart',
      extraFiles: [
        'test/catalogue_fixture.dart',
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final point in CatalogueBoundary.values) {
      final home = Directory('${root.path}/${point.name}');
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/catalogue_metadata_worker.dart',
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
        catalogueSql(),
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      try {
        await owner.start();
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime()),
              token = await Authentication(db, AuthRuntime()).needsSetup();
          equal(token, false);
          final session = await auth.login('owner', '468135'),
              service = CatalogueMetadata(auth);
          final review = (await service.pending(session))!;
          equal(review.saved, point == CatalogueBoundary.afterCommit);
          equal(
            (await db
                    .customSelect('SELECT count(*) n FROM product_barcodes')
                    .getSingle())
                .read<int>('n'),
            point == CatalogueBoundary.afterCommit ? 1 : 0,
          );
          await service.apply(session, review.command);
          await service.apply(session, review.command);
          equal(
            (await Catalogue(auth).resolveBarcode(session, '0000123'))!.id,
            review.command.productId,
          );
          equal(
            (await db
                    .customSelect('SELECT count(*) n FROM product_barcodes')
                    .getSingle())
                .read<int>('n'),
            1,
          );
          equal(
            (await db
                    .customSelect('SELECT * FROM catalogue_reconciliation')
                    .get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM documents').get()).length,
            0,
          );
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          await service.dismiss(session, review.command);
          equal(await service.pending(session), null);
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks actual catalogue SQLite assertions across 6 process exits; durable review and exact barcode recovery.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
