import 'package:pos_data/supplier_opening.dart';
import 'package:pos_data/supplier_creation.dart';
import 'package:pos_data/stock_loss.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/stock_opening.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/account_request_journal.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/appearance.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/saved_prices.dart';

void main() {
  for (final boundary in [
    SupplierOpeningBoundary.beforeCommit,
    SupplierOpeningBoundary.afterCommit,
  ]) {
    test(
      'real signed supplier opening ${boundary.name} resolves after Windows repository restart',
      () async {
        final root = Directory.current.createTempSync(
          'synthetic_access_supplier_opening_',
        );
        final dataHome = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          dataHome,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          supplierOpeningFault: (at) {
            if (at == boundary)
              throw StateError('Synthetic opening interruption');
          },
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          final identity = SupplierCommand(
            'supplier-00000000000000000000000000000001',
            'Synthetic Ahmed Traders',
          );
          await repo.stageSupplier(identity);
          await repo.saveSupplier(identity);
          await repo.dismissSupplier(identity, true);
          await repo.reviewSupplierOpeningLimit('limit', 'admin', 200000);
          final command = SupplierOpeningCommand(
            'supplier-opening-00000000000000000000000000000001',
            identity.supplierId,
            identity.name,
            'advance',
            200000,
            '2026-11-07',
            'Synthetic original advance',
          );
          await repo.stageSupplierOpening(command);
          await expectLater(
            repo.applySupplierOpening(command, '468135'),
            throwsStateError,
          );
          await repo.close();
          owner = ApplicationDatabase(
            dataHome,
            sql,
            restoreAuthority: (_) async => throw StateError('Denied'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await expectLater(
            repo.supplierOpening(identity.supplierId),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final pending = (await repo.supplierOpening(
            identity.supplierId,
          )).pending!;
          expect(
            pending.saved,
            boundary == SupplierOpeningBoundary.afterCommit,
          );
          await repo.applySupplierOpening(pending.command, '468135');
          await repo.applySupplierOpening(pending.command, '');
          expect(
            (await repo.supplier(
              identity.supplierId,
              null,
              null,
            )).supplier.signedPaisa,
            -200000,
          );
          await repo.dismissSupplierOpening(command, true);
          expect(
            (await repo.supplierOpening(identity.supplierId)).hasActivity,
            true,
          );
          await owner.use((db) async {
            expect(
              (await db.customSelect('SELECT * FROM party_entries').get())
                  .length,
              1,
            );
            expect(
              (await db
                      .customSelect(
                        'SELECT * FROM auth_approvals WHERE consumed_document_id IS NOT NULL',
                      )
                      .get())
                  .length,
              1,
            );
            for (final table in ['money_events', 'stock_movements', 'sales']) {
              expect(
                (await db.customSelect('SELECT * FROM $table').get()),
                isEmpty,
              );
            }
            expect(
              (await db.customSelect('PRAGMA foreign_key_check').get()),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          if (!root.absolute.path.startsWith(Directory.current.absolute.path) ||
              !root.path.contains('synthetic_access_supplier_opening_'))
            throw StateError('Unexpected synthetic path');
          if (root.existsSync()) root.deleteSync(recursive: true);
        }
      },
    );
  }

  for (final boundary in [
    SupplierBoundary.beforeCommit,
    SupplierBoundary.afterCommit,
  ]) {
    test(
      'real supplier creation ${boundary.name} resolves after Windows repository restart',
      () async {
        final root = Directory.current.createTempSync(
          'synthetic_access_supplier_create_',
        );
        final home = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          supplierFault: (at) {
            if (at == boundary)
              throw StateError('Synthetic supplier response interruption');
          },
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          final command = SupplierCommand(
            'supplier-00000000000000000000000000000001',
            'Synthetic Ahmed Traders',
          );
          await repo.stageSupplier(command);
          await expectLater(repo.saveSupplier(command), throwsStateError);
          await repo.close();
          owner = ApplicationDatabase(
            home,
            sql,
            restoreAuthority: (_) async => throw StateError('Denied'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await expectLater(
            repo.pendingSupplier(),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final pending = (await repo.pendingSupplier())!;
          expect(pending.saved, boundary == SupplierBoundary.afterCommit);
          await repo.saveSupplier(pending.command);
          await repo.saveSupplier(pending.command);
          final suppliers = await repo.suppliers('', null);
          expect(suppliers.items.single.id, command.supplierId);
          expect(suppliers.items.single.signedPaisa, 0);
          await repo.dismissSupplier(command, true);
          expect(await repo.pendingSupplier(), isNull);
          await owner.use((db) async {
            for (final table in [
              'documents',
              'requests',
              'party_entries',
              'money_events',
              'stock_movements',
              'auth_grants',
            ]) {
              expect(
                (await db.customSelect('SELECT * FROM $table').get()),
                isEmpty,
              );
            }
            expect(
              (await db.customSelect('PRAGMA foreign_key_check').get()),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          if (!root.absolute.path.startsWith(Directory.current.absolute.path) ||
              !root.path.contains('synthetic_access_supplier_create_'))
            throw StateError('Unexpected synthetic cleanup');
          if (root.existsSync()) root.deleteSync(recursive: true);
        }
      },
    );
  }

  test(
    'real supplier review verifies partial acceptance and private session after repository restart',
    () async {
      final root = Directory.current.createTempSync(
        'synthetic_access_supplier_',
      );
      final home = Directory('${root.path}/home'),
          sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      var repo = SqliteAccessRepository(owner, automaticBackups: false);
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic Admin', '468135');
        await repo.login('owner', '468135');
        await owner.use((db) async {
          await db.customStatement(
            "INSERT INTO parties VALUES ('supplier','supplier','Synthetic supplier')",
          );
          await db.customStatement(
            "INSERT INTO products VALUES ('rice','Rice premium','g')",
          );
          final writer = PositiveStockWriter(db, (_, _, _) async {});
          final source = await writer.savePurchase(
            requestId: 'source',
            actor: 'fixture',
            date: '2026-11-07',
            supplierId: 'supplier',
            productId: 'rice',
            quantityBase: 100000,
            totalCostPaisa: 1000000,
          );
          await writer.accept(
            requestId: 'accept',
            actor: 'fixture',
            date: '2026-11-07',
            sourceId: source,
            quantityBase: 95000,
          );
        });
        expect(
          (await repo.suppliers('', null)).items.single.signedPaisa,
          950000,
        );
        expect(
          (await repo.supplier(
            'supplier',
            null,
            null,
          )).entries.single.amountPaisa,
          950000,
        );
        expect(
          (await repo.supplierPurchase(
            'supplier',
            'purchase_source:source',
            null,
          )).purchase.notAcceptedBase,
          5000,
        );
        await repo.lock();
        await expectLater(
          repo.suppliers('', null),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.close();
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        repo = SqliteAccessRepository(owner, automaticBackups: false);
        await repo.start();
        await expectLater(
          repo.supplier('supplier', null, null),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        final source = await repo.supplierPurchase(
          'supplier',
          'purchase_source:source',
          null,
        );
        expect(source.receipts.single.costPaisa, 950000);
        expect(source.supplier.signedPaisa, 950000);
        await owner.use((db) async {
          expect(
            (await db.customSelect('SELECT * FROM money_events').get()),
            isEmpty,
          );
          expect(
            (await db.customSelect('PRAGMA foreign_key_check').get()),
            isEmpty,
          );
          expect(
            (await db
                .customSelect('SELECT * FROM receipt_reconciliation')
                .get()),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        if (!root.absolute.path.startsWith(Directory.current.absolute.path) ||
            !root.path.contains('synthetic_access_supplier_'))
          throw StateError('Unexpected synthetic cleanup path');
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  for (final boundary in [
    StockLossBoundary.beforeCommit,
    StockLossBoundary.afterCommit,
  ]) {
    test(
      'real stock loss ${boundary.name} resolves after Windows repository restart',
      () async {
        final root = Directory.current.createTempSync(
          'synthetic_access_stock_loss_',
        );
        final dataHome = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          dataHome,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          stockLossFault: (at) {
            if (at == boundary)
              throw StateError('Synthetic opening interruption');
          },
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          final product = ProductCommand(
            'product-00000000000000000000000000000098',
            'Synthetic rice',
            'g',
          );
          await repo.stageProduct(product);
          await repo.saveProduct(product);
          await repo.dismissProduct(product);
          final item = (await repo.catalogue('', null)).items.single;
          await owner.use(
            (db) => PositiveStockWriter(db, (_, _, _) async {}).openingStock(
              requestId: 'seed',
              actor: 'admin',
              date: '2026-11-01',
              productId: item.id,
              quantityBase: 2000,
              valuePaisa: 50000,
            ),
          );
          await repo.reviewLossLimit('limit', 'admin', 12500);
          final input = StockLossInput(
            'stock-loss-00000000000000000000000000000001',
            item.id,
            '0.5',
            'kg',
            '2026-11-07',
            'damaged',
            'Synthetic counted loss',
          );
          await repo.stageStockLoss(input);
          final command = (await repo.stockLoss(item.id)).pending!.command;
          await expectLater(
            repo.applyStockLoss(command, '468135'),
            throwsStateError,
          );
          await repo.close();
          owner = ApplicationDatabase(
            dataHome,
            sql,
            restoreAuthority: (_) async => throw StateError('Denied'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await expectLater(
            repo.stockLoss(item.id),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final flow = await repo.stockLoss(item.id);
          expect(
            flow.pending!.saved,
            boundary == StockLossBoundary.afterCommit,
          );
          await repo.applyStockLoss(flow.pending!.command, '468135');
          await repo.applyStockLoss(flow.pending!.command, '');
          final stock = await repo.stockReview(item.id, null);
          expect(stock.positions.first.quantityBase, 1500);
          expect(stock.positions.first.valuePaisa, 37500);
          await repo.dismissStockLoss(command, true);
          expect((await repo.stockLoss(item.id)).pending, isNull);
          await owner.use((db) async {
            expect(
              (await db.customSelect('SELECT * FROM stock_losses').get())
                  .length,
              1,
            );
            expect(
              (await db.customSelect('SELECT * FROM stock_movements').get())
                  .length,
              2,
            );
            expect(
              (await db.customSelect('SELECT * FROM money_events').get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('SELECT * FROM party_entries').get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('PRAGMA foreign_key_check').get()),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          final resolved = root.absolute.path;
          if (!resolved.startsWith(Directory.current.absolute.path) ||
              !root.path.contains('synthetic_access_stock_loss_'))
            throw StateError('Unexpected synthetic path');
          if (root.existsSync()) root.deleteSync(recursive: true);
        }
      },
    );
  }

  for (final boundary in [
    StockOpeningBoundary.beforeCommit,
    StockOpeningBoundary.afterCommit,
  ]) {
    test(
      'real stock opening ${boundary.name} resolves after Windows repository restart',
      () async {
        final root = Directory.current.createTempSync(
          'synthetic_access_stock_opening_',
        );
        final dataHome = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          dataHome,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          stockOpeningFault: (at) {
            if (at == boundary)
              throw StateError('Synthetic opening interruption');
          },
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          final product = ProductCommand(
            'product-00000000000000000000000000000098',
            'Synthetic rice',
            'g',
          );
          await repo.stageProduct(product);
          await repo.saveProduct(product);
          await repo.dismissProduct(product);
          final item = (await repo.catalogue('', null)).items.single;
          await repo.reviewStockLimit('limit', 'admin', 50000);
          final command = StockOpeningCommand(
            'stock-opening-00000000000000000000000000000001',
            item.id,
            item.name,
            item.baseUnit,
            '2',
            'kg',
            50000,
            '2026-11-07',
            'Synthetic invoice and counted opening',
          );
          await repo.stageStockOpening(command);
          await expectLater(
            repo.applyStockOpening(command, '468135'),
            throwsStateError,
          );
          await repo.close();
          owner = ApplicationDatabase(
            dataHome,
            sql,
            restoreAuthority: (_) async => throw StateError('Denied'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await expectLater(
            repo.stockOpening(item.id),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final flow = await repo.stockOpening(item.id);
          expect(
            flow.pending!.saved,
            boundary == StockOpeningBoundary.afterCommit,
          );
          await repo.applyStockOpening(flow.pending!.command, '468135');
          await repo.applyStockOpening(flow.pending!.command, '');
          final stock = await repo.stockReview(item.id, null);
          expect(stock.positions.first.quantityBase, 2000);
          expect(stock.positions.first.valuePaisa, 50000);
          await repo.dismissStockOpening(command, true);
          expect((await repo.stockOpening(item.id)).pending, isNull);
          await owner.use((db) async {
            expect(
              (await db.customSelect('SELECT * FROM stock_openings').get())
                  .length,
              1,
            );
            expect(
              (await db.customSelect('SELECT * FROM stock_movements').get())
                  .length,
              1,
            );
            expect(
              (await db.customSelect('SELECT * FROM money_events').get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('SELECT * FROM party_entries').get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('PRAGMA foreign_key_check').get()),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          final resolved = root.absolute.path;
          if (!resolved.startsWith(Directory.current.absolute.path) ||
              !root.path.contains('synthetic_access_stock_opening_'))
            throw StateError('Unexpected synthetic path');
          if (root.existsSync()) root.deleteSync(recursive: true);
        }
      },
    );
  }

  test(
    'real stock review uses private session and survives Windows repository restart',
    () async {
      final root = Directory.current.createTempSync(
        'synthetic_access_stock_review_',
      );
      final home = Directory('${root.path}/home');
      final sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      var repo = SqliteAccessRepository(owner, automaticBackups: false);
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic Admin', '468135');
        await repo.login('owner', '468135');
        final product = ProductCommand(
          'product-00000000000000000000000000000099',
          'Synthetic rice',
          'g',
        );
        await repo.stageProduct(product);
        await repo.saveProduct(product);
        await repo.dismissProduct(product);
        final item = (await repo.catalogue('', null)).items.single;
        final first = await repo.stockReview(item.id, null);
        expect(first.hasMovements, false);
        expect(
          first.positions.every(
            (p) => p.quantityBase == 0 && p.valuePaisa == 0,
          ),
          true,
        );
        await repo.lock();
        await expectLater(
          repo.stockReview(item.id, null),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.close();
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        repo = SqliteAccessRepository(owner, automaticBackups: false);
        await repo.start();
        await expectLater(
          repo.stockReview(item.id, null),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        expect(
          (await repo.stockReview(item.id, null)).product.name,
          'Synthetic rice',
        );
        await owner.use((db) async {
          expect(
            (await db.customSelect('SELECT * FROM documents').get()),
            isEmpty,
          );
          expect(
            (await db.customSelect('SELECT * FROM stock_movements').get()),
            isEmpty,
          );
          expect(
            (await db.customSelect('SELECT * FROM stock_balances').get()),
            isEmpty,
          );
          expect(
            (await db.customSelect('PRAGMA foreign_key_check').get()),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final resolved = root.absolute.path;
        if (!resolved.startsWith(Directory.current.absolute.path) ||
            !root.path.contains('synthetic_access_stock_review_'))
          throw StateError('Unexpected synthetic cleanup path');
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final point in [PriceBoundary.beforeCommit, PriceBoundary.afterCommit]) {
    test(
      'real saved price ${point.name} resolves exact review after Windows restart',
      () async {
        final root = Directory.current.createTempSync(
              'synthetic_access_price_',
            ),
            home = Directory('${root.path}/home');
        final sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          priceFault: (at) {
            if (at == point)
              throw StateError('Synthetic price response interruption');
          },
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          final product = ProductCommand(
            'product-00000000000000000000000000000001',
            'Synthetic rice',
            'g',
          );
          await repo.stageProduct(product);
          await repo.saveProduct(product);
          await repo.dismissProduct(product);
          final item = (await repo.catalogue('', null)).items.single;
          final command = PriceCommand(
            'price-00000000000000000000000000000001',
            item.id,
            25000,
            'kg',
            'Reviewed shelf price',
            0,
          );
          await repo.stagePrice(command);
          await expectLater(repo.applyPrice(command), throwsStateError);
          await repo.close();
          owner = ApplicationDatabase(
            home,
            sql,
            restoreAuthority: (_) async => throw StateError('Denied'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await expectLater(
            repo.prices(item),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final flow = await repo.prices(item);
          expect(flow.review!.saved, point == PriceBoundary.afterCommit);
          expect(flow.review!.command.ratePaisa, 25000);
          expect(flow.review!.command.unit, 'kg');
          await Future.wait([
            repo.applyPrice(command),
            repo.applyPrice(command),
          ]);
          final saved = await repo.prices(item);
          expect(saved.history.length, 1);
          expect(saved.current!.ratePaisa, 25000);
          await repo.dismissPrice(command);
          expect((await repo.prices(item)).review, isNull);
          await owner.use((db) async {
            expect(
              (await db.customSelect('SELECT * FROM documents').get()),
              isEmpty,
            );
            expect(
              (await db
                  .customSelect('SELECT * FROM saved_price_reconciliation')
                  .get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('PRAGMA foreign_key_check').get()),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          final target = root.resolveSymbolicLinksSync(),
              workspace = Directory.current.resolveSymbolicLinksSync();
          if (!target.startsWith(
            '$workspace${Platform.pathSeparator}synthetic_access_price_',
          ))
            throw StateError('Unsafe test cleanup');
          root.deleteSync(recursive: true);
        }
      },
    );
  }
  test(
    'real category and exact barcode link survive Windows repository restart',
    () async {
      final root = Directory.current.createTempSync(
        'synthetic_access_catalogue_',
      );
      final home = Directory('${root.path}/home'),
          sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async => throw StateError('Denied'),
      );
      var repo = SqliteAccessRepository(owner, automaticBackups: false);
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic Admin', '468135');
        await repo.login('owner', '468135');
        final product = ProductCommand(
          'product-00000000000000000000000000000001',
          'Synthetic rice',
          'g',
        );
        await repo.stageProduct(product);
        await repo.saveProduct(product);
        await repo.dismissProduct(product);
        final item = (await repo.catalogue('', null)).items.single;
        final category = CatalogueCommand(
          'catalogue-00000000000000000000000000000001',
          'category',
          'Rice',
        );
        await repo.stageMetadata(category);
        await repo.applyMetadata(category);
        await repo.dismissMetadata(category);
        expect((await repo.metadata(item)).categories.single.name, 'Rice');
        final group = CatalogueCommand(
          'catalogue-00000000000000000000000000000002',
          'group',
          category.requestId,
          productId: item.id,
        );
        await repo.stageMetadata(group);
        await repo.applyMetadata(group);
        await repo.dismissMetadata(group);
        final barcode = CatalogueCommand(
          'catalogue-00000000000000000000000000000003',
          'barcode',
          '0000123',
          productId: item.id,
        );
        await repo.stageMetadata(barcode);
        await repo.applyMetadata(barcode);
        await repo.close();
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        repo = SqliteAccessRepository(owner, automaticBackups: false);
        await repo.start();
        await repo.login('owner', '468135');
        final flow = await repo.metadata(null);
        expect(flow.review!.saved, true);
        expect(flow.product!.id, item.id);
        expect(flow.details!.category, 'Rice');
        expect(flow.details!.barcodes, ['0000123']);
        await repo.applyMetadata(barcode);
        await repo.dismissMetadata(barcode);
        expect(
          (await repo.catalogue('0000123', null)).items.single.id,
          item.id,
        );
        await owner.use((db) async {
          expect(
            (await db
                .customSelect('SELECT * FROM catalogue_reconciliation')
                .get()),
            isEmpty,
          );
          expect(
            (await db.customSelect('SELECT * FROM documents').get()),
            isEmpty,
          );
          expect(
            (await db.customSelect('PRAGMA foreign_key_check').get()),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final target = root.resolveSymbolicLinksSync(),
            workspace = Directory.current.resolveSymbolicLinksSync();
        if (!target.startsWith(
          '$workspace${Platform.pathSeparator}synthetic_access_catalogue_',
        ))
          throw StateError('Unsafe test cleanup');
        root.deleteSync(recursive: true);
      }
    },
  );
  for (final boundary in [
    ProductBoundary.beforeCommit,
    ProductBoundary.afterCommit,
  ]) {
    test(
      'real product ${boundary.name} resolves exact pending request after app restart',
      () async {
        final root = Directory.current.createTempSync(
          'synthetic_access_product_',
        );
        final home = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          productFault: (at) {
            if (at == boundary)
              throw StateError('Synthetic response interruption');
          },
        );
        final command = ProductCommand(
          'product-12345678901234567890123456789012',
          'Synthetic rice premium',
          'g',
          templateId: 'loose-weight',
          templateRevision: 1,
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          await repo.stageProduct(command);
          await expectLater(repo.saveProduct(command), throwsStateError);
          await repo.close();
          owner = ApplicationDatabase(
            home,
            sql,
            restoreAuthority: (_) async => throw StateError('Denied'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await expectLater(
            repo.pendingProduct(),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final pending = (await repo.pendingProduct())!;
          expect(pending.command.values, command.values);
          expect(pending.saved, boundary == ProductBoundary.afterCommit);
          await Future.wait([
            repo.saveProduct(command),
            repo.saveProduct(command),
          ]);
          final items = (await repo.catalogue('', null)).items;
          expect(items.length, 1);
          expect(items.single.baseUnit, 'g');
          await repo.dismissProduct(command);
          expect(await repo.pendingProduct(), isNull);
          await owner.use((db) async {
            expect(
              (await db.customSelect('SELECT * FROM documents').get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('SELECT * FROM stock_movements').get()),
              isEmpty,
            );
            expect(
              (await db.customSelect('PRAGMA foreign_key_check').get()),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          final absolute = root.resolveSymbolicLinksSync();
          final workspace = Directory.current.resolveSymbolicLinksSync();
          if (!absolute.startsWith(
            '$workspace${Platform.pathSeparator}synthetic_access_product_',
          ))
            throw StateError('Unsafe test cleanup');
          root.deleteSync(recursive: true);
        }
      },
    );
  }
  for (final boundary in <RestoreBoundary?>[
    null,
    RestoreBoundary.previousMoved,
    RestoreBoundary.committed,
  ]) {
    test(
      'real app protected restore ${boundary?.name ?? 'installed'} locks and resolves after restart',
      () async {
        final root = Directory.current.createTempSync(
              'synthetic_access_restore_',
            ),
            home = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async =>
              throw StateError('No unprotected restore'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          restoreFault: (at) {
            if (at == boundary)
              throw StateError('Synthetic restore interruption');
          },
        );
        try {
          await repo.start();
          await AppearanceStore(owner.home).save(true);
          await repo.setup('owner', 'Synthetic Admin', '468135');
          await repo.login('owner', '468135');
          await repo.saveShop('shop', 'Synthetic shop', '', 'Register', null);
          await repo.reviewOpeningLimit('limit', 100000);
          AccountOpeningCommand opening(String id, int amount) =>
              AccountOpeningCommand(
                requestId: id,
                date: '2026-11-01',
                accountId: id,
                name: 'Synthetic $id',
                kind: 'cash',
                provider: '',
                note: 'Synthetic opening',
                receiveEnabled: true,
                create: true,
                amountPaisa: amount,
              );
          await repo.postOpening(opening('original', 10000), '468135');
          await repo.createBackup('restore-source');
          final candidate = Directory(
            '${home.path}/local-backups/snapshots',
          ).listSync().whereType<Directory>().single;
          await repo.postOpening(opening('later', 20000), '468135');
          final review = await repo.reviewRestore(
            candidate.path,
            'Restore exact synthetic reviewed backup',
          );
          await expectLater(
            repo.applyRestore(review, '000000'),
            throwsA(isA<AuthenticationFailure>()),
          );
          await expectLater(
            repo.current(),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.login('owner', '468135');
          final fresh = await repo.reviewRestore(
            candidate.path,
            'Fresh review after rejected PIN',
          );
          if (boundary == null) {
            expect(
              (await repo.applyRestore(fresh, '468135')).outcome,
              RestoreOutcome.installed,
            );
          } else {
            await expectLater(
              repo.applyRestore(fresh, '468135'),
              throwsStateError,
            );
          }
          await expectLater(
            repo.current(),
            throwsA(isA<AuthenticationFailure>()),
          );
          await repo.close();
          owner = ApplicationDatabase(
            home,
            sql,
            restoreAuthority: (_) async =>
                throw StateError('No unprotected restore'),
          );
          repo = SqliteAccessRepository(owner, automaticBackups: false);
          await repo.start();
          await repo.login('owner', '468135');
          final entries = await repo.restoreHistory(),
              entry = entries.singleWhere((e) => e.review.id == fresh.id);
          expect((await AppearanceStore(owner.home).load()).dark, true);
          expect(
            entry.result!.outcome,
            boundary == RestoreBoundary.previousMoved
                ? RestoreOutcome.rolledBack
                : RestoreOutcome.installed,
          );
          expect(
            (await repo.openings()).accounts.any((a) => a.id == 'later'),
            boundary == RestoreBoundary.previousMoved,
          );
          await owner.use((db) async {
            expect(
              await db.customSelect('PRAGMA foreign_key_check').get(),
              isEmpty,
            );
            expect(
              await db.customSelect('SELECT * FROM auth_reconciliation').get(),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          final target = root.resolveSymbolicLinksSync(),
              base = Directory.current.resolveSymbolicLinksSync();
          if (!target.startsWith(
            '$base${Platform.pathSeparator}synthetic_access_',
          ))
            throw StateError('Unsafe restore fixture cleanup');
          root.deleteSync(recursive: true);
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
  for (final boundary in [CleanupBoundary.moved, CleanupBoundary.committed]) {
    test(
      'real approved cleanup ${boundary.name} recovers on app restart without losing protected backups',
      () async {
        final root = Directory.current.createTempSync(
              'synthetic_access_cleanup_',
            ),
            home = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('No live restore'),
        );
        var repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          retentionClock: () =>
              DateTime.now().toUtc().add(const Duration(days: 90)),
          cleanupFault: (at) {
            if (at == boundary) throw StateError('Synthetic app cleanup fault');
          },
        );
        try {
          await repo.start();
          await repo.setup('owner', 'Synthetic owner', '468135');
          await repo.login('owner', '468135');
          for (var i = 0; i < 4; i++) await repo.createBackup('app-cleanup-$i');
          final plan = await repo.freezeCleanup(2, 30);
          await expectLater(
            repo.applyCleanup(plan, '000000'),
            throwsA(isA<AuthenticationFailure>()),
          );
          expect(repo.cleanupNeedsAttention, false);
          await expectLater(
            repo.applyCleanup(plan, '468135'),
            throwsStateError,
          );
          await repo.close();
          owner = ApplicationDatabase(
            home,
            sql,
            restoreAuthority: (_) async => throw StateError('No live restore'),
          );
          repo = SqliteAccessRepository(
            owner,
            automaticBackups: false,
            retentionClock: () =>
                DateTime.now().toUtc().add(const Duration(days: 90)),
          );
          await repo.start();
          expect(repo.cleanupNeedsAttention, false);
          await repo.login('owner', '468135');
          expect(
            (await repo.backupStatus()).verifiedCount,
            boundary == CleanupBoundary.committed ? 2 : 4,
          );
          if (boundary == CleanupBoundary.committed) {
            expect(
              (await repo.applyCleanup(plan, '000000')).outcome,
              'committed',
            );
          } else {
            await expectLater(
              repo.applyCleanup(plan, '468135'),
              throwsStateError,
            );
            final fresh = await repo.freezeCleanup(2, 30);
            expect(
              (await repo.applyCleanup(fresh, '468135')).outcome,
              'committed',
            );
          }
          expect((await repo.backupStatus()).verifiedCount, 2);
          expect((await repo.backupStatus()).failedCount, 0);
          await owner.use((db) async {
            expect(
              await db.customSelect('SELECT * FROM documents').get(),
              isEmpty,
            );
            expect(
              await db.customSelect('SELECT * FROM auth_reconciliation').get(),
              isEmpty,
            );
          });
        } finally {
          await repo.close();
          final base = Directory.current.resolveSymbolicLinksSync();
          if (!root.resolveSymbolicLinksSync().startsWith(
            '$base${Platform.pathSeparator}synthetic_access_',
          ))
            throw StateError('Unsafe cleanup');
          root.deleteSync(recursive: true);
        }
      },
    );
  }
  test(
    'real Admin retention preview survives restart and changes no backup files or financial records',
    () async {
      final root = Directory.current.createTempSync(
            'synthetic_access_retention_',
          ),
          home = Directory('${root.path}/home'),
          sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      var repo = SqliteAccessRepository(owner, automaticBackups: false);
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic owner', '468135');
        await repo.login('owner', '468135');
        await repo.createBackup('one');
        final folder = Directory('${home.path}/local-backups'),
            before = {
              for (final file
                  in folder.listSync(recursive: true).whereType<File>())
                file.path: file.readAsBytesSync(),
            };
        final result = await repo.previewRetention(2, 30);
        expect(result.candidates, 0);
        expect(result.items.where((e) => e.source == 'local'), hasLength(1));
        for (final file in folder.listSync(recursive: true).whereType<File>()) {
          expect(file.readAsBytesSync(), before[file.path]);
        }
        expect(
          folder.listSync(recursive: true).whereType<File>().length,
          before.length,
        );
        await repo.close();
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('No live restore'),
        );
        repo = SqliteAccessRepository(owner, automaticBackups: false);
        await repo.start();
        await expectLater(
          repo.previewRetention(2, 30),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        expect((await repo.previewRetention(2, 30)).candidates, 0);
        await repo.createUser(
          'cashier',
          'cashier',
          'Synthetic cashier',
          'cashier',
          '246802',
        );
        await repo.lock();
        await repo.login('cashier', '246802');
        await expectLater(
          repo.previewRetention(2, 30),
          throwsA(isA<AuthenticationFailure>()),
        );
        await owner.use((db) async {
          expect(
            await db.customSelect('SELECT * FROM documents').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_reconciliation').get(),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final base = Directory.current.resolveSymbolicLinksSync();
        if (!root.resolveSymbolicLinksSync().startsWith(
          '$base${Platform.pathSeparator}synthetic_access_',
        ))
          throw StateError('Unsafe cleanup');
        root.deleteSync(recursive: true);
      }
    },
  );
  test(
    'real daily destination copy works while locked, reports absent media and preserves active access',
    () async {
      final root = Directory.current.createTempSync(
            'synthetic_access_external_',
          ),
          home = Directory('${root.path}/home'),
          media = Directory('${root.path}/media')..createSync();
      final sql = await bundledMigrations();
      var now = 1800000000000;
      final owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      final repo = SqliteAccessRepository(
        owner,
        automaticBackups: false,
        backupClock: () => now,
      );
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic owner', '468135');
        await repo.login('owner', '468135');
        expect((await repo.externalStatus()).enabled, false);
        final config = await repo.saveExternal('review', true, media.path, 0);
        await repo.lock();
        await repo.pulseBackups();
        expect(repo.externalBackupStatus.phase, 'verified');
        await expectLater(
          repo.current(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        expect((await repo.externalStatus()).phase, 'verified');
        final offline = media.renameSync('${root.path}/offline');
        now += 86400000;
        await repo.pulseBackups();
        expect(repo.externalBackupStatus.phase, 'failed');
        expect((await repo.current()).role, 'admin');
        expect(media.existsSync(), false);
        offline.renameSync(media.path);
        now += 60000;
        await repo.pulseBackups();
        expect(repo.externalBackupStatus.phase, 'verified');
        await repo.saveExternal('disable', false, '', config.revision);
        now += 86400000;
        await repo.pulseBackups();
        expect(repo.externalBackupStatus.phase, 'disabled');
        await repo.createUser(
          'cashier',
          'cashier',
          'Synthetic cashier',
          'cashier',
          '246802',
        );
        await repo.lock();
        await repo.login('cashier', '246802');
        await expectLater(
          repo.saveExternal('denied', true, media.path, 0),
          throwsA(isA<AuthenticationFailure>()),
        );
        await expectLater(
          repo.copyExternalNow(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await owner.use((db) async {
          expect(
            await db.customSelect('SELECT * FROM documents').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_reconciliation').get(),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final base = Directory.current.resolveSymbolicLinksSync();
        if (!root.resolveSymbolicLinksSync().startsWith(
          '$base${Platform.pathSeparator}synthetic_access_',
        ))
          throw StateError('Unsafe cleanup');
        root.deleteSync(recursive: true);
      }
    },
  );
  test(
    'real scheduled backup runs while locked and catches up after application restart without reviving access',
    () async {
      final root = Directory.current.createTempSync(
            'synthetic_access_schedule_',
          ),
          home = Directory(
            '${Directory.current.path}/synthetic_access_schedule_home_${DateTime.now().microsecondsSinceEpoch}',
          );
      final sql = await bundledMigrations();
      var now = 1800000000000;
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
      var repo = SqliteAccessRepository(
        owner,
        automaticBackups: false,
        backupClock: () => now,
      );
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic owner', '468135');
        await repo.login('owner', '468135');
        final initial = await repo.scheduleStatus();
        expect(initial.enabled, false);
        await repo.saveSchedule('enable', true, 15, initial.revision);
        await repo.lock();
        await repo.pulseBackups();
        expect(repo.automaticBackupStatus.phase, 'verified');
        await expectLater(
          repo.current(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        expect((await repo.backupStatus()).verifiedCount, 1);
        await repo.close();
        now += 86400000;
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async => throw StateError('No live restore'),
        );
        repo = SqliteAccessRepository(
          owner,
          automaticBackups: false,
          backupClock: () => now,
        );
        await repo.start();
        await repo.pulseBackups();
        expect(repo.automaticBackupStatus.phase, 'verified');
        await expectLater(
          repo.current(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        expect((await repo.backupStatus()).verifiedCount, 2);
        final current = await repo.scheduleStatus();
        await repo.saveSchedule('disable', false, 15, current.revision);
        now += 86400000;
        await repo.pulseBackups();
        expect(repo.automaticBackupStatus.phase, 'disabled');
        expect((await repo.backupStatus()).verifiedCount, 2);
        await repo.createUser(
          'cashier',
          'cashier',
          'Synthetic cashier',
          'cashier',
          '246802',
        );
        await repo.lock();
        await repo.login('cashier', '246802');
        await expectLater(
          repo.saveSchedule('denied', true, 15, current.revision),
          throwsA(isA<AuthenticationFailure>()),
        );
        await owner.use((db) async {
          expect(
            await db.customSelect('SELECT * FROM documents').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_reconciliation').get(),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final base = Directory.current.resolveSymbolicLinksSync();
        for (final dir in [root, home]) {
          if (!dir.resolveSymbolicLinksSync().startsWith(
            '$base${Platform.pathSeparator}synthetic_access_',
          ))
            throw StateError('Unsafe cleanup');
          dir.deleteSync(recursive: true);
        }
      }
    },
  );
  test(
    'actual Admin backup restores in isolation and verified status survives restart',
    () async {
      final root = Directory.current.createTempSync(
        'synthetic_access_backups_',
      );
      final home = Directory('${root.path}/home'),
          sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async =>
            throw StateError('Live restore disabled'),
      );
      var repo = SqliteAccessRepository(owner);
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic owner', '468135');
        await repo.login('owner', '468135');
        expect((await repo.backupStatus()).lastVerifiedUtc, isNull);
        final result = await repo.createBackup('actual-backup');
        expect(result.latestAttemptVerified, true);
        expect(result.verifiedCount, 1);
        await repo.close();
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async =>
              throw StateError('Live restore disabled'),
        );
        repo = SqliteAccessRepository(owner);
        await repo.start();
        await expectLater(
          repo.backupStatus(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.login('owner', '468135');
        expect(
          (await repo.backupStatus()).lastVerifiedUtc,
          result.lastVerifiedUtc,
        );
        expect((await repo.createBackup('actual-backup')).verifiedCount, 1);
        await repo.createUser(
          'new-cashier',
          'cashier',
          'Synthetic cashier',
          'cashier',
          '246802',
        );
        await repo.lock();
        await repo.login('cashier', '246802');
        await expectLater(
          repo.createBackup('forbidden'),
          throwsA(isA<AuthenticationFailure>()),
        );
        await expectLater(
          repo.backupStatus(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await owner.use((db) async {
          expect(
            await db.customSelect('SELECT * FROM documents').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_reconciliation').get(),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final path = root.resolveSymbolicLinksSync(),
            base = Directory.current.resolveSymbolicLinksSync();
        if (!path.startsWith('$base${Platform.pathSeparator}synthetic_access_'))
          throw StateError('Unsafe cleanup');
        root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'real Admin user configuration survives restart, revokes changed access and rejects Cashier configuration',
    () async {
      final root = Directory.current.createTempSync('synthetic_access_users_');
      final home = Directory('${root.path}/home'),
          sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async {},
      );
      var repo = SqliteAccessRepository(owner);
      try {
        await repo.start();
        await repo.setup('owner', 'Synthetic owner', '468135');
        await repo.login('owner', '468135');
        await Future.wait([
          for (var i = 0; i < 3; i++)
            repo.createUser(
              'new-cashier',
              'cashier',
              'Synthetic cashier',
              'cashier',
              '246802',
            ),
        ]);
        var all = await repo.users();
        expect(all, hasLength(2));
        final original = all.firstWhere((u) => u.username == 'cashier');
        final foreign = SqliteAccessRepository(owner);
        await foreign.login('cashier', '246802');
        await expectLater(
          foreign.users(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await expectLater(
          foreign.createUser(
            'illegal',
            'illegal',
            'Illegal',
            'admin',
            '135790',
          ),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.changeUser(
          'disable-cashier',
          original,
          'cashier',
          false,
          'Synthetic reviewed departure',
        );
        await expectLater(
          foreign.current(),
          throwsA(isA<AuthenticationFailure>()),
        );
        await repo.close();
        owner = ApplicationDatabase(home, sql, restoreAuthority: (_) async {});
        repo = SqliteAccessRepository(owner);
        await repo.start();
        await expectLater(repo.users(), throwsA(isA<AuthenticationFailure>()));
        await repo.login('owner', '468135');
        await repo.changeUser(
          'disable-cashier',
          original,
          'cashier',
          false,
          'Synthetic reviewed departure',
        );
        all = await repo.users();
        expect(all.firstWhere((u) => u.username == 'cashier').active, false);
        final admin = all.firstWhere((u) => u.username == 'owner');
        await expectLater(
          repo.changeUser(
            'disable-last',
            admin,
            'admin',
            false,
            'Synthetic test',
          ),
          throwsA(anything),
        );
        await owner.use((db) async {
          expect(
            (await db
                    .customSelect(
                      "SELECT count(*) AS n FROM auth_events WHERE action='manage_user'",
                    )
                    .getSingle())
                .read<int>('n'),
            1,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_reconciliation').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('SELECT * FROM documents').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_grants').get(),
            isEmpty,
          );
        });
      } finally {
        await repo.close();
        final target = root.resolveSymbolicLinksSync(),
            base = Directory.current.resolveSymbolicLinksSync();
        if (!target.startsWith(
          '$base${Platform.pathSeparator}synthetic_access_',
        ))
          throw StateError('Unsafe cleanup');
        root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'bundled migrations exactly match canonical SQL and data home is independent',
    () async {
      final sql = await bundledMigrations();
      expect(sql, hasLength(12));
      for (var i = 0; i < sql.length; i++) {
        expect(
          sql[i],
          File(
            '../../packages/pos_data/sql/${migrationNames[i]}',
          ).readAsStringSync(),
          reason:
              'Run tools/sync_app_sql.ps1 after a canonical migration change',
        );
      }
      expect(
        windowsDataHome({'LOCALAPPDATA': r'C:\Synthetic\AppData\Local'}).path,
        endsWith('/MunshiPOS'),
      );
      expect(() => windowsDataHome({}), throwsStateError);
      expect(
        () => windowsDataHome({'LOCALAPPDATA': 'relative'}),
        throwsStateError,
      );
    },
  );

  for (final phase in [
    AccountSetupBoundary.beforeCommit,
    AccountSetupBoundary.afterCommit,
  ]) {
    test(
      'actual app resolves ${phase.name} opening intent after restart without a second posting',
      () async {
        final root = Directory.current.createTempSync(
          'synthetic_access_intent_',
        );
        final home = Directory('${root.path}/home'),
            sql = await bundledMigrations();
        var owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async {},
        );
        var access = AccessCubit(
          SqliteAccessRepository(
            owner,
            accountFault: (at) {
              if (at == phase)
                throw StateError('Synthetic uncertain opening response');
            },
          ),
          automaticTimer: false,
        );
        try {
          await access.start();
          await access.setup('owner', 'Synthetic Admin', '468135');
          access.acknowledgeCode();
          await access.login('owner', '468135');
          await access.saveShop('Synthetic shop', '', 'Main', null);
          await access.openAccounts();
          await access.reviewOpeningLimit('2000');
          await access.prepareOpening(
            name: 'JazzCash - Synthetic',
            kind: 'wallet',
            provider: 'JazzCash',
            receiveEnabled: true,
            amount: '1250.50',
            date: '2026-11-01',
            note: 'Synthetic independently checked cutover',
          );
          final original = access.state.openingDraft!;
          await access.postOpening('468135');
          expect(access.state.error, 'openingFailed');
          final journal = AccountRequestJournal(home);
          expect(journal.read()!.command.requestId, original.requestId);
          expect(journal.read()!.json.containsKey('pin'), false);
          await access.close();
          owner = ApplicationDatabase(
            home,
            sql,
            restoreAuthority: (_) async {},
          );
          final repository = SqliteAccessRepository(owner);
          access = AccessCubit(repository, automaticTimer: false);
          await access.start();
          await access.login('owner', '468135');
          await access.openAccounts();
          if (phase == AccountSetupBoundary.beforeCommit) {
            expect(
              access.state.openings!.pending!.requestId,
              original.requestId,
            );
            access.resumeOpening();
            await access.postOpening('468135');
          } else {
            expect(access.state.openings!.pending, isNull);
          }
          expect(
            access.state.openings!.accounts
                .singleWhere((a) => a.kind == 'wallet')
                .expectedPaisa,
            125050,
          );
          expect(journal.read(), isNull);
          await owner.use((db) async {
            expect(
              (await db
                      .customSelect('SELECT count(*) n FROM account_openings')
                      .getSingle())
                  .read<int>('n'),
              1,
            );
            expect(
              (await db
                      .customSelect('SELECT count(*) n FROM money_events')
                      .getSingle())
                  .read<int>('n'),
              0,
            );
            expect(
              await db
                  .customSelect('SELECT * FROM account_setup_reconciliation')
                  .get(),
              isEmpty,
            );
          });
          await access.prepareOpening(
            name: 'Wrong draft',
            kind: 'bank',
            provider: 'Synthetic bank',
            receiveEnabled: false,
            amount: '100',
            date: '2026-11-01',
            note: 'Synthetic discard test',
          );
          final cancelled = access.state.openingDraft!;
          await access.postOpening('111111');
          expect(journal.read(), isNotNull);
          await access.openAccounts();
          await access.cancelOpening('Synthetic wrong draft discarded');
          expect(journal.read(), isNull);
          await expectLater(
            repository.postOpening(cancelled, '468135'),
            throwsA(anything),
          );
          await owner.use((db) async {
            expect(
              (await db
                      .customSelect('SELECT count(*) n FROM account_openings')
                      .getSingle())
                  .read<int>('n'),
              1,
            );
          });
        } finally {
          await access.close();
          final path = root.resolveSymbolicLinksSync(),
              base = Directory.current.resolveSymbolicLinksSync();
          if (!path.startsWith(
            '$base${Platform.pathSeparator}synthetic_access_intent_',
          ))
            throw StateError('Unsafe cleanup');
          root.deleteSync(recursive: true);
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
  test(
    'real app bootstrap, duplicate submit, code rotation/reset and restart',
    () async {
      final dir = Directory.current.createTempSync('synthetic_access_');
      final home = Directory('${dir.path}/home');
      final sql = await bundledMigrations();
      var owner = ApplicationDatabase(
        home,
        sql,
        restoreAuthority: (_) async =>
            throw StateError('No UI restore authority'),
      );
      var repository = SqliteAccessRepository(owner);
      var access = AccessCubit(repository, automaticTimer: false);
      try {
        await access.start();
        expect(access.state.page, AccessPage.setup);
        await Future.wait([
          access.setup('owner', 'Synthetic کریانہ مالک 123', '468135'),
          access.setup('owner', 'Synthetic کریانہ مالک 123', '468135'),
        ]);
        expect(access.state.page, AccessPage.code);
        final originalCode = access.state.code!;
        expect(originalCode, startsWith('MUNSHI-'));
        await owner.use((db) async {
          expect(
            (await db
                    .customSelect('SELECT count(*) n FROM auth_users')
                    .getSingle())
                .read<int>('n'),
            1,
          );
          expect(
            (await db
                    .customSelect('SELECT count(*) n FROM documents')
                    .getSingle())
                .read<int>('n'),
            0,
          );
        });
        access.acknowledgeCode();
        expect(access.state.page, AccessPage.login);
        expect(access.state.code, isNull);
        await access.login('owner', '111111');
        expect(access.state.error, 'loginFailed');
        await access.login('owner', '468135');
        expect(access.state.user!.role, 'admin');
        expect(access.state.user!.name, contains('کریانہ'));
        expect(access.state.page, AccessPage.shopSetup);
        await Future.wait([
          access.saveShop('Synthetic کریانہ 123', '', 'Main register', null),
          access.saveShop('Synthetic کریانہ 123', '', 'Main register', null),
        ]);
        expect(access.state.page, AccessPage.workspace);
        expect(access.state.user!.shop!.cashAccountId, 'cash-drawer');
        await access.openAccounts();
        expect(access.state.openings!.maximumPaisa, null);
        expect(access.state.openings!.accounts.single.openingPaisa, null);
        await access.reviewOpeningLimit('1250.50');
        final cash = access.state.openings!.accounts.single;
        await access.prepareOpening(
          account: cash,
          name: cash.name,
          kind: cash.kind,
          provider: '',
          receiveEnabled: cash.receiveEnabled,
          amount: '1250.50',
          date: '2026-11-01',
          note: 'Synthetic verified cash cutover',
        );
        await access.postOpening('468135');
        expect(access.state.openings!.accounts.single.expectedPaisa, 125050);
        access.showWorkspace();
        await access.rotate('468135');
        expect(access.state.page, AccessPage.code);
        final code = access.state.code!;
        expect(code, isNot(originalCode));
        await access.lock();
        expect(access.state.code, isNull);
        expect(access.state.user, isNull);
        access.showRecovery();
        await access.recover('owner', originalCode, '246802');
        expect(access.state.error, 'recoveryFailed');
        await access.recover('owner', code, '246802');
        expect(access.state.page, AccessPage.login);
        expect(access.state.notice, 'pinReset');
        await access.close();

        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async =>
              throw StateError('No UI restore authority'),
        );
        repository = SqliteAccessRepository(owner);
        access = AccessCubit(repository, automaticTimer: false);
        await access.start();
        expect(access.state.page, AccessPage.login);
        expect(access.state.user, isNull); // Sessions never restore on restart.
        // Stable reset request across restart recovers the committed result.
        access.showRecovery();
        await access.recover('owner', code, '246802');
        expect(access.state.notice, 'pinReset');
        await access.login('owner', '468135');
        expect(access.state.error, 'loginFailed');
        await access.login('owner', '246802');
        expect(access.state.page, AccessPage.workspace);
        await owner.use((db) async {
          expect(
            (await db
                    .customSelect(
                      "SELECT count(*) n FROM auth_events WHERE action='admin_recovery'",
                    )
                    .getSingle())
                .read<int>('n'),
            1,
          );
          expect(
            (await db
                    .customSelect(
                      "SELECT credential_revision n FROM auth_users WHERE id='initial-admin'",
                    )
                    .getSingle())
                .read<int>('n'),
            2,
          );
          expect(
            await db.customSelect('SELECT * FROM auth_reconciliation').get(),
            isEmpty,
          );
          expect(
            await db.customSelect('PRAGMA foreign_key_check').get(),
            isEmpty,
          );
          expect(
            (await db
                    .customSelect('SELECT count(*) n FROM money_events')
                    .getSingle())
                .read<int>('n'),
            0,
          );
          expect(
            (await db
                    .customSelect('SELECT count(*) n FROM shop_configuration')
                    .getSingle())
                .read<int>('n'),
            1,
          );
          expect(
            (await db
                    .customSelect('SELECT count(*) n FROM money_accounts')
                    .getSingle())
                .read<int>('n'),
            1,
          );
          expect(
            (await db
                    .customSelect('SELECT count(*) n FROM account_openings')
                    .getSingle())
                .read<int>('n'),
            1,
          );
          expect(
            await db
                .customSelect('SELECT * FROM shop_setup_reconciliation')
                .get(),
            isEmpty,
          );
        });
        await access.lock();
        final pending = access.login('owner', '246802');
        await access.lock(automatic: true);
        await pending;
        expect(access.state.page, AccessPage.login);
        expect(access.state.user, isNull);
        await expectLater(repository.current(), throwsA(anything));
        await owner.use((db) async {
          expect(
            (await db
                    .customSelect(
                      'SELECT count(*) n FROM auth_sessions WHERE revoked=0',
                    )
                    .getSingle())
                .read<int>('n'),
            0,
          );
        });
        await access.close();
        // An initialized, damaged database never falls back to a new empty one.
        final data = File('${home.path}/current/shop.sqlite');
        data.writeAsStringSync('Synthetic damaged main');
        owner = ApplicationDatabase(
          home,
          sql,
          restoreAuthority: (_) async =>
              throw StateError('No UI restore authority'),
        );
        access = AccessCubit(
          SqliteAccessRepository(owner),
          automaticTimer: false,
        );
        await access.start();
        expect(access.state.page, AccessPage.unavailable);
        expect(data.readAsStringSync(), 'Synthetic damaged main');
        await expectLater(owner.use((_) async => 1), throwsStateError);
      } finally {
        await access.close();
        final target = dir.resolveSymbolicLinksSync();
        final root = Directory.current.resolveSymbolicLinksSync();
        if (!target.startsWith(
          '$root${Platform.pathSeparator}synthetic_access_',
        )) {
          throw StateError('Unsafe synthetic cleanup');
        }
        dir.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
