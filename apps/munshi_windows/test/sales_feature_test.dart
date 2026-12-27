import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/sales/expiry_policy.dart';
import 'package:munshi_pos/features/sales/sales_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/saved_prices.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeSalesRepository implements SalesRepository {
  int customerDues = 0;
  String? lastActorId;
  SaleCheckoutRequest? lastRequest;
  final List<RecentSaleSummary> recent = [];

  final _products = const [
    SellableProduct(
      id: 'tea',
      name: 'Tapal Tea 950g',
      baseUnit: 'pc',
      barcodes: ['896100100001'],
      savedRatePaisa: 120000,
      savedUnit: 'pc',
      availableBase: 10,
      stockValuePaisa: 900000,
    ),
    SellableProduct(
      id: 'milk',
      name: 'Olpers Milk 1L',
      baseUnit: 'pc',
      barcodes: ['896100100002'],
      savedRatePaisa: 30000,
      savedUnit: 'pc',
      availableBase: 12,
      stockValuePaisa: 300000,
      defaultExpiryYearMonth: '2026-12',
    ),
  ];

  @override
  Future<List<SellableProduct>> loadCatalog({
    required String actorId,
    String search = '',
  }) async {
    lastActorId = actorId;
    final needle = search.trim().toLowerCase();
    if (needle.isEmpty) return _products;
    return [
      for (final p in _products)
        if (p.name.toLowerCase().contains(needle) ||
            p.barcodes.any((b) => b == needle))
          p,
    ];
  }

  @override
  Future<SellableProduct?> lookupBarcode({
    required String actorId,
    required String barcode,
  }) async {
    lastActorId = actorId;
    for (final p in _products) {
      if (p.barcodes.contains(barcode.trim())) return p;
    }
    return null;
  }

  @override
  Future<List<SalesCustomerOption>> loadCustomers({
    required String actorId,
  }) async => [
    SalesCustomerOption(
      id: 'cust-1',
      name: 'Walk-in / Tariq',
      duesPaisa: customerDues,
    ),
  ];

  @override
  Future<List<SalesAccountOption>> loadReceivingAccounts({
    required String actorId,
  }) async => const [
    SalesAccountOption(
      id: 'cash',
      name: 'Cash drawer',
      kind: 'cash',
      balancePaisa: 100000,
      openShiftId: 'shift:s1',
    ),
    SalesAccountOption(
      id: 'bank',
      name: 'Meezan Bank',
      kind: 'bank',
      balancePaisa: 500000,
    ),
  ];

  @override
  Future<List<RecentSaleSummary>> loadRecentSales({
    required String actorId,
  }) async => List.unmodifiable(recent);

  @override
  Future<SaleCheckoutResult> checkout(
    SaleCheckoutRequest request, {
    required String actorId,
  }) async {
    lastActorId = actorId;
    lastRequest = request;
    final total = request.totalPaisa;
    final udhaar = total - request.paidPaisa;
    customerDues += udhaar;
    final docId = 'sale:${request.requestId}';
    recent.insert(
      0,
      RecentSaleSummary(
        documentId: docId,
        date: request.date,
        customerName: 'Walk-in / Tariq',
        totalPaisa: total,
        paidPaisa: request.paidPaisa,
      ),
    );
    return SaleCheckoutResult(
      documentId: docId,
      totalPaisa: total,
      paidPaisa: request.paidPaisa,
      udhaarAddedPaisa: udhaar,
      changePaisa: request.actualChangePaisa,
      customerDuesAfterPaisa: customerDues,
      expiryAuditRecorded: (request.expiryAuditNote ?? '').isNotEmpty,
    );
  }
}

void main() {
  group('E-04 month/year expiry policy', () {
    test('interprets YYYY-MM as last day of that month including leap years', () {
      expect(parseMonthYearLastDay('2026-12'), DateTime.utc(2026, 12, 31));
      expect(parseMonthYearLastDay('2026-02'), DateTime.utc(2026, 2, 28));
      expect(parseMonthYearLastDay('2028-02'), DateTime.utc(2028, 2, 29));
      expect(parseMonthYearLastDay('2026-04'), DateTime.utc(2026, 4, 30));
      expect(() => parseMonthYearLastDay('2026-13'), throwsFormatException);
      expect(() => parseMonthYearLastDay('2026-12-31'), throwsFormatException);
    });

    test('flags expired and <=30d expiring items as non-blocking warnings', () {
      final expired = evaluateMonthYearExpiry('2026-11', '2026-12-27');
      expect(expired.status, ExpiryStatus.expired);
      expect(expired.needsWarning, isTrue);
      expect(expired.lastDayIso, '2026-11-30');
      expect(expired.daysRemaining, -27);

      final soon = evaluateMonthYearExpiry('2026-12', '2026-12-27');
      expect(soon.status, ExpiryStatus.expiringSoon);
      expect(soon.needsWarning, isTrue);
      expect(soon.lastDayIso, '2026-12-31');
      expect(soon.daysRemaining, 4);

      final ok = evaluateMonthYearExpiry('2027-02', '2026-12-27');
      expect(ok.status, ExpiryStatus.ok);
      expect(ok.needsWarning, isFalse);

      final none = evaluateMonthYearExpiry(null, '2026-12-27');
      expect(none.status, ExpiryStatus.none);
      expect(none.needsWarning, isFalse);
    });
  });

  testWidgets(
    'Sales sidebar slot supports barcode scan, E-04 non-blocking expiry warning, and Owner Mode checkout without secondary PIN',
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
      final salesRepo = _FakeSalesRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, salesRepository: salesRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('nav-sales')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-users')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('nav-sales')));
      await tester.pumpAndSettle();

      // Set deterministic checkout date so 2026-12 expiry is within 30 days.
      final dateField = find.byKey(const ValueKey('sales-date-input'));
      await tester.ensureVisible(dateField);
      await tester.enterText(dateField, '2026-12-27');
      await tester.pumpAndSettle();

      // 1) Barcode scan adds saved-price product directly to cart.
      final barcodeInput = find.byKey(const ValueKey('sales-barcode-input'));
      await tester.ensureVisible(barcodeInput);
      await tester.enterText(barcodeInput, '896100100001');
      await tester.tap(find.byKey(const ValueKey('sales-barcode-submit')));
      await tester.pumpAndSettle();

      // 2) Select second product (near-expiry 2026-12) and add 2 pc.
      await tester.tap(find.byKey(const ValueKey('sales-select-milk')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('sales-line-qty')), '2');
      await tester.tap(find.byKey(const ValueKey('sales-add-line-confirm')));
      await tester.pumpAndSettle();

      // Verify E-04 non-blocking warning badge & Owner Mode notice are shown.
      expect(find.byKey(const ValueKey('sales-expiry-badge-1')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sales-expiry-owner-notice')),
        findsOneWidget,
      );

      // Total = Rs 1,200 + 2 * Rs 300 = Rs 1,800. Pay Rs 1,000 cash (tender Rs 1,500) + Rs 800 udhaar.
      final paidField = find.byKey(const ValueKey('sales-paid-input'));
      await tester.ensureVisible(paidField);
      await tester.enterText(paidField, '1000');
      await tester.enterText(
        find.byKey(const ValueKey('sales-tender-input')),
        '1500',
      );
      await tester.pumpAndSettle();

      final completeBtn = find.byKey(const ValueKey('sales-complete-checkout'));
      await tester.ensureVisible(completeBtn);
      await tester.tap(completeBtn);
      await tester.pumpAndSettle();

      // Owner Mode checkout proceeds with NO secondary PIN prompt and logs E-04 audit note.
      expect(salesRepo.lastActorId, 'owner-1');
      expect(salesRepo.lastRequest?.totalPaisa, 180000);
      expect(salesRepo.lastRequest?.paidPaisa, 100000);
      expect(salesRepo.lastRequest?.cashTenderPaisa, 150000);
      expect(salesRepo.lastRequest?.actualChangePaisa, 50000);
      expect(
        salesRepo.lastRequest?.expiryAuditNote,
        contains('E-04 Owner Mode'),
      );
      expect(find.text(S.salesSaved), findsOneWidget);
      expect(find.text(S.salesExpiryAuditRecorded), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'SqliteSalesRepository resolves barcodes/saved prices, posts cash+udhaar sale, records E-04 audit note, and reconciles cleanly',
    () async {
      final root = Directory.systemTemp.createTempSync('munshi_sales_ui_');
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
            final session = await auth.login('owner', '468135');

            await db.customStatement(
              "INSERT INTO parties VALUES ('cust-1','customer','Tariq')",
            );
            await db.customStatement(
              "INSERT INTO products VALUES ('rice','Basmati Rice','g')",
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
              requestId: 'stock-1',
              actor: 'owner-1',
              date: '2026-12-27',
              productId: 'rice',
              quantityBase: 10000, // 10 kg
              valuePaisa: 200000, // Rs 200 / kg cost
            );

            final meta = CatalogueMetadata(auth);
            final barcodeCmd = CatalogueCommand(
              'catalogue-00000000000000000000000000000001',
              'barcode',
              '896100199999',
              productId: 'rice',
            );
            await meta.stage(session, barcodeCmd);
            await meta.apply(session, barcodeCmd);

            final prices = SavedPrices(auth);
            final priceCmd = PriceCommand(
              'price-00000000000000000000000000000001',
              'rice',
              28000, // Rs 280 / kg
              'kg',
              'Initial retail price',
              0,
            );
            await prices.stage(session, priceCmd);
            await prices.apply(session, priceCmd);
          });

          final repo = SqliteSalesRepository(owner);
          final scanned = await repo.lookupBarcode(
            actorId: 'owner-1',
            barcode: '896100199999',
          );
          expect(scanned, isNotNull);
          expect(scanned!.id, 'rice');
          expect(scanned.savedRatePaisa, 28000);
          expect(scanned.savedUnit, 'kg');
          expect(scanned.availableBase, 10000);

          final result = await repo.checkout(
            const SaleCheckoutRequest(
              requestId: 'sale-0001',
              date: '2026-12-27',
              customerId: 'cust-1',
              lines: [
                SaleCartLine(
                  productId: 'rice',
                  productName: 'Basmati Rice',
                  baseUnit: 'g',
                  quantityBase: 2000, // 2 kg -> Rs 560
                  unit: 'kg',
                  ratePaisa: 28000,
                  expiryYearMonth: '2026-12',
                ),
              ],
              paidPaisa: 30000, // Rs 300 cash paid, Rs 260 udhaar
              accountId: 'cash',
              cashTenderPaisa: 50000, // Rs 500 tendered -> Rs 200 change
              actualChangePaisa: 20000,
              expiryAuditNote:
                  'E-04 Owner Mode non-blocking expiry checkout: Basmati Rice (rice): expiringSoon 2026-12 (month-end 2026-12-31)',
            ),
            actorId: 'owner-1',
          );

          expect(result.documentId, 'sale:sale-0001');
          expect(result.totalPaisa, 56000);
          expect(result.paidPaisa, 30000);
          expect(result.udhaarAddedPaisa, 26000);
          expect(result.changePaisa, 20000);
          expect(result.customerDuesAfterPaisa, 26000);
          expect(result.expiryAuditRecorded, isTrue);

          final recent = await repo.loadRecentSales(actorId: 'owner-1');
          expect(recent, hasLength(1));
          expect(recent.single.documentId, 'sale:sale-0001');

          await owner.use((db) async {
            final badSale = await db
                .customSelect('SELECT * FROM sale_reconciliation')
                .get();
            expect(badSale, isEmpty);
            final badStock = await db
                .customSelect('SELECT * FROM stock_reconciliation')
                .get();
            expect(badStock, isEmpty);
            final expiryAudit = await db
                .customSelect(
                  "SELECT actor_id, action, reason FROM audit_events "
                  "WHERE document_id='sale:sale-0001' AND action='expiry_owner_override'",
                )
                .getSingle();
            expect(expiryAudit.read<String>('actor_id'), 'owner-1');
            expect(
              expiryAudit.read<String>('reason'),
              contains('2026-12-31'),
            );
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
