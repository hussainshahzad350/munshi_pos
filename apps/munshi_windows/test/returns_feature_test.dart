import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/returns/returns_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeReturnsRepository implements ReturnsRepository {
  String? lastActorId;
  ReturnSubmission? lastReturnSub;
  EqualExchangeSubmission? lastExchangeSub;
  RefundSettlementSubmission? lastRefundSub;
  int remainingQty = 2;
  int openRefund = 0;

  @override
  Future<List<ReturnableSaleLine>> loadReturnableLines({
    required String actorId,
  }) async {
    lastActorId = actorId;
    if (remainingQty <= 0) return const [];
    return [
      ReturnableSaleLine(
        saleId: 'sale:s1',
        saleDate: '2026-12-27',
        customerId: 'cust-1',
        customerName: 'Tariq',
        lineNumber: 1,
        productId: 'tea',
        productName: 'Tapal Tea',
        baseUnit: 'pc',
        unit: 'pc',
        soldQuantityBase: 2,
        returnedQuantityBase: 2 - remainingQty,
        amountPaisa: 240000,
        ratePaisa: 120000,
      ),
    ];
  }

  @override
  Future<List<OpenRefundObligation>> loadOpenRefunds({
    required String actorId,
  }) async => openRefund <= 0
      ? const []
      : [
          OpenRefundObligation(
            obligationId: 'sale_return:r1',
            date: '2026-12-27',
            customerId: 'cust-1',
            customerName: 'Tariq',
            originalAmountPaisa: 120000,
            remainingPaisa: openRefund,
          ),
        ];

  @override
  Future<List<RefundAccountOption>> loadRefundAccounts({
    required String actorId,
  }) async => const [
    RefundAccountOption(
      id: 'bank',
      name: 'Meezan Bank',
      kind: 'bank',
      balancePaisa: 500000,
    ),
  ];

  @override
  Future<List<ExchangeProductOption>> loadExchangeProducts({
    required String actorId,
  }) async => const [
    ExchangeProductOption(
      id: 'tea',
      name: 'Tapal Tea',
      baseUnit: 'pc',
      savedRatePaisa: 120000,
      savedUnit: 'pc',
      availableBase: 10,
    ),
    ExchangeProductOption(
      id: 'coffee',
      name: 'Nescafe Jar',
      baseUnit: 'pc',
      savedRatePaisa: 120000,
      savedUnit: 'pc',
      availableBase: 5,
    ),
  ];

  @override
  Future<ReturnResult> postReturn(
    ReturnSubmission submission, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastReturnSub = submission;
    remainingQty -= submission.quantityBase;
    openRefund += 120000;
    return const ReturnResult(
      documentId: 'sale_return:r1',
      creditPaisa: 120000,
      appliedToDuesPaisa: 0,
      refundCreatedPaisa: 120000,
    );
  }

  @override
  Future<EqualExchangeResult> postEqualExchange(
    EqualExchangeSubmission submission, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastExchangeSub = submission;
    remainingQty -= submission.returnQuantityBase;
    return const EqualExchangeResult(
      documentId: 'equal_exchange:ex1',
      returnDocumentId: 'sale_return:ex1:return',
      replacementDocumentId: 'sale:ex1:replacement',
    );
  }

  @override
  Future<RefundSettlementResult> settleRefund(
    RefundSettlementSubmission submission, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastRefundSub = submission;
    openRefund -= submission.amountPaisa;
    return RefundSettlementResult(
      documentId: 'customer_refund:rf1',
      amountPaisa: submission.amountPaisa,
      remainingAfterPaisa: openRefund,
    );
  }
}

void main() {
  testWidgets(
    'Returns sidebar slot posts item return, settles refund, and runs equal exchange with Owner actorId',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 900);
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
      final returnsRepo = _FakeReturnsRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, returnsRepository: returnsRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('nav-returns')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-returns')));
      await tester.pumpAndSettle();

      // 1) Item Return of 1 pc
      await tester.enterText(
        find.byKey(const ValueKey('returns-qty-input')),
        '1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('returns-date-input')),
        '2026-12-27',
      );
      await tester.enterText(
        find.byKey(const ValueKey('returns-reason-input')),
        'Customer changed mind',
      );
      await tester.tap(find.byKey(const ValueKey('returns-post-return')));
      await tester.pumpAndSettle();

      expect(returnsRepo.lastActorId, 'owner-1');
      expect(returnsRepo.lastReturnSub?.quantityBase, 1);
      expect(find.text(S.returnsSaved), findsOneWidget);
      expect(find.byKey(const ValueKey('returns-result-banner')), findsOneWidget);

      // 2) Settle the resulting Rs 1,200 refund obligation via bank
      await tester.tap(find.byKey(const ValueKey('returns-tab-refunds')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('refund-amount-input')),
        '1200',
      );
      await tester.tap(
        find.byKey(const ValueKey('refund-confirmed-checkbox')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('refund-post-action')));
      await tester.pumpAndSettle();

      expect(returnsRepo.lastRefundSub?.amountPaisa, 120000);
      expect(returnsRepo.lastRefundSub?.confirmed, isTrue);
      expect(find.text(S.returnsRefundSaved), findsOneWidget);

      // 3) Equal exchange for the remaining 1 pc -> 1 pc Nescafe Jar @ Rs 1,200
      await tester.tap(find.byKey(const ValueKey('returns-tab-exchange')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('exchange-return-qty')),
        '1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('exchange-replacement-qty')),
        '1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('exchange-replacement-rate')),
        '1200',
      );
      await tester.enterText(
        find.byKey(const ValueKey('exchange-reason-input')),
        'Swapped tea for coffee',
      );
      await tester.tap(find.byKey(const ValueKey('exchange-post-action')));
      await tester.pumpAndSettle();

      expect(returnsRepo.lastExchangeSub?.replacementProductId, 'coffee');
      expect(returnsRepo.lastExchangeSub?.replacementRatePaisa, 120000);
      expect(find.text(S.returnsExchangeSaved), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'SqliteReturnsRepository posts partial return, bank refund payout, and equal exchange with zero reconciliation errors',
    () async {
      final root = Directory.systemTemp.createTempSync('munshi_returns_ui_');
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
          late final String saleId;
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
              "INSERT INTO products VALUES ('coffee','Nescafe Jar','pc')",
            );
            await db.customStatement(
              "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
            );
            await db.customStatement(
              "INSERT INTO money_accounts VALUES ('bank','Meezan Bank','bank',1)",
            );

            final writer = PositiveStockWriter(db, (_, _, _) async {});
            await writer.accountOpening(
              requestId: 'open-cash',
              actor: 'owner-1',
              date: '2026-12-27',
              accountId: 'cash',
              amountPaisa: 100000,
            );
            await writer.accountOpening(
              requestId: 'open-bank',
              actor: 'owner-1',
              date: '2026-12-27',
              accountId: 'bank',
              amountPaisa: 500000,
            );
            final shiftId = await writer.openShift(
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
              valuePaisa: 900000, // Rs 900 / pc cost
            );
            await writer.openingStock(
              requestId: 'st-coffee',
              actor: 'owner-1',
              date: '2026-12-27',
              productId: 'coffee',
              quantityBase: 10,
              valuePaisa: 950000, // Rs 950 / pc cost
            );
            saleId = await writer.sell(
              requestId: 'sale-1',
              actor: 'owner-1',
              date: '2026-12-27',
              customerId: 'cust-1',
              items: [SaleItem('tea', 2, 'pc', 120000)],
              paidPaisa: 240000,
              accountId: 'cash',
              cashTenderPaisa: 240000,
              actualChangePaisa: 0,
              shiftId: shiftId,
            );
          });

          final repo = SqliteReturnsRepository(owner);
          final lines = await repo.loadReturnableLines(actorId: 'owner-1');
          expect(lines, hasLength(1));
          expect(lines.single.remainingQuantityBase, 2);
          final lineNumber = lines.single.lineNumber;

          // 1) Return 1 pc -> paid sale has 0 dues, so full Rs 1,200 becomes refund obligation.
          final ret = await repo.postReturn(
            ReturnSubmission(
              requestId: 'ret-0001',
              date: '2026-12-27',
              saleId: saleId,
              lineNumber: lineNumber,
              quantityBase: 1,
              bucket: 'saleable',
              reason: 'Unopened box return',
            ),
            actorId: 'owner-1',
          );
          expect(ret.creditPaisa, 120000);
          expect(ret.appliedToDuesPaisa, 0);
          expect(ret.refundCreatedPaisa, 120000);

          // 2) Settle the Rs 1,200 refund obligation via confirmed bank payout.
          final refunds = await repo.loadOpenRefunds(actorId: 'owner-1');
          expect(refunds, hasLength(1));
          expect(refunds.single.remainingPaisa, 120000);

          final payout = await repo.settleRefund(
            RefundSettlementSubmission(
              requestId: 'ref-0001',
              date: '2026-12-27',
              obligationId: refunds.single.obligationId,
              amountPaisa: 120000,
              accountId: 'bank',
              confirmed: true,
            ),
            actorId: 'owner-1',
          );
          expect(payout.amountPaisa, 120000);
          expect(payout.remainingAfterPaisa, 0);

          // 3) Equal exchange remaining 1 pc Tea (Rs 1,200) -> 1 pc Coffee (Rs 1,200).
          final exchange = await repo.postEqualExchange(
            EqualExchangeSubmission(
              requestId: 'exch-0001',
              date: '2026-12-27',
              saleId: saleId,
              lineNumber: lineNumber,
              returnQuantityBase: 1,
              bucket: 'quarantine',
              reason: 'Swapped for coffee',
              replacementProductId: 'coffee',
              replacementQuantityBase: 1,
              replacementUnit: 'pc',
              replacementRatePaisa: 120000,
            ),
            actorId: 'owner-1',
          );
          expect(exchange.documentId, 'equal_exchange:exch-0001');

          await owner.use((db) async {
            for (final view in [
              'return_reconciliation',
              'refund_reconciliation',
              'exchange_reconciliation',
              'sale_reconciliation',
              'stock_reconciliation',
            ]) {
              final bad = await db.customSelect('SELECT * FROM $view').get();
              expect(bad, isEmpty, reason: '$view must be empty');
            }
            final audit = await db
                .customSelect(
                  "SELECT actor_id FROM audit_events WHERE document_id='equal_exchange:exch-0001'",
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
