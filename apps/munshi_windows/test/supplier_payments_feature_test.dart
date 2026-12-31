import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/supplier_payments/supplier_payments_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeSupplierPaymentsRepository implements SupplierPaymentsRepository {
  int supplierBalance = 250000;
  int cashBalance = 500000;
  String? lastActorId;
  SupplierPaymentDraft? lastPosted;

  @override
  Future<List<PayableSupplierOption>> loadSuppliers({
    required String actorId,
  }) async {
    lastActorId = actorId;
    return [
      PayableSupplierOption(
        id: 'sup-1',
        name: 'Synthetic Mills',
        signedBalancePaisa: supplierBalance,
      ),
    ];
  }

  @override
  Future<List<PaymentAccountOption>> loadAccounts({
    required String actorId,
  }) async => [
    PaymentAccountOption(
      id: 'cash',
      name: 'Cash drawer',
      kind: 'cash',
      balancePaisa: cashBalance,
      openShiftId: 'shift:s1',
    ),
  ];

  @override
  Future<SupplierPaymentResult> postPayment(
    SupplierPaymentDraft draft, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastPosted = draft;
    supplierBalance -= draft.amountPaisa;
    cashBalance -= draft.amountPaisa;
    return SupplierPaymentResult(
      documentId: 'supplier_payment:${draft.requestId}',
      amountPaisa: draft.amountPaisa,
      supplierBalanceAfterPaisa: supplierBalance,
      accountBalanceAfterPaisa: cashBalance,
    );
  }
}

void main() {
  testWidgets(
    'Supplier Payments sidebar slot opens feature-scoped UI, reviews balances, and posts with Owner actorId',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final accessRepo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'owner-1',
          'Synthetic Owner',
          'admin',
          shop: ShopProfile('Synthetic Kiryana', '', 'Main register', 'cash'),
        );
      final paymentRepo = _FakeSupplierPaymentsRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, supplierPaymentsRepository: paymentRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('nav-supplier_payments')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-supplier_payments')));
      await tester.pumpAndSettle();

      expect(find.text('Synthetic Mills'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pay-supplier-sup-1')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('supplier-payment-amount')),
        '1000',
      );
      await tester.enterText(
        find.byKey(const ValueKey('supplier-payment-date')),
        '2026-12-27',
      );
      await tester.enterText(
        find.byKey(const ValueKey('supplier-payment-reason')),
        'Partial settlement INV-1001',
      );

      final reviewBtn = find.byKey(
        const ValueKey('supplier-payment-stage-review'),
      );
      await tester.ensureVisible(reviewBtn);
      await tester.tap(reviewBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('supplier-payment-review-panel')),
        findsOneWidget,
      );
      expect(find.textContaining('Rs 1,500'), findsOneWidget);
      expect(find.textContaining('Rs 4,000'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('supplier-payment-confirm')));
      await tester.pumpAndSettle();

      expect(paymentRepo.lastActorId, 'owner-1');
      expect(paymentRepo.lastPosted?.amountPaisa, 100000);
      expect(find.text(S.supplierPaymentSaved), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'SqliteSupplierPaymentsRepository posts via PositiveStockWriter.paySupplier and reconciles cleanly',
    () async {
      final root = Directory.systemTemp.createTempSync('munshi_sup_pay_ui_');
      try {
        final sql = [
          for (final name in migrationNames)
            File('../../packages/pos_data/sql/$name').readAsStringSync(),
        ];
        final owner = ApplicationDatabase(
          Directory('${root.path}/home'),
          sql,
          restoreAuthority: (_) async => throw StateError('Denied'),
        );
        try {
          await owner.start();
          await owner.use((db) async {
            final auth = Authentication(db, AuthRuntime());
            await auth.bootstrap(
              requestId: 'setup-1',
              id: 'owner-1',
              username: 'owner',
              name: 'Shop Owner',
              pin: '468135',
            );
            await db.customStatement(
              "INSERT INTO parties VALUES ('sup-1','supplier','Mills')",
            );
            await db.customStatement(
              "INSERT INTO products VALUES ('rice','Rice','g')",
            );
            await db.customStatement(
              "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
            );
            final writer = PositiveStockWriter(db, (_, _, _) async {});
            await writer.accountOpening(
              requestId: 'open-cash',
              actor: 'owner-1',
              date: '2026-12-27',
              accountId: 'cash',
              amountPaisa: 500000,
            );
            await writer.openShift(
              requestId: 'shift-1',
              actor: 'owner-1',
              date: '2026-12-27',
              accountId: 'cash',
              countedPaisa: 500000,
            );
            final src = await writer.savePurchase(
              requestId: 'src-1',
              actor: 'owner-1',
              date: '2026-12-27',
              supplierId: 'sup-1',
              productId: 'rice',
              quantityBase: 10000,
              totalCostPaisa: 250000,
            );
            await writer.accept(
              requestId: 'acc-1',
              actor: 'owner-1',
              date: '2026-12-27',
              sourceId: src,
              quantityBase: 10000,
            );
          });

          final repo = SqliteSupplierPaymentsRepository(owner);
          final suppliers = await repo.loadSuppliers(actorId: 'owner-1');
          expect(suppliers.single.signedBalancePaisa, 250000);
          final accounts = await repo.loadAccounts(actorId: 'owner-1');
          expect(accounts.single.balancePaisa, 500000);

          final result = await repo.postPayment(
            SupplierPaymentDraft(
              requestId: 'suppay-0001',
              supplierId: 'sup-1',
              supplierName: 'Mills',
              supplierBalanceBeforePaisa: 250000,
              accountId: 'cash',
              accountName: 'Cash drawer',
              accountKind: 'cash',
              accountBalanceBeforePaisa: 500000,
              amountPaisa: 300000, // Overpay Rs 2,500 payable by Rs 500 -> advance -Rs 500
              date: '2026-12-27',
              reason: 'Settlement plus advance',
            ),
            actorId: 'owner-1',
          );
          expect(result.supplierBalanceAfterPaisa, -50000);
          expect(result.accountBalanceAfterPaisa, 200000);

          await owner.use((db) async {
            final bad = await db
                .customSelect('SELECT * FROM operation_reconciliation')
                .get();
            expect(bad, isEmpty);
            final audit = await db
                .customSelect(
                  "SELECT actor_id FROM audit_events WHERE document_id='supplier_payment:suppay-0001'",
                )
                .getSingle();
            expect(audit.read<String>('actor_id'), 'owner-1');
          });

          // T24 (P1-15): Stale draft exceeding live remaining balance (200000)
          // must fail atomically inside the transaction with zero partial rows.
          final countsBefore = await owner.use((db) async => (
            docs: (await db.customSelect('SELECT count(*) n FROM documents').getSingle()).read<int>('n'),
            money: (await db.customSelect('SELECT count(*) n FROM money_events').getSingle()).read<int>('n'),
            parties: (await db.customSelect('SELECT count(*) n FROM party_entries').getSingle()).read<int>('n'),
          ));
          await expectLater(
            () => repo.postPayment(
              SupplierPaymentDraft(
                requestId: 'suppay-stale-0002',
                supplierId: 'sup-1',
                supplierName: 'Mills',
                supplierBalanceBeforePaisa: -50000,
                accountId: 'cash',
                accountName: 'Cash drawer',
                accountKind: 'cash',
                accountBalanceBeforePaisa: 500000, // stale UI snapshot
                amountPaisa: 250000, // > live 200000
                date: '2026-12-27',
                reason: 'Stale double payment',
              ),
              actorId: 'owner-1',
            ),
            throwsA(isA<StateError>()),
          );
          final countsAfter = await owner.use((db) async => (
            docs: (await db.customSelect('SELECT count(*) n FROM documents').getSingle()).read<int>('n'),
            money: (await db.customSelect('SELECT count(*) n FROM money_events').getSingle()).read<int>('n'),
            parties: (await db.customSelect('SELECT count(*) n FROM party_entries').getSingle()).read<int>('n'),
          ));
          expect(countsAfter, countsBefore);
        } finally {
          await owner.dispose();
        }
      } finally {
        root.deleteSync(recursive: true);
      }
    },
  );
}
