import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/product_creation.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';
import 'crash_support.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_product_crash_',
  );
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/product_creation_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    for (final point in ProductBoundary.values) {
      final home = Directory('${root.path}/${point.name}');
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/product_creation_worker.dart',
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
        accountSql(),
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      try {
        await owner.start();
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime());
          final token = await auth.login('owner', '468135'),
              service = ProductCreation(auth);
          final pending = (await service.pending(token))!;
          equal(pending.command.templateId, 'sealed-item');
          equal(pending.command.templateRevision, 1);
          equal(pending.saved, point == ProductBoundary.afterCommit);
          final count =
              (await db
                      .customSelect('SELECT count(*) n FROM products')
                      .getSingle())
                  .read<int>('n');
          equal(count, point == ProductBoundary.afterCommit ? 1 : 0);
          await service.post(token, pending.command);
          await service.post(token, pending.command);
          equal(
            (await db
                    .customSelect('SELECT count(*) n FROM products')
                    .getSingle())
                .read<int>('n'),
            1,
          );
          equal(
            (await db
                    .customSelect(
                      "SELECT count(*) n FROM auth_events WHERE action='product_create'",
                    )
                    .getSingle())
                .read<int>('n'),
            1,
          );
          equal(
            (await db
                    .customSelect('SELECT count(*) n FROM documents')
                    .getSingle())
                .read<int>('n'),
            0,
          );
          equal(
            (await db
                    .customSelect('SELECT count(*) n FROM stock_movements')
                    .getSingle())
                .read<int>('n'),
            0,
          );
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          await service.dismiss(token, pending.command);
          equal(await service.pending(token), null);
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks actual SQLite product crash assertions; 6 actual process exits and exact request recovery.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
