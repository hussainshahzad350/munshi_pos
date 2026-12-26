import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/saved_prices.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/schema_upgrade.dart';
import 'catalogue_fixture.dart';
import 'price_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_price_upgrade_',
  );
  final old = RecoverySchema(catalogueSql()),
      current = RecoverySchema(priceSql());
  Future<void> authority(RestoreRequest request) async {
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
        catalogueSql(),
        restoreAuthority: authority,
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
        final session = await auth.login('owner', '468135');
        await db.customStatement(
          "INSERT INTO products VALUES ('rice','Synthetic rice','g')",
        );
        final metadata = CatalogueMetadata(auth),
            code = CatalogueCommand(
              'catalogue-00000000000000000000000000000001',
              'barcode',
              '000123',
              productId: 'rice',
            );
        await metadata.stage(session, code);
        await metadata.apply(session, code);
        await PositiveStockWriter(db, (_, _, _) async {}).openingStock(
          requestId: 'stock',
          actor: 'admin',
          date: '2026-11-02',
          productId: 'rice',
          quantityBase: 2000,
          valuePaisa: 20000,
        );
      });
      await owner.dispose();
      final file = File('${home.path}/current/shop.sqlite'),
          before = old.inspect(file);
      owner = ApplicationDatabase(
        home,
        priceSql(),
        restoreAuthority: authority,
        upgradeFault: (at) {
          if (at == point) throw StateError('Synthetic interrupted upgrade');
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
            priceSql(),
            restoreAuthority: authority,
          );
          await owner.start();
        }
        equal(old.preservedContent(file), before);
        current.inspect(file);
        await owner.use((db) async {
          equal(db.schemaVersion, 12);
          equal(
            (await db.customSelect('SELECT * FROM product_price_changes').get())
                .length,
            0,
          );
          final auth = Authentication(db, AuthRuntime()),
              session = await Authentication(db, AuthRuntime()).needsSetup();
          equal(session, false);
          final token = await auth.login('owner', '468135'),
              prices = SavedPrices(auth);
          final first = PriceCommand(
            'price-00000000000000000000000000000001',
            'rice',
            25000,
            'kg',
            'Explicit new price',
            0,
          );
          await prices.stage(token, first);
          await prices.apply(token, first);
        });
        final backup = Directory('${home.path}/selected'),
            manifest = await owner.backup(Directory('${home.path}/selected'));
        equal(
          (await owner.backups.validate(backup)).contentSha256,
          manifest.contentSha256,
        );
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime()),
              session = await Authentication(db, AuthRuntime()).needsSetup();
          equal(session, false);
          final token = await auth.login('owner', '468135'),
              prices = SavedPrices(auth);
          final pending = (await prices.pending(token))!;
          await prices.dismiss(token, pending.command);
          final later = PriceCommand(
            'price-00000000000000000000000000000002',
            'rice',
            26500,
            'kg',
            'Later price',
            1,
          );
          await prices.stage(token, later);
          await prices.apply(token, later);
        });
        equal(
          (await owner.restore(
            backup,
            RestoreRequest(
              'price-restore',
              'synthetic-admin',
              'Synthetic price preservation',
              manifest.databaseSha256,
            ),
          )).outcome,
          RestoreOutcome.installed,
        );
        current.inspect(file);
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime()),
              session = await Authentication(db, AuthRuntime()).needsSetup();
          equal(session, false);
          final token = await auth.login('owner', '468135'),
              prices = SavedPrices(auth);
          equal((await prices.current(token, 'rice'))!.ratePaisa, 25000);
          equal((await prices.history(token, 'rice')).length, 1);
          equal((await prices.pending(token))!.saved, true);
          equal(
            (await CatalogueMetadata(
              auth,
            ).details(token, 'rice')).barcodes.single,
            '000123',
          );
          equal(
            (await db
                    .customSelect('SELECT value_paisa FROM stock_balances')
                    .getSingle())
                .read<int>('value_paisa'),
            20000,
          );
        });
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks actual v11-to-v12 upgrade/restore assertions; old stock/barcode rows preserved, prices start unset and selected price history restores.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
