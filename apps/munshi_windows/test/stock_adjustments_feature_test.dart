import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/reports/reports_repository.dart';
import 'package:munshi_pos/features/sales/sales_repository.dart';
import 'package:munshi_pos/features/stock_adjustments/stock_adjustments_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/negative_stock.dart';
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
  Future<StockAdjustmentsSnapshot> loadSnapshot({required String actorId}) async =>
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
            "INSERT INTO auth_users "
            "(id, username, display_name, role, active, credential_revision, algorithm, salt, verifier) "
            "VALUES ('owner-1', 'owner-1', 'Owner', 'admin', 1, 1, 'argon2id-v19-m19456-t2-p1-l32', ?, ?)",
            ['0' * 32, 'a' * 64],
          );
          await db.customStatement(
            "INSERT INTO auth_users "
            "(id, username, display_name, role, active, credential_revision, algorithm, salt, verifier) "
            "VALUES ('cashier-1', 'cashier-1', 'Cashier', 'cashier', 1, 1, 'argon2id-v19-m19456-t2-p1-l32', ?, ?)",
            ['0' * 32, 'b' * 64],
          );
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

        // Unauthorized / cashier actor must be rejected with AuthenticationFailure (P0-5, P1-5).
        for (final bad in ['', 'ghost', 'cashier-1']) {
          await expectLater(
            () => repo.loadSnapshot(actorId: bad),
            throwsA(isA<AuthenticationFailure>()),
          );
          await expectLater(
            () => repo.postCountShortage(
              actorId: bad,
              date: '2026-12-31',
              productId: 'p-1',
              countedQuantityBase: 900,
              note: 'Denied',
            ),
            throwsA(isA<AuthenticationFailure>()),
          );
        }

        // Count shortage: 1000 -> 800 (200 g missing => Rs 200 cost).
        await repo.postCountShortage(
          actorId: 'owner-1',
          date: '2026-12-31',
          productId: 'p-1',
          countedQuantityBase: 800,
          note: 'Monthly count',
        );

        // Supplier claim: 100 g damaged (Rs 100 cost) -> credits supplier payable -10000 paisa.
        await repo.postSupplierClaim(
          actorId: 'owner-1',
          date: '2026-12-31',
          supplierId: 's-1',
          productId: 'p-1',
          quantityBase: 100,
          reason: 'damaged',
          claimReference: 'CLM-99',
        );

        final snap = await repo.loadSnapshot(actorId: 'owner-1');
        expect(snap.products.single.quantityBase, 700);
        expect(snap.products.single.valuePaisa, 70000);
        expect(snap.suppliers.single.balancePaisa, -10000);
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

  test(
    'T21 E-02 settlement adjustment flows into recorded_earnings and ReportsRepository (Rs 100 -> Rs 120 = +Rs 20 COGS)',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_e02_t21_');
      final owner = ApplicationDatabase(
        Directory('${root.path}/home'),
        await _loadMigrations(),
        restoreAuthority: (_) async => throw StateError('denied'),
      );
      await owner.start();
      try {
        await owner.use((db) async {
          await db.customStatement(
            "INSERT INTO auth_users "
            "(id, username, display_name, role, active, credential_revision, algorithm, salt, verifier) "
            "VALUES ('owner-1', 'owner-1', 'Owner', 'admin', 1, 1, 'argon2id-v19-m19456-t2-p1-l32', ?, ?)",
            ['0' * 32, 'a' * 64],
          );
          await db.customStatement(
            "INSERT INTO products (id, name, base_unit) VALUES ('p-e02', 'Rice', 'g')",
          );
          await db.customStatement(
            "INSERT INTO parties (id, name, kind) VALUES ('c-1', 'Walk-in', 'customer')",
          );
          await db.customStatement(
            "INSERT INTO parties (id, name, kind) VALUES ('s-1', 'Supplier', 'supplier')",
          );
          final neg = NegativeStockService(db);
          await neg.ensureSchema();
          await neg.recordOversellDeficit(
            requestId: 'def-1',
            actorId: 'owner-1',
            date: '2026-12-30',
            productId: 'p-e02',
            deficitQuantityBase: 1000,
            managerEvidencedProvisionalValuePaisa: 10000,
            evidenceNote: 'Last invoice price Rs 100',
          );
          final writer = PositiveStockWriter(db, (_, _, _) async {});
          final purchaseId = await writer.savePurchase(
            requestId: 'purch-1',
            actor: 'owner-1',
            date: '2026-12-31',
            supplierId: 's-1',
            productId: 'p-e02',
            quantityBase: 1000,
            totalCostPaisa: 12000,
          );
          final rcptDoc = await writer.accept(
            requestId: 'rcpt-1',
            actor: 'owner-1',
            date: '2026-12-31',
            sourceId: purchaseId,
            quantityBase: 1000,
          );
          final outcome = await neg.reconcileReceiptArrival(
            requestId: 'settle-1',
            actorId: 'owner-1',
            date: '2026-12-31',
            receiptDocumentId: rcptDoc,
            productId: 'p-e02',
            receiptQuantityBase: 1000,
            receiptCostPaisa: 12000,
          );
          expect(outcome.totalSettlementAdjustmentPaisa, 2000);

          // Conflicting replay must throw (P1-16).
          await expectLater(
            () => neg.reconcileReceiptArrival(
              requestId: 'settle-1-bad',
              actorId: 'owner-1',
              date: '2026-12-31',
              receiptDocumentId: rcptDoc,
              productId: 'other-product',
              receiptQuantityBase: 1000,
              receiptCostPaisa: 12000,
            ),
            throwsA(isA<StateError>()),
          );

          final viewAdj = (await db
                  .customSelect(
                    'SELECT deficit_settlement_adjustment_paisa FROM recorded_earnings',
                  )
                  .getSingle())
              .read<int>('deficit_settlement_adjustment_paisa');
          expect(viewAdj, 2000);
        });

        final reportsRepo = SqliteReportsRepository(owner);
        final report = await reportsRepo.loadReport(
          actorId: 'owner-1',
          date: '2026-12-31',
        );
        expect(report.earnings.deficitSettlementAdjustmentPaisa, 2000);
        expect(report.earnings.netOperatingPaisa, -2000);

        // POS checkout with allowNegativeStock records oversell deficit cleanly (P0-7).
        final salesRepo = SqliteSalesRepository(owner);
        await salesRepo.checkout(
          const SaleCheckoutRequest(
            requestId: 'pos-neg-1',
            date: '2026-12-31',
            customerId: 'c-1',
            lines: [
              SaleCartLine(
                productId: 'p-e02',
                productName: 'Rice',
                baseUnit: 'g',
                quantityBase: 500,
                unit: 'g',
                ratePaisa: 15000,
              ),
            ],
            paidPaisa: 0,
            allowNegativeStock: true,
            managerEvidencedDeficitValuesPaisa: {'p-e02': 6000},
            negativeStockEvidenceNote: 'Owner approved oversell',
          ),
          actorId: 'owner-1',
        );
        final deficitCount = await owner.use(
          (db) async => (await db
                  .customSelect('SELECT count(*) AS n FROM stock_deficits')
                  .getSingle())
              .read<int>('n'),
        );
        expect(deficitCount, 2);
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );
}
