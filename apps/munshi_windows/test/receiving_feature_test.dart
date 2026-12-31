import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/receiving/receiving_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/accepted_receiving.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeReceivingRepository implements ReceivingRepository {
  int acceptedSoFar = 0;
  int supplierBalance = 0;
  String? lastActorId;
  AcceptedReceiptReview? lastPosted;

  @override
  Future<List<OpenPurchaseSource>> loadOpenSources({
    required String actorId,
  }) async {
    lastActorId = actorId;
    if (acceptedSoFar >= 10000) return const [];
    return [
      OpenPurchaseSource(
        sourceId: 'purchase_source:src-1',
        supplierId: 'sup-1',
        supplierName: 'Synthetic Mills',
        productId: 'rice',
        productName: 'Rice premium',
        baseUnit: 'g',
        displayUnit: 'kg',
        orderedBase: 10000,
        acceptedBase: acceptedSoFar,
        totalCostPaisa: 250000,
        acceptedCostPaisa: acceptedSoFar == 0 ? 0 : 100000,
        date: '2026-12-27',
        reference: 'INV-1001',
      ),
    ];
  }

  @override
  Future<List<ReceivingAccountOption>> loadAccounts({
    required String actorId,
  }) async => const [
    ReceivingAccountOption(
      id: 'cash',
      name: 'Cash drawer',
      kind: 'cash',
      balancePaisa: 500000,
    ),
  ];

  @override
  Future<AcceptedReceiptReview> prepareReview({
    required String actorId,
    required String requestId,
    required String sourceId,
    required int acceptingBase,
    required String date,
    String note = '',
    int freightPaisa = 0,
    String? freightAccountId,
    String freightDescription = '',
  }) async {
    lastActorId = actorId;
    final cost = cumulativeShare(250000, 10000, acceptedSoFar, acceptingBase);
    return AcceptedReceiptReview(
      requestId: requestId,
      sourceId: sourceId,
      supplierId: 'sup-1',
      supplierName: 'Synthetic Mills',
      productId: 'rice',
      productName: 'Rice premium',
      baseUnit: 'g',
      orderedBase: 10000,
      previouslyAcceptedBase: acceptedSoFar,
      acceptingBase: acceptingBase,
      sourceTotalCostPaisa: 250000,
      expectedCostPaisa: cost,
      supplierBalanceBeforePaisa: supplierBalance,
      date: date,
      note: note,
      freightPaisa: freightPaisa,
      freightAccountId: freightAccountId,
      freightDescription: freightDescription,
    );
  }

  @override
  Future<AcceptedReceiptResult> postReceipt(
    AcceptedReceiptReview review, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastPosted = review;
    acceptedSoFar += review.acceptingBase;
    supplierBalance += review.expectedCostPaisa;
    return AcceptedReceiptResult(
      receiptDocumentId: 'accepted_receipt:${review.requestId}',
      freightExpenseDocumentId: review.freightPaisa > 0
          ? 'paid_expense:${review.requestId}:freight'
          : null,
      acceptedBase: review.acceptingBase,
      acceptedCostPaisa: review.expectedCostPaisa,
      supplierBalanceAfterPaisa: supplierBalance,
      freightPaisa: review.freightPaisa,
    );
  }
}

void main() {
  testWidgets(
    'Receiving sidebar slot opens feature-scoped UI, reviews E-03 separate freight, and posts with Owner actorId',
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
      final receivingRepo = _FakeReceivingRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, receivingRepository: receivingRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      // Sidebar shows Receiving extension item and keeps User Management hidden.
      expect(find.byKey(const ValueKey('nav-receiving')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-receiving')));
      await tester.pumpAndSettle();

      expect(find.text('Rice premium · Synthetic Mills'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('receive-purchase_source:src-1')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('receiving-qty')),
        '4',
      );
      await tester.enterText(
        find.byKey(const ValueKey('receiving-date')),
        '2026-12-27',
      );
      await tester.enterText(
        find.byKey(const ValueKey('receiving-freight-amount')),
        '300',
      );
      await tester.enterText(
        find.byKey(const ValueKey('receiving-freight-desc')),
        'Rickshaw delivery',
      );

      final stageBtn = find.byKey(const ValueKey('receiving-stage-review'));
      await tester.ensureVisible(stageBtn);
      await tester.tap(stageBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('receiving-review-panel')),
        findsOneWidget,
      );
      expect(find.textContaining('Rs 1,000'), findsWidgets);
      expect(find.textContaining('Rs 300'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('receiving-confirm-post')));
      await tester.pumpAndSettle();

      expect(receivingRepo.lastActorId, 'owner-1');
      expect(receivingRepo.lastPosted?.acceptingBase, 4000);
      expect(receivingRepo.lastPosted?.expectedCostPaisa, 100000);
      expect(receivingRepo.lastPosted?.freightPaisa, 30000);
      expect(find.text(S.receivingSaved), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'SqliteReceivingRepository posts accepted receipt and separate E-03 freight through ApplicationDatabase',
    () async {
      final root = Directory.systemTemp.createTempSync('munshi_receiving_ui_');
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
          late final String sourceId;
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
            sourceId = await writer.savePurchase(
              requestId: 'src-1',
              actor: 'owner-1',
              date: '2026-12-27',
              supplierId: 'sup-1',
              productId: 'rice',
              quantityBase: 10000,
              totalCostPaisa: 250000,
            );
          });

          final repo = SqliteReceivingRepository(owner);
          final sources = await repo.loadOpenSources(actorId: 'owner-1');
          expect(sources.length, 1);
          final accounts = await repo.loadAccounts(actorId: 'owner-1');
          expect(accounts.single.id, 'cash');

          final review = await repo.prepareReview(
            actorId: 'owner-1',
            requestId: 'rcpt-1',
            sourceId: sourceId,
            acceptingBase: 4000,
            date: '2026-12-27',
            freightPaisa: 25000,
            freightAccountId: 'cash',
          );
          final result = await repo.postReceipt(review, actorId: 'owner-1');
          expect(result.acceptedCostPaisa, 100000);
          expect(result.supplierBalanceAfterPaisa, 100000);
          expect(result.freightPaisa, 25000);
          expect(result.freightExpenseDocumentId, isNotNull);
        } finally {
          await owner.dispose();
        }
      } finally {
        root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'T24 (P1-5) SqliteReceivingRepository read endpoints fail closed on empty auth_users, blank, unknown, inactive, and cashier actors',
    () async {
      final root = Directory.systemTemp.createTempSync('munshi_recv_auth_t24_');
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
          final repo = SqliteReceivingRepository(owner);
          await expectLater(
            () => repo.loadAccounts(actorId: 'owner-1'),
            throwsA(isA<AuthenticationFailure>()),
          );
          await expectLater(
            () => repo.loadOpenSources(actorId: 'owner-1'),
            throwsA(isA<AuthenticationFailure>()),
          );

          await owner.use((db) async {
            await db.customStatement(
              "INSERT INTO auth_users (id,username,display_name,role,active,credential_revision,algorithm,salt,verifier) "
              "VALUES ('admin-1','admin-1','Owner','admin',1,1,'argon2id-v19-m19456-t2-p1-l32',?,?)",
              ['0' * 32, 'a' * 64],
            );
            await db.customStatement(
              "INSERT INTO auth_users (id,username,display_name,role,active,credential_revision,algorithm,salt,verifier) "
              "VALUES ('cashier-1','cashier-1','Cashier','cashier',1,1,'argon2id-v19-m19456-t2-p1-l32',?,?)",
              ['0' * 32, 'b' * 64],
            );
            await db.customStatement(
              "INSERT INTO auth_users (id,username,display_name,role,active,credential_revision,algorithm,salt,verifier) "
              "VALUES ('inactive-1','inactive-1','Old','admin',0,1,'argon2id-v19-m19456-t2-p1-l32',?,?)",
              ['0' * 32, 'c' * 64],
            );
          });

          for (final bad in ['', '  ', 'ghost', 'cashier-1', 'inactive-1']) {
            await expectLater(
              () => repo.loadAccounts(actorId: bad),
              throwsA(isA<AuthenticationFailure>()),
            );
            await expectLater(
              () => repo.loadOpenSources(actorId: bad),
              throwsA(isA<AuthenticationFailure>()),
            );
          }
          expect(await repo.loadAccounts(actorId: 'admin-1'), isEmpty);
        } finally {
          await owner.dispose();
        }
      } finally {
        root.deleteSync(recursive: true);
      }
    },
  );
}
