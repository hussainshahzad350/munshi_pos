import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/customers/customers_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeCustomersRepository implements CustomersRepository {
  int dues = 150000; // Rs 1,500
  String? lastActorId;
  CollectionSubmission? lastCollection;
  WaiverSubmission? lastWaiver;
  final List<CustomerLedgerEntry> entries = [
    const CustomerLedgerEntry(
      documentId: 'sale:s1',
      date: '2026-12-27',
      role: 'charge',
      amountPaisa: 150000,
      reason: 'Credit sale',
    ),
  ];

  @override
  Future<List<CustomerSummary>> loadCustomers({
    required String actorId,
    String search = '',
  }) async {
    lastActorId = actorId;
    return [
      CustomerSummary(
        id: 'cust-1',
        name: 'Tariq General Store',
        duesPaisa: dues,
        openRefundPaisa: 0,
      ),
    ];
  }

  @override
  Future<List<CustomerLedgerEntry>> loadCustomerLedger({
    required String actorId,
    required String customerId,
  }) async => List.unmodifiable(entries);

  @override
  Future<List<CustomerAccountOption>> loadReceivingAccounts({
    required String actorId,
  }) async => const [
    CustomerAccountOption(
      id: 'cash',
      name: 'Cash drawer',
      kind: 'cash',
      balancePaisa: 100000,
      openShiftId: 'shift_open:s1',
    ),
    CustomerAccountOption(
      id: 'bank',
      name: 'Meezan Bank',
      kind: 'bank',
      balancePaisa: 500000,
    ),
  ];

  @override
  Future<CollectionResult> postCollection(
    CollectionSubmission submission, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastCollection = submission;
    final retained = submission.tenderPaisa - submission.actualChangePaisa;
    final applied = retained <= dues ? retained : dues;
    dues -= applied;
    entries.insert(
      0,
      CustomerLedgerEntry(
        documentId: 'customer_collection:${submission.requestId}',
        date: submission.date,
        role: 'receipt',
        amountPaisa: -applied,
        reason: submission.reference,
      ),
    );
    return CollectionResult(
      documentId: 'customer_collection:${submission.requestId}',
      retainedPaisa: retained,
      appliedPaisa: applied,
      refundCreatedPaisa: retained - applied,
      duesAfterPaisa: dues,
    );
  }

  @override
  Future<WaiverResult> postWaiver(
    WaiverSubmission submission, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastWaiver = submission;
    dues -= submission.amountPaisa;
    entries.insert(
      0,
      CustomerLedgerEntry(
        documentId: 'customer_waiver:${submission.requestId}',
        date: submission.date,
        role: 'waiver',
        amountPaisa: -submission.amountPaisa,
        reason: submission.reason,
      ),
    );
    return WaiverResult(
      documentId: 'customer_waiver:${submission.requestId}',
      amountPaisa: submission.amountPaisa,
      duesAfterPaisa: dues,
    );
  }
}

void main() {
  testWidgets(
    'Customers sidebar slot displays Udhaar ledger, posts cash collection, and posts noncash waiver with Owner actorId',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 1000);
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
      final customersRepo = _FakeCustomersRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, customersRepository: customersRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('nav-customers')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-customers')));
      await tester.pumpAndSettle();

      expect(find.text('Tariq General Store'), findsOneWidget);
      expect(find.textContaining('Rs 1,500'), findsWidgets);

      // 1) Collect Rs 1,000 cash (tender Rs 1,200, change Rs 200) -> dues become Rs 500
      await tester.enterText(
        find.byKey(const ValueKey('customers-tender-input')),
        '1200',
      );
      await tester.enterText(
        find.byKey(const ValueKey('customers-change-input')),
        '200',
      );
      await tester.enterText(
        find.byKey(const ValueKey('customers-date-input')),
        '2026-12-27',
      );
      await tester.enterText(
        find.byKey(const ValueKey('customers-reference-input')),
        'Cash installment',
      );
      await tester.tap(find.byKey(const ValueKey('customers-post-collection')));
      await tester.pumpAndSettle();

      expect(customersRepo.lastActorId, 'owner-1');
      expect(customersRepo.lastCollection?.tenderPaisa, 120000);
      expect(customersRepo.lastCollection?.actualChangePaisa, 20000);
      expect(find.text(S.customersCollectionSaved), findsOneWidget);
      expect(
        find.byKey(const ValueKey('customers-collection-banner')),
        findsOneWidget,
      );

      // 2) Waive remaining Rs 500 as noncash write-off -> dues become Rs 0
      final waiverAmount = find.byKey(const ValueKey('customers-waiver-amount'));
      await tester.ensureVisible(waiverAmount);
      await tester.enterText(waiverAmount, '500');
      await tester.enterText(
        find.byKey(const ValueKey('customers-waiver-reason')),
        'Goodwill settlement write-off',
      );
      final waiverBtn = find.byKey(const ValueKey('customers-post-waiver'));
      await tester.ensureVisible(waiverBtn);
      await tester.tap(waiverBtn);
      await tester.pumpAndSettle();

      expect(customersRepo.lastWaiver?.amountPaisa, 50000);
      expect(find.text(S.customersWaiverSaved), findsOneWidget);
      expect(
        find.byKey(const ValueKey('customers-waiver-banner')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'SqliteCustomersRepository reads ledger, posts cash collection & noncash waiver, and reconciles cleanly',
    () async {
      final root = Directory.systemTemp.createTempSync('munshi_customers_ui_');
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
              "INSERT INTO parties VALUES ('cust-1','customer','Tariq')",
            );
            await db.customStatement(
              "INSERT INTO products VALUES ('tea','Tapal Tea','pc')",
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
              amountPaisa: 100000,
            );
            await writer.openShift(
              requestId: 'shift-1',
              actor: 'owner-1',
              date: '2026-12-27',
              accountId: 'cash',
              countedPaisa: 100000,
            );
            await writer.openingStock(
              requestId: 'st-tea',
              actor: 'owner-1',
              date: '2026-12-27',
              productId: 'tea',
              quantityBase: 10,
              valuePaisa: 900000,
            );
            // Credit sale of Rs 1,200 (0 paid -> Rs 1,200 udhaar)
            await writer.sell(
              requestId: 'sale-1',
              actor: 'owner-1',
              date: '2026-12-27',
              customerId: 'cust-1',
              items: [SaleItem('tea', 1, 'pc', 120000)],
              paidPaisa: 0,
            );
          });

          final repo = SqliteCustomersRepository(owner);
          final list = await repo.loadCustomers(actorId: 'owner-1');
          expect(list, hasLength(1));
          expect(list.single.duesPaisa, 120000);

          // 1) Collect Rs 800 cash (tender Rs 1,000, change Rs 200) -> Rs 400 remaining
          final col = await repo.postCollection(
            const CollectionSubmission(
              requestId: 'col-0001',
              date: '2026-12-27',
              customerId: 'cust-1',
              accountId: 'cash',
              tenderPaisa: 100000,
              actualChangePaisa: 20000,
              reference: 'Partial udhaar payment',
            ),
            actorId: 'owner-1',
          );
          expect(col.retainedPaisa, 80000);
          expect(col.appliedPaisa, 80000);
          expect(col.refundCreatedPaisa, 0);
          expect(col.duesAfterPaisa, 40000);

          // 2) Waive Rs 150 noncash -> Rs 250 remaining
          final waiver = await repo.postWaiver(
            const WaiverSubmission(
              requestId: 'waiv-0001',
              date: '2026-12-27',
              customerId: 'cust-1',
              amountPaisa: 15000,
              reason: 'Damaged bag goodwill allowance',
            ),
            actorId: 'owner-1',
          );
          expect(waiver.amountPaisa, 15000);
          expect(waiver.duesAfterPaisa, 25000);

          // 3) Ledger now has 3 immutable entries: charge (+1200), receipt (-800), waiver (-150)
          final ledger = await repo.loadCustomerLedger(
            actorId: 'owner-1',
            customerId: 'cust-1',
          );
          expect(ledger, hasLength(3));
          expect(
            ledger.map((e) => e.role).toSet(),
            containsAll({'charge', 'receipt', 'waiver'}),
          );

          await owner.use((db) async {
            for (final view in [
              'collection_reconciliation',
              'waiver_reconciliation',
              'sale_reconciliation',
              'stock_reconciliation',
            ]) {
              final bad = await db.customSelect('SELECT * FROM $view').get();
              expect(bad, isEmpty, reason: '$view must be empty');
            }
            final audit = await db
                .customSelect(
                  "SELECT actor_id FROM audit_events WHERE document_id='customer_waiver:waiv-0001'",
                )
                .getSingle();
            expect(audit.read<String>('actor_id'), 'owner-1');
          });
        } finally {
          await owner.dispose();
        }
      } finally {
        root.deleteSync(recursive: true);
      }
    },
  );
}
