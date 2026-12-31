import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/stock_adjustments/stock_adjustments_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';

import 'access_widget_test.dart' show UiRepository;

Future<List<String>> _loadMigrations() async => [
  for (final name in migrationNames)
    await File('assets/sql/$name').readAsString(),
];

class _FakeStockAdjustmentsRepository implements StockAdjustmentsRepository {
  final List<String> calls = [];

  @override
  Future<StockAdjustmentsSnapshot> loadSnapshot() async =>
      const StockAdjustmentsSnapshot(
        products: [
          StockAdjustmentProduct(
            id: 'p-1',
            name: 'Sugar',
            baseUnit: 'g',
            quantityBase: 1000,
            valuePaisa: 16000,
          ),
        ],
        suppliers: [
          StockAdjustmentSupplier(
            id: 's-1',
            name: 'Mill Foods',
            balancePaisa: 50000,
          ),
        ],
        recentRecords: [],
      );

  @override
  Future<String> postCountShortage({
    required String actorId,
    required String date,
    required String productId,
    required int countedQuantityBase,
    required String note,
  }) async {
    calls.add('count:$actorId:$productId:$countedQuantityBase:$note');
    return 'loss:count-1';
  }

  @override
  Future<String> postSupplierClaim({
    required String actorId,
    required String date,
    required String supplierId,
    required String productId,
    required int quantityBase,
    required String reason,
    required String claimReference,
  }) async {
    calls.add('claim:$actorId:$supplierId:$productId:$quantityBase:$reason:$claimReference');
    return 'loss:claim-1';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'StockAdjustmentsView posts physical count shortage and supplier claim via sidebar slot',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final accessRepo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'owner-1',
          'Owner',
          'admin',
          shop: ShopProfile('Munshi Kiryana', '', 'Main', 'cash'),
        );
      final fakeRepo = _FakeStockAdjustmentsRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, stockAdjustmentsRepository: fakeRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('nav-stock_adjustments')));
      await tester.pumpAndSettle();

      expect(find.text(S.stockAdjustmentsTitle), findsWidgets);

      // Post physical stock-count shortage (800 counted vs 1000 recorded).
      await tester.enterText(
        find.byKey(const ValueKey('stock-adj-counted-input')),
        '800',
      );
      await tester.enterText(
        find.byKey(const ValueKey('stock-adj-note-input')),
        'Shelf audit',
      );
      await tester.tap(find.byKey(const ValueKey('stock-adj-post-count')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('stock-adj-notice')), findsOneWidget);
      expect(fakeRepo.calls, contains('count:owner-1:p-1:800:Shelf audit'));

      // Switch to Supplier claims tab and post a damaged claim.
      await tester.tap(find.byKey(const ValueKey('stock-adj-tab-claim')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('stock-adj-claim-qty-input')),
        '100',
      );
      await tester.enterText(
        find.byKey(const ValueKey('stock-adj-claim-ref-input')),
        'CLM-42',
      );
      await tester.tap(find.byKey(const ValueKey('stock-adj-post-claim')));
      await tester.pumpAndSettle();

      expect(
        fakeRepo.calls,
        contains('claim:owner-1:s-1:p-1:100:damaged:CLM-42'),
      );
    },
  );

  test(
    'SqliteStockAdjustmentsRepository deducts weighted-average stock, records audit events, and reconciles cleanly',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_adj_t18_');
      final owner = ApplicationDatabase(
        Directory('${root.path}/home'),
        await _loadMigrations(),
        restoreAuthority: (_) async => throw StateError('denied'),
      );
      await owner.start();
      try {
        await owner.use((db) async {
          await db.customStatement(
            "INSERT INTO products (id, name, base_unit) VALUES ('p-1', 'Tea', 'g')",
          );
          await db.customStatement(
            "INSERT INTO parties (id, name, kind) VALUES ('s-1', 'Tapal Dist', 'supplier')",
          );
          final writer = PositiveStockWriter(db, (_, _, _) async {});
          await writer.openingStock(
            requestId: 'open-1',
            actor: 'owner-1',
            date: '2026-12-30',
            productId: 'p-1',
            quantityBase: 1000,
            valuePaisa: 100000,
          );
        });

        final repo = SqliteStockAdjustmentsRepository(owner);

        // Count shortage: 1000 -> 800 (200 g missing => Rs 200 cost).
        await repo.postCountShortage(
          actorId: 'owner-1',
          date: '2026-12-31',
          productId: 'p-1',
          countedQuantityBase: 800,
          note: 'Monthly count',
        );

        // Supplier claim: 100 g damaged (Rs 100 cost).
        await repo.postSupplierClaim(
          actorId: 'owner-1',
          date: '2026-12-31',
          supplierId: 's-1',
          productId: 'p-1',
          quantityBase: 100,
          reason: 'damaged',
          claimReference: 'CLM-99',
        );

        final snap = await repo.loadSnapshot();
        expect(snap.products.single.quantityBase, 700);
        expect(snap.products.single.valuePaisa, 70000);
        expect(snap.recentRecords, hasLength(2));

        // Verify reconciliation view has 0 mismatches and audits stamped.
        await owner.use((db) async {
          final mismatches = (await db
                  .customSelect(
                    'SELECT count(*) AS n FROM stock_reconciliation',
                  )
                  .getSingle())
              .read<int>('n');
          expect(mismatches, 0);

          final audits = await db
              .customSelect(
                "SELECT action, actor_id FROM audit_events "
                "WHERE action IN ('physical_count_shortage', 'supplier_claim_recorded')",
              )
              .get();
          expect(audits, hasLength(2));
          for (final a in audits) {
            expect(a.read<String>('actor_id'), 'owner-1');
          }
        });
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );
}
