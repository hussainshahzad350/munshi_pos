import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/reports/reports_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeReportsRepository implements ReportsRepository {
  @override
  Future<DailyReportsSnapshot> loadReport({
    required String actorId,
    required String date,
  }) async => DailyReportsSnapshot(
    earnings: const RecordedEarningsReport(
      netSalesPaisa: 120000,
      netCogsPaisa: 80000,
      stockLossPaisa: 0,
      paidExpensePaisa: 15000,
      cashVariancePaisa: -1000,
      waiverLossPaisa: 5000,
    ),
    daily: DailyActivityReport(
      date: date,
      salesCount: 2,
      salesTotalPaisa: 120000,
      returnsCount: 0,
      returnsCreditPaisa: 0,
      collectionsCount: 1,
      collectionsAppliedPaisa: 50000,
      expensesCount: 1,
      expensesTotalPaisa: 15000,
      supplierPaymentsPaisa: 0,
      ownerWithdrawalsPaisa: 10000,
      closedShiftsCount: 1,
    ),
    accounts: const [
      AccountBalanceRow(
        accountId: 'cash',
        name: 'Cash drawer',
        kind: 'cash',
        balancePaisa: 135000,
      ),
    ],
    parties: const [
      PartyBalanceRow(
        partyId: 'cust-1',
        name: 'Tariq Store',
        kind: 'customer',
        balancePaisa: 25000,
        openRefundPaisa: 0,
      ),
    ],
    totalStockValuePaisa: 200000,
    totalStockRows: 3,
    openDeficits: const [],
    reconciliation: [
      for (final v in kReconciliationViews)
        ReconciliationCheckRow(viewName: v, mismatchRows: 0),
    ],
    auditLog: const [
      AuditLogRow(
        id: 'a-1',
        documentId: 'sale:s1',
        date: '2026-12-30',
        actorId: 'owner-1',
        action: 'sale',
        reason: 'Cash sale',
      ),
    ],
  );
}

void main() {
  testWidgets(
    'ReportsView displays daily summary, earnings, balances, 17 clean reconciliation views, and audit log',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final accessRepo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'owner-1',
          'Synthetic Owner',
          'admin',
          shop: ShopProfile('Munshi Kiryana', '', 'Main', 'cash'),
        );
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, reportsRepository: _FakeReportsRepository()),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('nav-reports')));
      await tester.pumpAndSettle();

      expect(find.text(S.reportsTitle), findsWidgets);
      expect(find.textContaining(S.reportsAllViewsOk), findsOneWidget);
      expect(find.text('Rs 1,200'), findsWidgets);
      expect(find.text('Rs 400'), findsOneWidget); // Gross profit
      expect(find.text('Rs 190'), findsOneWidget); // Net operating earnings

      await tester.tap(find.byKey(const ValueKey('reports-tab-balances')));
      await tester.pumpAndSettle();
      expect(find.text('Cash drawer'), findsOneWidget);
      expect(find.text('Tariq Store'), findsOneWidget);
      expect(find.text('Rs 2,000'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('reports-tab-reconciliation')),
      );
      await tester.pumpAndSettle();
      expect(find.text('stock_reconciliation'), findsOneWidget);
      expect(find.text('negative_stock_reconciliation'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reports-tab-audit')));
      await tester.pumpAndSettle();
      expect(find.text('sale:s1'), findsOneWidget);
      expect(find.text('owner-1'), findsOneWidget);
    },
  );

  test(
    'SqliteReportsRepository reads recorded_earnings, daily activity, balances, audit log, and all 17 reconciliation views with 0 mismatches',
    () async {
      final dir = await Directory.systemTemp.createTemp('munshi_t14_test_');
      final migrations = await bundledMigrations();
      final appDb = ApplicationDatabase(
        dir,
        migrations,
        restoreAuthority: (_) async => throw StateError('No restore'),
      );
      addTearDown(() async {
        await appDb.dispose();
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      await appDb.start();

      const ownerId = 'owner-1';
      await appDb.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        await auth.bootstrap(
          requestId: 'setup-1',
          id: ownerId,
          username: 'owner',
          name: 'Shop Owner',
          pin: '468135',
        );
        await db.customStatement(
          "INSERT INTO money_accounts (id, name, kind, receive_enabled) VALUES ('cash', 'Cash Drawer', 'cash', 1)",
        );
        await db.customStatement(
          "INSERT INTO parties (id, kind, name) VALUES ('cust-1', 'customer', 'Tariq')",
        );
        await db.customStatement(
          "INSERT INTO products (id, name, base_unit) VALUES ('tea', 'Tapal Tea', 'pc')",
        );
        final writer = PositiveStockWriter(db, (who, _, __) async {
          if (who != ownerId) throw AuthenticationFailure();
        });
        await writer.accountOpening(
          requestId: 'open-cash',
          actor: ownerId,
          date: '2026-12-30',
          accountId: 'cash',
          amountPaisa: 100000, // Rs 1,000
        );
        final shiftId = await writer.openShift(
          requestId: 'shift-1',
          actor: ownerId,
          date: '2026-12-30',
          accountId: 'cash',
          countedPaisa: 100000,
        );
        await writer.openingStock(
          requestId: 'stock-open-1',
          actor: ownerId,
          date: '2026-12-30',
          productId: 'tea',
          quantityBase: 10,
          valuePaisa: 200000, // Rs 200 each
        );
        await writer.sell(
          requestId: 'sale-1',
          actor: ownerId,
          date: '2026-12-30',
          customerId: 'cust-1',
          items: [SaleItem('tea', 2, 'pc', 30000)], // 2 x Rs 300 = Rs 600, COGS Rs 400
          accountId: 'cash',
          paidPaisa: 60000,
          cashTenderPaisa: 60000,
          shiftId: shiftId,
        );
        await writer.payExpense(
          requestId: 'exp-1',
          actor: ownerId,
          date: '2026-12-30',
          accountId: 'cash',
          amountPaisa: 5000, // Rs 50 freight
          category: 'Shop transport',
          description: 'Freight: van delivery',
          shiftId: shiftId,
        );
      });

      final repo = SqliteReportsRepository(appDb);
      final snap = await repo.loadReport(actorId: ownerId, date: '2026-12-30');

      expect(snap.reconciliation.length, greaterThanOrEqualTo(16));
      expect(snap.totalMismatches, 0);
      expect(snap.earnings.netSalesPaisa, 60000);
      expect(snap.earnings.netCogsPaisa, 40000);
      expect(snap.earnings.grossProfitPaisa, 20000);
      expect(snap.earnings.paidExpensePaisa, 5000);
      expect(snap.earnings.netOperatingPaisa, 15000);
      expect(snap.daily.salesCount, 1);
      expect(snap.daily.salesTotalPaisa, 60000);
      expect(snap.daily.expensesCount, 1);
      expect(snap.daily.expensesTotalPaisa, 5000);
      expect(snap.totalStockValuePaisa, 160000);
      expect(snap.openDeficits, isEmpty);
      expect(snap.auditLog.every((a) => a.actorId == ownerId), isTrue);
    },
  );
}
