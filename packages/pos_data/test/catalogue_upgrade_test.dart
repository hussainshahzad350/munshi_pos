import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/schema_upgrade.dart';
import 'account_fixture.dart';
import 'catalogue_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_catalogue_upgrade_',
  );
  final old = RecoverySchema(accountSql()),
      current = RecoverySchema(catalogueSql());
  Future<void> syntheticAuthority(RestoreRequest request) async {
    if (request.actor != 'synthetic-admin') throw StateError('Denied');
  }

  try {
    for (final point in <UpgradeBoundary?>[
      null,
      UpgradeBoundary.duringDdl,
      UpgradeBoundary.historicalVerified,
      UpgradeBoundary.candidateReady,
      UpgradeBoundary.planSaved,
    ]) {
      final home = Directory('${root.path}/${point?.name ?? 'success'}');
      var owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: syntheticAuthority,
      );
      await owner.start();
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic owner',
          pin: '468135',
        );
        final token = await auth.login('owner', '468135'),
            products = ProductCreation(auth);
        final command = ProductCommand(
          'product-00000000000000000000000000000001',
          'Original sealed rice bag 25 kg',
          'pc',
        );
        await products.stage(token, command);
        await products.post(token, command);
        await PositiveStockWriter(db, (_, _, _) async {}).openingStock(
          requestId: 'stock',
          actor: 'admin',
          date: '2026-11-02',
          productId: command.productId,
          quantityBase: 4,
          valuePaisa: 100000,
        );
      });
      await owner.dispose();
      final file = File('${home.path}/current/shop.sqlite'),
          before = old.inspect(file);
      owner = ApplicationDatabase(
        home,
        catalogueSql(),
        restoreAuthority: syntheticAuthority,
        upgradeFault: (at) {
          if (at == point) throw StateError('Synthetic upgrade interruption');
        },
      );
      try {
        if (point == null) {
          await owner.start();
        } else {
          var failed = false;
          try {
            await owner.start();
          } catch (_) {
            failed = true;
          }
          equal(failed, true);
          equal(old.inspect(file), before);
          await owner.dispose();
          owner = ApplicationDatabase(
            home,
            catalogueSql(),
            restoreAuthority: syntheticAuthority,
          );
          await owner.start();
        }
        equal(old.preservedContent(file), before);
        current.inspect(file);
        await owner.use((db) async {
          equal(db.schemaVersion, 11);
          equal(
            (await db.customSelect('SELECT * FROM catalogue_categories').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM product_barcodes').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM product_categories').get())
                .length,
            0,
          );
          final auth = Authentication(db, AuthRuntime()),
              token = await Authentication(db, AuthRuntime()).needsSetup();
          equal(token, false);
          final session = await auth.login('owner', '468135');
          final pending = (await ProductCreation(auth).pending(session))!;
          equal(pending.saved, true);
          equal(pending.command.baseUnit, 'pc');
          equal(
            (await db
                    .customSelect('SELECT value_paisa FROM stock_balances')
                    .getSingle())
                .read<int>('value_paisa'),
            100000,
          );
          final metadata = CatalogueMetadata(auth),
              command = CatalogueCommand(
                'catalogue-00000000000000000000000000000001',
                'barcode',
                '000001',
                productId: pending.command.productId,
              );
          await metadata.stage(session, command);
          await metadata.apply(session, command);
        });
        final selected = Directory('${home.path}/selected');
        final manifest = await owner.backup(selected);
        equal(
          (await owner.backups.validate(selected)).contentSha256,
          manifest.contentSha256,
        );
        equal(
          (await owner.restore(
            selected,
            RestoreRequest(
              'catalogue-restore',
              'synthetic-admin',
              'Synthetic catalogue preservation',
              manifest.databaseSha256,
            ),
          )).outcome,
          RestoreOutcome.installed,
        );
        current.inspect(owner.dataFile);
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime()),
              session = await Authentication(db, AuthRuntime()).needsSetup();
          equal(session, false);
          final token = await auth.login('owner', '468135');
          final pending = (await ProductCreation(auth).pending(token))!;
          equal(pending.saved, true);
          equal(
            (await CatalogueMetadata(
              auth,
            ).details(token, pending.command.productId)).barcodes.single,
            '000001',
          );
          equal(
            (await db
                    .customSelect('SELECT value_paisa FROM stock_balances')
                    .getSingle())
                .read<int>('value_paisa'),
            100000,
          );
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks actual v10 to v11 upgrade/restore assertions with original financial rows and product draft preserved.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
