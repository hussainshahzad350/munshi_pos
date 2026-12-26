import 'package:pos_data/purchase_source_command.dart';
import 'package:pos_data/supplier_opening.dart';
import 'package:pos_data/supplier_creation.dart';
import 'package:pos_data/stock_loss.dart';
import 'package:pos_data/stock_opening.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/shop_setup.dart';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/catalogue.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/saved_prices.dart';
import 'access_widget_test.dart' show UiRepository;
import 'cleanup_ui_fixture.dart';
import 'restore_ui_fixture.dart';

void main() {
  testWidgets('review purchase source quantity unit and cost', (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('purchase-source-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openPurchaseSource('supplier-1');
    await access.stagePurchaseSource(
      PurchaseSourceCommand(
        requestId: 'purchase-00000000000000000000000000000001',
        supplierId: 'supplier-1',
        supplierName: 'Synthetic supplier',
        productId: 'rice',
        productName: 'Rice premium',
        baseUnit: 'g',
        unit: 'kg',
        quantityText: '10',
        date: '2026-11-12',
        reference: 'Synthetic invoice 1',
        totalCostPaisa: 250000,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/purchase_source_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/purchase_source_review_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'review supplier opening advance and explicit no previous balance',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final access = AccessCubit(
        UiRepository(needsSetup: false),
        automaticTimer: false,
      );
      const key = ValueKey('supplier-opening-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openSupplierOpening('supplier-1');
      await access.stageSupplierOpening(
        SupplierOpeningCommand(
          'supplier-opening-00000000000000000000000000000001',
          'supplier-1',
          'Synthetic Ahmed Traders',
          'advance',
          200000,
          '2026-11-07',
          'Synthetic signed supplier statement',
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/supplier_opening_review.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/supplier_opening_review_dark.png'),
      );
      await access.dismissSupplierOpening();
      await access.stageSupplierOpening(
        SupplierOpeningCommand(
          'supplier-opening-00000000000000000000000000000002',
          'supplier-1',
          'Synthetic Ahmed Traders',
          'balanced',
          0,
          '2026-11-07',
          'Synthetic confirmed no prior balance',
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/supplier_opening_zero_dark.png'),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'review supplier identity and saved acknowledgement in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final access = AccessCubit(
        UiRepository(needsSetup: false),
        automaticTimer: false,
      );
      const key = ValueKey('supplier-create-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openSupplierForm();
      await access.stageSupplier(
        SupplierCommand(
          'supplier-00000000000000000000000000000001',
          'Synthetic Ahmed Traders',
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/supplier_create_review.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/supplier_create_review_dark.png'),
      );
      await access.saveSupplier();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/supplier_create_saved_dark.png'),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('review supplier payable advance and accepted sources', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('supplier-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openSuppliers();
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/suppliers_light.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/suppliers_dark.png'),
    );
    await access.openSupplier('supplier-1');
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/supplier_account_dark.png'),
    );
    await access.openSupplierPurchase('supplier-1', 'purchase_source:one');
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/supplier_receipts_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'review loss cost and remaining stock with separate unit and PIN',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final cubit = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('loss-stock-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: cubit),
        ),
      );
      await tester.pumpAndSettle();
      await cubit.login('owner', '468135');
      await cubit.openStockLoss('rice');
      await cubit.stageStockLoss(
        StockLossInput(
          'stock-loss-00000000000000000000000000000001',
          'rice',
          '0.5',
          'kg',
          '2026-11-07',
          'damaged',
          'Synthetic counted damaged goods',
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/stock_loss_review.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/stock_loss_review_dark.png'),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('review exact opening stock with distinct unit and fresh PIN', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = UiRepository(needsSetup: false);
    final cubit = AccessCubit(repo, automaticTimer: false);
    const key = ValueKey('opening-stock-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: cubit),
      ),
    );
    await tester.pumpAndSettle();
    await cubit.login('owner', '468135');
    await cubit.openStockOpening('rice');
    await cubit.stageStockOpening(
      StockOpeningCommand(
        'stock-opening-00000000000000000000000000000001',
        'rice',
        'Rice premium',
        'g',
        '2',
        'kg',
        50000,
        '2026-11-07',
        'Synthetic invoice and counted at cutover',
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/stock_opening_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/stock_opening_review_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('review stock quantities cost and sources', (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('stock-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openStock('rice');
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/stock_review_light.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/stock_review_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('review separate saved price units and immutable history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = UiRepository(needsSetup: false);
    repo.priceCurrent = const PriceEntry(
      'old',
      'rice',
      'Rice premium',
      'g',
      1,
      null,
      null,
      25000,
      'kg',
      'admin',
      'Initial price',
      1793620800000,
    );
    repo.priceHistory = [repo.priceCurrent!];
    final access = AccessCubit(repo, automaticTimer: false);
    const key = ValueKey('price-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openPrices(const CatalogueItem('rice', 'Rice premium', 'g'));
    await tester.pumpAndSettle();
    await access.stagePrice(
      PriceCommand(
        'price-00000000000000000000000000000001',
        'rice',
        27,
        'g',
        'Explicit rate per gram',
        1,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/saved_price_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/saved_price_review_dark.png'),
    );
    await access.applyPrice();
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/saved_price_complete_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('review optional template and retained measurement reference', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('template-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openProduct();
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.optionalTemplate));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_template_options.png'),
    );
    await access.stageProduct(
      ProductCommand(
        'product-00000000000000000000000000000009',
        'Edited rice — sealed bag 25 kg',
        'pc',
        templateId: 'loose-weight',
        templateRevision: 1,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_template_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_template_review_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('review exact barcode link in both themes', (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('metadata-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openMetadata(const CatalogueItem('oil', 'Oil 1 L', 'pc'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/catalogue_metadata_form.png'),
    );
    await access.stageMetadata(
      CatalogueCommand(
        'catalogue-00000000000000000000000000000001',
        'barcode',
        '0000123456789',
        productId: 'oil',
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/barcode_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/barcode_review_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('review product draft and exact saved result', (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('product-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openProduct();
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_form.png'),
    );
    await access.stageProduct(
      ProductCommand(
        'product-00000000000000000000000000000001',
        'Rice premium — sealed bag 25 kg',
        'pc',
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_review_dark.png'),
    );
    await access.saveProduct();
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/product_saved_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('review catalogue base units in light and dark', (tester) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final access = AccessCubit(
      UiRepository(needsSetup: false),
      automaticTimer: false,
    );
    const key = ValueKey('catalogue-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openCatalogue();
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/catalogue_light.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/catalogue_dark.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('review protected restore and saved result in both themes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final review = (await tester.runAsync(restoreUiReview))!;
    final repo = UiRepository(needsSetup: false)..restoreFixture = review;
    final access = AccessCubit(repo, automaticTimer: false);
    const key = ValueKey('restore-render');
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MunshiApp(access: access),
      ),
    );
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openRestore();
    await access.reviewRestore(review.candidatePath, review.reason);
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/protected_restore_review.png'),
    );
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/protected_restore_dark.png'),
    );
    await access.applyRestore('468135');
    await access.login('owner', '468135');
    await access.openRestore();
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(key),
      matchesGoldenFile('goldens/protected_restore_outcome.png'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  setUpAll(() async {
    if (!Platform.isWindows) return;
    // Use the installed Windows system font for review; never bundle its files.
    final font = FontLoader('Segoe UI')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('C:/Windows/Fonts/segoeui.ttf').readAsBytesSync(),
          ),
        ),
      );
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets(
    'review exact approved local cleanup and completion',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final plan = (await tester.runAsync(cleanupUiPlan))!,
          repo = UiRepository(needsSetup: false);
      repo.cleanupFixture = plan;
      final access = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('cleanup-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.reviewCleanup(2, 30);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_cleanup_review.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_cleanup_dark.png'),
      );
      await access.applyCleanup('468135');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_cleanup_complete.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review non-destructive retention proposal in both themes',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('retention-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openRetention();
      await tester.pumpAndSettle();
      final select = find.byType(DropdownButtonFormField<int>).first;
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text('2').last);
      await tester.pumpAndSettle();
      await access.previewRetention(2, 30);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/retention_preview_light.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/retention_preview_dark.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review destination configuration and unavailable media without certification claims',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('external-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openBackups();
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.external));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/external_backup_settings.png'),
      );
      repo.externalBackupStatus = const ExternalBackupStatus(
        enabled: true,
        revision: 1,
        phase: 'unavailable',
        destination: r'F:\Synthetic\MunshiBackups-synthetic',
        lastSuccessUtc: '2026-11-01T10:00:00.000Z',
      );
      access.checkIdle();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/external_backup_unavailable.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/external_backup_dark.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review automatic backup settings and failure status',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('schedule-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openBackups();
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.schedule));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/backup_schedule_settings.png'),
      );
      repo.automaticBackupStatus = const BackupScheduleStatus(
        enabled: true,
        intervalMinutes: 30,
        revision: 1,
        phase: 'failed',
        nextDueUtc: '2026-11-01T10:01:00.000Z',
      );
      access.checkIdle();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/backup_schedule_failed.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/backup_schedule_dark.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review local backup states with separate-drive limitation',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final session = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('backup-render');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: session),
        ),
      );
      await tester.pumpAndSettle();
      await session.login('owner', '468135');
      await session.openBackups();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_backup_empty.png'),
      );
      await session.createBackup();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_backup_verified.png'),
      );
      repo.localBackups = LocalBackupStatus(
        repo.localBackups.location,
        lastVerifiedUtc: repo.localBackups.lastVerifiedUtc,
        lastAttemptUtc: '2026-11-01T11:00:00.000Z',
        verifiedCount: 1,
        failedCount: 1,
      );
      await session.openBackups();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_backup_failed.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/local_backup_dark.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review Admin user list, creation and access consequences',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final access = AccessCubit(
        UiRepository(needsSetup: false),
        automaticTimer: false,
      );
      const key = ValueKey('visual-users');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openUsers();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/users_list.png'),
      );
      await tester.tap(find.widgetWithText(FilledButton, S.addUser));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/user_create.png'),
      );
      await tester.tap(find.text(S.backUsers));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, S.editAccess));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/user_access_review.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/user_access_dark.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review setup in both themes using the Windows system font',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final access = AccessCubit(UiRepository(), automaticTimer: false);
      const key = ValueKey('visual-surface');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/setup_light.png'),
      );
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/setup_dark.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows, // Installed Windows Segoe UI font required.
  );
  testWidgets(
    'review first-run shop identity form and saved identity',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'admin',
          'Synthetic Admin',
          'admin',
          needsShopSetup: true,
        );
      final access = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('visual-surface');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/shop_setup_light.png'),
      );
      await access.saveShop('Synthetic کریانہ 123', '', 'Main register', null);
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/shop_workspace.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review original account setup and exact monetary formatting',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'admin',
          'Synthetic Admin',
          'admin',
          shop: ShopProfile('Synthetic shop', '', 'Main', 'cash-drawer'),
        )
        ..openingMaximum = null;
      final access = AccessCubit(repo, automaticTimer: false);
      const key = ValueKey('visual-surface');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openAccounts();
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/accounts_limit_required.png'),
      );
      await access.reviewOpeningLimit('2000');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/accounts_unentered.png'),
      );
      final cash = access.state.openings!.accounts.single;
      await access.prepareOpening(
        account: cash,
        name: cash.name,
        kind: cash.kind,
        provider: '',
        receiveEnabled: true,
        amount: '1250.50',
        date: '2026-11-01',
        note: 'Synthetic verified drawer count',
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/account_opening_review.png'),
      );
      await access.postOpening('468135');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/accounts_posted.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
  testWidgets(
    'review Unicode name and unlock using the Windows system font',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final access = AccessCubit(
        UiRepository(needsSetup: false),
        automaticTimer: false,
      );
      const key = ValueKey('visual-surface');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MunshiApp(access: access),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/unlock_light.png'),
      );
      await access.login('owner', '468135');
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/unicode_workspace.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows, // Installed Windows Segoe UI font required.
  );
}
