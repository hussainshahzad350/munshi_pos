import 'package:pos_data/purchase_sources.dart';
import 'package:pos_data/purchase_source_command.dart';
import 'package:pos_data/supplier_opening.dart';
import 'package:pos_data/supplier_creation.dart';
import 'package:pos_data/suppliers.dart';
import 'package:pos_data/stock_loss.dart';
import 'package:pos_data/stock_opening.dart';
import 'package:pos_data/stock_review.dart';
import 'dart:async';
import 'package:pos_data/catalogue.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/saved_prices.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/shop_setup.dart';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/user_management.dart';
import 'package:pos_data/local_backups.dart';
import 'cleanup_ui_fixture.dart';
import 'restore_ui_fixture.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/recovery.dart';
import 'dart:io';
import 'package:pos_data/appearance.dart';

class TrackedAppearance extends AppearanceStore {
  Future<void>? pending;
  TrackedAppearance(super.home);
  @override
  Future<void> save(bool dark) => pending = super.save(dark);
}

/// UI-only test double; real SQLite/Argon2id is exercised in access_database_test.
class UiRepository implements AccessRepository {
  PendingPurchaseSource? purchaseSourcePending;
  int sourceSaves = 0;
  @override
  Future<PurchaseSourceFlow> purchaseSource(
    String supplierId,
    String search,
    String? afterId,
  ) async => PurchaseSourceFlow(
    sampleSupplier,
    CataloguePage([const CatalogueItem('rice', 'Rice premium', 'g')], null),
    purchaseSourcePending,
  );
  @override
  Future<void> stagePurchaseSource(PurchaseSourceCommand command) async {
    purchaseSourcePending = PendingPurchaseSource(command, false);
  }

  @override
  Future<void> savePurchaseSource(PurchaseSourceCommand command) async {
    sourceSaves++;
    purchaseSourcePending = PendingPurchaseSource(command, true);
  }

  @override
  Future<void> dismissPurchaseSource(
    PurchaseSourceCommand command,
    bool saved,
  ) async {
    purchaseSourcePending = null;
  }

  PendingSupplierOpening? supplierOpeningPending;
  final Map<String, int> supplierOpeningLimits = {
    'admin': 200000,
    'manager': 100000,
  };
  int supplierOpeningPosts = 0;
  @override
  Future<SupplierOpeningFlow> supplierOpening(String supplierId) async =>
      SupplierOpeningFlow(
        SupplierItem(
          supplierId,
          'Synthetic Ahmed Traders',
          supplierOpeningPending?.saved == true
              ? supplierOpeningPending!.command.amountPaisa
              : 0,
        ),
        supplierOpeningLimits,
        supplierOpeningPending,
        supplierOpeningPending?.saved == true,
      );
  @override
  Future<void> reviewSupplierOpeningLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) async {
    supplierOpeningLimits[role] = maximumPaisa;
  }

  @override
  Future<void> stageSupplierOpening(SupplierOpeningCommand command) async {
    supplierOpeningPending = PendingSupplierOpening(command, false);
  }

  @override
  Future<void> applySupplierOpening(
    SupplierOpeningCommand command,
    String pin,
  ) async {
    if (supplierOpeningPending?.saved != true) supplierOpeningPosts++;
    supplierOpeningPending = PendingSupplierOpening(command, true);
  }

  @override
  Future<void> dismissSupplierOpening(
    SupplierOpeningCommand command,
    bool saved,
  ) async {
    supplierOpeningPending = null;
  }

  PendingSupplier? newSupplier;
  int supplierCreates = 0;
  final List<SupplierItem> createdSuppliers = [];
  @override
  Future<PendingSupplier?> pendingSupplier() async => newSupplier;
  @override
  Future<void> stageSupplier(SupplierCommand command) async {
    newSupplier = PendingSupplier(command, false);
  }

  @override
  Future<void> saveSupplier(SupplierCommand command) async {
    if (newSupplier?.saved != true) {
      supplierCreates++;
      createdSuppliers.add(SupplierItem(command.supplierId, command.name, 0));
    }
    newSupplier = PendingSupplier(command, true);
  }

  @override
  Future<void> dismissSupplier(SupplierCommand command, bool saved) async {
    newSupplier = null;
  }

  static const sampleSupplier = SupplierItem(
    'supplier-1',
    'Synthetic supplier',
    750000,
  );
  static const samplePurchase = SupplierPurchase(
    'purchase_source:one',
    'supplier-1',
    'rice',
    'Rice premium',
    'g',
    '2026-11-07',
    '2026-11-07T10:00:00Z',
    100000,
    95000,
    1000000,
    950000,
  );
  @override
  Future<SupplierPage> suppliers(String search, String? afterId) async =>
      SupplierPage([
        sampleSupplier,
        const SupplierItem('supplier-2', 'Synthetic advance', -200000),
        ...createdSuppliers,
      ], null);
  @override
  Future<SupplierReview> supplier(
    String id,
    String? entryAfterId,
    String? sourceAfterId,
  ) async => SupplierReview(
    sampleSupplier,
    [
      const SupplierEntry(
        'e',
        'accepted_receipt:one',
        '2026-11-07',
        '2026-11-07T10:00:00Z',
        'owner',
        'charge',
        950000,
      ),
      const SupplierEntry(
        'a',
        'supplier_payment:one',
        '2026-11-06',
        '2026-11-06T10:00:00Z',
        'owner',
        'receipt',
        -200000,
      ),
    ],
    [samplePurchase],
    entryAfterId,
    sourceAfterId,
    null,
    null,
    '2026-11-07T10:00:00Z',
  );
  @override
  Future<SupplierPurchaseReview> supplierPurchase(
    String supplierId,
    String sourceId,
    String? afterId,
  ) async => SupplierPurchaseReview(
    sampleSupplier,
    samplePurchase,
    [
      const SupplierReceipt(
        'accepted_receipt:one',
        '2026-11-07',
        '2026-11-07T10:00:00Z',
        'owner',
        95000,
        950000,
      ),
    ],
    null,
    '2026-11-07T10:00:00Z',
  );

  PendingStockLoss? lossPending;
  Map<String, int> lossLimits = {'admin': 50000, 'manager': 20000};
  int lossPosts = 0;
  @override
  Future<StockLossFlow> stockLoss(String productId) async => StockLossFlow(
    CatalogueItem(productId, 'Rice premium', 'g'),
    lossLimits,
    lossPending,
    2000,
    50000,
  );
  @override
  Future<void> reviewLossLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) async {
    lossLimits[role] = maximumPaisa;
  }

  @override
  Future<void> stageStockLoss(StockLossInput input) async {
    lossPending = PendingStockLoss(
      StockLossCommand(input, 'Rice premium', 'g', 2000, 50000, 1),
      false,
    );
  }

  @override
  Future<void> applyStockLoss(StockLossCommand command, String pin) async {
    if (lossPending?.saved != true) lossPosts++;
    lossPending = PendingStockLoss(command, true);
  }

  @override
  Future<void> dismissStockLoss(StockLossCommand command, bool saved) async {
    lossPending = null;
  }

  PendingStockOpening? openingPending;
  Map<String, int> openingLimits = {'admin': 100000, 'manager': 50000};
  int stockOpeningPosts = 0;
  @override
  Future<StockOpeningFlow> stockOpening(String productId) async =>
      StockOpeningFlow(
        CatalogueItem(productId, 'Rice premium', 'g'),
        openingLimits,
        openingPending,
        openingPending?.saved == true,
      );
  @override
  Future<void> reviewStockLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) async {
    openingLimits[role] = maximumPaisa;
  }

  @override
  Future<void> stageStockOpening(StockOpeningCommand command) async {
    openingPending = PendingStockOpening(command, false);
  }

  @override
  Future<void> applyStockOpening(
    StockOpeningCommand command,
    String pin,
  ) async {
    if (openingPending?.saved != true) stockOpeningPosts++;
    openingPending = PendingStockOpening(command, true);
  }

  @override
  Future<void> dismissStockOpening(
    StockOpeningCommand command,
    bool saved,
  ) async {
    openingPending = null;
  }

  @override
  Future<StockReview> stockReview(String productId, String? afterId) async =>
      StockReview(
        CatalogueItem(productId, 'Rice premium', 'g'),
        [
          const StockPosition('saleable', 1500, 37500),
          const StockPosition('quarantine', 0, 0),
        ],
        [
          const StockMovement(
            'm1',
            'stock_opening:one',
            '2026-11-07',
            '2026-11-07T10:00:00Z',
            'owner',
            'opening',
            'saleable',
            1500,
            37500,
          ),
        ],
        null,
        true,
        '2026-11-07T10:00:00Z',
      );
  PriceReview? priceReview;
  PriceEntry? priceCurrent;
  CatalogueItem? priceProduct;
  int priceApplies = 0;
  List<PriceEntry> priceHistory = [];
  @override
  Future<PriceFlow> prices(CatalogueItem product) async {
    priceProduct = product;
    return PriceFlow(product, priceCurrent, priceHistory, priceReview);
  }

  @override
  Future<void> stagePrice(PriceCommand command) async {
    priceReview = PriceReview(
      command,
      priceProduct!.name,
      priceProduct!.baseUnit,
      priceCurrent,
      false,
    );
  }

  @override
  Future<void> applyPrice(PriceCommand command) async {
    priceApplies++;
    final review = priceReview!;
    priceCurrent = PriceEntry(
      '${command.requestId}:save',
      command.productId,
      review.productName,
      review.baseUnit,
      command.expectedRevision + 1,
      priceCurrent?.ratePaisa,
      priceCurrent?.unit,
      command.ratePaisa,
      command.unit,
      'admin',
      command.reason,
      1793620800000,
    );
    priceHistory = [priceCurrent!, ...priceHistory];
    priceReview = PriceReview(
      command,
      review.productName,
      review.baseUnit,
      review.previous,
      true,
    );
  }

  @override
  Future<void> dismissPrice(PriceCommand command) async {
    priceReview = null;
  }

  CatalogueReview? metadataReview;
  CatalogueItem? metadataProduct;
  int metadataApplies = 0;
  @override
  Future<MetadataFlow> metadata(CatalogueItem? product) async {
    metadataProduct = product;
    return MetadataFlow(
      product,
      [const CatalogueCategory('rice', 'Rice')],
      metadataReview,
      product == null ? null : CatalogueDetails(null, []),
    );
  }

  @override
  Future<void> stageMetadata(CatalogueCommand command) async {
    metadataReview = CatalogueReview(
      command,
      command.kind == 'group' ? 'Rice' : command.value,
      command.productId == null ? null : metadataProduct?.name,
      command.productId == null ? null : metadataProduct?.baseUnit,
      false,
    );
  }

  @override
  Future<void> applyMetadata(CatalogueCommand command) async {
    metadataApplies++;
    final prior = metadataReview!;
    metadataReview = CatalogueReview(
      command,
      prior.displayValue,
      prior.productName,
      prior.baseUnit,
      true,
    );
  }

  @override
  Future<void> dismissMetadata(CatalogueCommand command) async {
    metadataReview = null;
  }

  PendingProduct? productDraft;
  int productPosts = 0;
  @override
  Future<PendingProduct?> pendingProduct() async => productDraft;
  @override
  Future<void> stageProduct(ProductCommand command) async {
    productDraft = PendingProduct(command, false);
  }

  @override
  Future<void> saveProduct(ProductCommand command) async {
    productPosts++;
    productDraft = PendingProduct(command, true);
  }

  @override
  Future<void> dismissProduct(ProductCommand command) async {
    productDraft = null;
  }

  String? catalogueQuery;
  @override
  Future<CataloguePage> catalogue(String search, String? afterId) async {
    catalogueQuery = search;
    return CataloguePage(
      search == 'nothing'
          ? []
          : [
              const CatalogueItem('oil', 'Oil 1 L', 'pc'),
              const CatalogueItem('rice', 'Rice premium', 'g'),
            ],
      null,
    );
  }

  RestoreReview? restoreFixture;
  int restoreApplies = 0;
  List<RestoreEntry> restoreEntries = [];
  @override
  Future<List<RestoreEntry>> restoreHistory() async => restoreEntries;
  @override
  Future<RestoreReview> reviewRestore(String path, String reason) async =>
      restoreFixture!;
  @override
  Future<RestoreResult> applyRestore(RestoreReview review, String pin) async {
    restoreApplies++;
    final result = RestoreResult(
      RestoreOutcome.installed,
      Directory('synthetic-only'),
    );
    restoreEntries = [RestoreEntry(review, result)];
    await lock();
    return result;
  }

  CleanupPlan? cleanupFixture;
  int cleanupApplies = 0;
  @override
  bool cleanupNeedsAttention = false;
  @override
  Future<CleanupPlan> freezeCleanup(int latest, int days) async =>
      cleanupFixture ?? (throw StateError('Use a real frozen-plan UI fixture'));
  @override
  Future<CleanupResult> applyCleanup(CleanupPlan plan, String pin) async {
    cleanupApplies++;
    return CleanupResult(plan.id, 'committed', plan.count);
  }

  int retentionPreviews = 0;
  @override
  Future<RetentionPreview> previewRetention(
    int keepLatest,
    int keepDays,
  ) async {
    retentionPreviews++;
    return RetentionPreview(keepLatest, keepDays, [
      RetentionItem(
        'local',
        'synthetic-old',
        'candidate',
        verifiedUtc: '2026-01-01T00:00:00.000Z',
        candidate: true,
        bytes: 4096,
      ),
      for (var i = 0; i < keepLatest; i++)
        RetentionItem(
          'local',
          'synthetic-new-$i',
          'newest',
          verifiedUtc: '2026-11-01T00:00:00.000Z',
          bytes: 4096,
        ),
    ]);
  }

  @override
  ExternalBackupStatus externalBackupStatus = const ExternalBackupStatus();
  @override
  Future<ExternalBackupStatus> externalStatus() async => externalBackupStatus;
  @override
  Future<ExternalBackupStatus> saveExternal(
    String requestId,
    bool enabled,
    String path,
    int revision,
  ) async => externalBackupStatus = ExternalBackupStatus(
    enabled: enabled,
    revision: revision + 1,
    destination: enabled ? '$path/MunshiBackups-synthetic' : null,
    phase: enabled ? 'due' : 'disabled',
  );
  int externalCopies = 0;
  @override
  Future<ExternalBackupStatus> copyExternalNow() async {
    externalCopies++;
    return externalBackupStatus = ExternalBackupStatus(
      enabled: true,
      revision: externalBackupStatus.revision,
      destination: externalBackupStatus.destination,
      phase: 'verified',
      lastSuccessUtc: '2026-11-01T10:00:00.000Z',
    );
  }

  @override
  BackupScheduleStatus automaticBackupStatus = const BackupScheduleStatus();
  @override
  Future<BackupScheduleStatus> scheduleStatus() async => automaticBackupStatus;
  @override
  Future<BackupScheduleStatus> saveSchedule(
    String requestId,
    bool enabled,
    int minutes,
    int revision,
  ) async => automaticBackupStatus = BackupScheduleStatus(
    enabled: enabled,
    intervalMinutes: minutes,
    revision: revision + 1,
    phase: enabled ? 'due' : 'disabled',
  );
  int backupsCreated = 0;
  LocalBackupStatus localBackups = const LocalBackupStatus(
    r'C:\Synthetic\local-backups\snapshots',
  );
  @override
  Future<LocalBackupStatus> backupStatus() async => localBackups;
  @override
  Future<LocalBackupStatus> createBackup(String requestId) async {
    backupsCreated++;
    return localBackups = const LocalBackupStatus(
      r'C:\Synthetic\local-backups\snapshots',
      lastVerifiedUtc: '2026-11-01T10:00:00.000Z',
      lastAttemptUtc: '2026-11-01T09:59:59.000Z',
      latestAttemptVerified: true,
      verifiedCount: 1,
    );
  }

  int usersCreated = 0, usersChanged = 0;
  @override
  Future<List<ManagedUser>> users() async => [
    const ManagedUser('owner', 'owner', 'Synthetic Owner', 'admin', true, 1),
  ];
  @override
  Future<void> createUser(
    String requestId,
    String username,
    String name,
    String role,
    String pin,
  ) async {
    usersCreated++;
  }

  @override
  Future<void> changeUser(
    String requestId,
    ManagedUser expected,
    String role,
    bool active,
    String reason,
  ) async {
    usersChanged++;
  }

  bool needsSetup;
  bool failStart = false;
  int setups = 0, locks = 0;
  int shopsSaved = 0;
  String? chosenCash;
  List<({String id, String name})> drawers = [];
  int? openingMaximum;
  int openingPosts = 0;
  AccountOpeningCommand? postedOpening;
  List<SetupAccount> openingAccounts = [
    const SetupAccount(
      'cash-drawer',
      'Cash drawer',
      'cash',
      '',
      true,
      null,
      0,
      null,
    ),
  ];
  Completer<String?>? pendingSetup;
  AccessUser user = const AccessUser(
    'admin',
    'Synthetic کریانہ مالک 123',
    'admin',
  );
  UiRepository({this.needsSetup = true});
  @override
  Future<bool> start() async {
    if (failStart) throw StateError('Synthetic unavailable database');
    return needsSetup;
  }

  @override
  Future<String?> setup(String username, String name, String pin) async {
    setups++;
    final code = pendingSetup == null
        ? 'MUNSHI-SYNTHETIC-UI-CODE'
        : await pendingSetup!.future;
    needsSetup = false;
    return code;
  }

  @override
  Future<AccessUser> login(String username, String pin) async => user;
  @override
  Future<AccessUser> current() async => user;
  @override
  Future<void> lock() async {
    locks++;
  }

  @override
  Future<void> recover(String username, String code, String pin) async {}
  @override
  Future<String?> rotate(String requestId, String pin) async =>
      'MUNSHI-UI-ROTATION';
  @override
  Future<List<({String id, String name})>> cashDrawers() async => drawers;
  @override
  Future<AccessUser> saveShop(
    String requestId,
    String name,
    String phone,
    String registerName,
    String? existingCashId,
  ) async {
    shopsSaved++;
    chosenCash = existingCashId;
    user = AccessUser(
      user.id,
      user.name,
      user.role,
      shop: ShopProfile(
        name,
        phone,
        registerName,
        existingCashId ?? 'cash-drawer',
      ),
    );
    return user;
  }

  @override
  Future<void> close() async {}
  @override
  Future<OpeningOverview> openings() async =>
      OpeningOverview(openingAccounts, openingMaximum);
  @override
  Future<void> reviewOpeningLimit(String requestId, int maximumPaisa) async {
    openingMaximum = maximumPaisa;
  }

  @override
  Future<void> cancelOpening(String reason) async {}
  @override
  Future<String> postOpening(AccountOpeningCommand command, String pin) async {
    openingPosts++;
    postedOpening = command;
    openingAccounts = [
      for (final a in openingAccounts)
        if (a.id != command.accountId) a,
      SetupAccount(
        command.accountId,
        command.name,
        command.kind,
        command.provider,
        command.receiveEnabled,
        command.amountPaisa,
        command.amountPaisa,
        command.date,
      ),
    ];
    return 'account_opening:${command.requestId}';
  }
}

Future<void> fill(WidgetTester tester, String key, String value) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pump();
}

void main() {
  testWidgets(
    'purchase source form keeps unit separate and reviews before save',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openSupplier('supplier-1');
      await tester.pumpAndSettle();
      final add = find.widgetWithText(OutlinedButton, S.purchaseSourceAdd);
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      Future<void> choose<T>(String label, String value) async {
        final field = find.widgetWithText(DropdownButtonFormField<T>, label);
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text(value).last);
        await tester.pumpAndSettle();
      }

      await choose<CatalogueItem>(S.supplierProduct, 'Rice premium');
      await choose<String>(S.stockOpeningUnit, 'kg');
      for (final (label, value) in [
        (S.supplierQuantity, '10'),
        (S.purchaseSourceTotal, '2500'),
        (S.purchaseSourceDate, '2026-11-12'),
        (S.purchaseSourceReference, 'Synthetic invoice 1'),
      ]) {
        final field = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(field);
        await tester.enterText(field, value);
      }
      final review = find.widgetWithText(FilledButton, S.purchaseSourceReview);
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(repo.sourceSaves, 0);
      expect(find.text('kg'), findsOneWidget);
      expect(find.text('2,500'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, S.purchaseSourceSave);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.sourceSaves, 1);
      expect(find.text(S.purchaseSourceSaved), findsOneWidget);
      expect(repo.purchaseSourcePending!.command.quantityBase, 10000);
      await access.lock();
      await tester.pumpAndSettle();
      expect(access.state.purchaseSource, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'supplier opening reviews advance direction and amount before separate PIN save',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openSupplierOpening('supplier-1');
      await tester.pumpAndSettle();
      final position = find.widgetWithText(
        DropdownButtonFormField<String>,
        S.supplierOpeningPosition,
      );
      await tester.ensureVisible(position);
      await tester.tap(position);
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.supplierAdvance).last);
      await tester.pumpAndSettle();
      Future<void> enter(String label, String value) async {
        final f = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(f);
        await tester.enterText(f, value);
      }

      await enter(S.supplierOpeningAmount, '2000');
      await enter(S.supplierOpeningDate, '2026-11-07');
      await enter(S.supplierOpeningNote, 'Synthetic previous advance evidence');
      final review = find.widgetWithText(FilledButton, S.supplierOpeningReview);
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(repo.supplierOpeningPosts, 0);
      expect(repo.supplierOpeningPending!.command.amountPaisa, -200000);
      expect(find.text('2,000.00'), findsNothing);
      expect(find.text(S.supplierAdvance), findsOneWidget);
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(access.state.supplierOpening!.pending!.saved, false);
      final pin = find.widgetWithText(TextField, S.supplierOpeningPin);
      await tester.ensureVisible(pin);
      await tester.enterText(pin, '468135');
      final save = find.widgetWithText(FilledButton, S.supplierOpeningSave);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.supplierOpeningPosts, 1);
      expect(find.text(S.supplierOpeningSaved), findsOneWidget);
      await access.lock();
      await tester.pumpAndSettle();
      expect(access.state.supplierOpening, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'supplier identity requires separate review and idempotent create, then clears on lock',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final cubit = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: cubit));
      await tester.pumpAndSettle();
      await cubit.login('owner', '468135');
      await cubit.openSupplierForm();
      await tester.pumpAndSettle();
      final name = find.widgetWithText(TextFormField, S.supplierCreateName);
      await tester.enterText(name, '  Synthetic Ahmed Traders  ');
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(find.text('  Synthetic Ahmed Traders  '), findsOneWidget);
      final review = find.widgetWithText(FilledButton, S.supplierReviewName);
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(repo.supplierCreates, 0);
      expect(find.text('Synthetic Ahmed Traders'), findsOneWidget);
      final create = find.widgetWithText(FilledButton, S.supplierConfirmCreate);
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(repo.supplierCreates, 1);
      expect(find.text(S.supplierSaved), findsOneWidget);
      final done = find.widgetWithText(TextButton, S.supplierCreateDone);
      await tester.ensureVisible(done);
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(repo.createdSuppliers.single.name, 'Synthetic Ahmed Traders');
      expect(cubit.state.page, AccessPage.suppliers);
      await cubit.openSupplierForm();
      await cubit.stageSupplier(
        SupplierCommand(
          'supplier-00000000000000000000000000000099',
          'Synthetic pending',
        ),
      );
      await cubit.lock();
      await tester.pumpAndSettle();
      expect(cubit.state.supplierDraft, isNull);
      expect(find.text('Synthetic pending'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'supplier signed balances and acceptance sources retain filters then clear on lock',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final access = AccessCubit(
        UiRepository(needsSetup: false),
        automaticTimer: false,
      );
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openSuppliers(search: 'Synthetic');
      await tester.pumpAndSettle();
      expect(find.text(S.supplierAdvance), findsOneWidget);
      expect(find.text('2,000'), findsOneWidget);
      expect(find.text('2,000.00'), findsNothing);
      final account = find.widgetWithText(TextButton, S.supplierView).first;
      await tester.ensureVisible(account);
      await tester.tap(account);
      await tester.pumpAndSettle();
      expect(access.state.supplierReview!.supplier.signedPaisa, 750000);
      final receipts = find.widgetWithText(TextButton, S.supplierViewReceipts);
      await tester.ensureVisible(receipts);
      await tester.tap(receipts);
      await tester.pumpAndSettle();
      expect(access.state.supplierPurchase!.purchase.notAcceptedBase, 5000);
      expect(find.text('g'), findsNWidgets(2));
      expect(find.text('9,500'), findsNWidgets(2));
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(access.state.supplierPurchase!.purchase.id, 'purchase_source:one');
      final back = find.widgetWithText(TextButton, S.supplierBackAccount);
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      final list = find.widgetWithText(TextButton, S.supplierBack);
      await tester.ensureVisible(list);
      await tester.tap(list);
      await tester.pumpAndSettle();
      expect(access.state.supplierSearch, 'Synthetic');
      expect(find.widgetWithText(TextField, 'Synthetic'), findsOneWidget);
      await access.lock();
      await tester.pumpAndSettle();
      expect(access.state.suppliers, isNull);
      expect(access.state.supplierReview, isNull);
      expect(access.state.supplierPurchase, isNull);
      expect(access.state.supplierSearch, '');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'loss reviews recorded cost and unit before separate PIN save and lock clearing',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final cubit = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: cubit));
      await tester.pumpAndSettle();
      await cubit.login('owner', '468135');
      await cubit.openStockLoss('rice');
      await tester.pumpAndSettle();
      Future<void> enter(String label, String value) async {
        final f = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(f);
        await tester.enterText(f, value);
      }

      await enter(S.stockLossQuantity, '0.5');
      final unit = find.widgetWithText(
        DropdownButtonFormField<String>,
        S.stockLossUnit,
      );
      await tester.ensureVisible(unit);
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();
      final reason = find.widgetWithText(
        DropdownButtonFormField<String>,
        S.lossReason,
      );
      await tester.ensureVisible(reason);
      await tester.tap(reason);
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.lossDamaged).last);
      await tester.pumpAndSettle();
      await enter(S.stockLossDate, '2026-11-07');
      await enter(S.stockLossNote, 'Synthetic cost evidence');
      final review = find.widgetWithText(FilledButton, S.stockLossReview);
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(repo.lossPosts, 0);
      expect(repo.lossPending!.command.quantityBase, 500);
      expect(find.text('kg'), findsOneWidget);
      expect(find.text('125.00'), findsNothing);
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(cubit.state.stockLoss!.pending, isNotNull);
      final pin = find.widgetWithText(TextField, S.stockLossPin);
      await tester.ensureVisible(pin);
      await tester.enterText(pin, '468135');
      final save = find.widgetWithText(FilledButton, S.stockLossSave);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.lossPosts, 1);
      expect(find.text(S.stockLossSaved), findsOneWidget);
      await cubit.lock();
      await tester.pumpAndSettle();
      expect(cubit.state.stockLoss, isNull);
      expect(find.text(S.stockLossSaved), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'opening requires exact fields and distinct reviewed PIN save, then lock clears',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final cubit = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: cubit));
      await tester.pumpAndSettle();
      await cubit.login('owner', '468135');
      await cubit.openStockOpening('rice');
      await tester.pumpAndSettle();
      Future<void> enter(String label, String value) async {
        final f = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(f);
        await tester.enterText(f, value);
      }

      await enter(S.stockOpeningQuantity, '2');
      final unit = find.widgetWithText(
        DropdownButtonFormField<String>,
        S.stockOpeningUnit,
      );
      await tester.ensureVisible(unit);
      await tester.tap(unit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();
      await enter(S.stockOpeningCost, '500');
      await enter(S.stockOpeningDate, '2026-11-07');
      await enter(S.stockOpeningNote, 'Synthetic cost evidence');
      final review = find.widgetWithText(FilledButton, S.stockOpeningReview);
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(repo.stockOpeningPosts, 0);
      expect(repo.openingPending!.command.quantityBase, 2000);
      expect(find.text('kg'), findsOneWidget);
      expect(find.text('500.00'), findsNothing);
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(cubit.state.stockOpening!.pending, isNotNull);
      final pin = find.widgetWithText(TextField, S.stockOpeningPin);
      await tester.ensureVisible(pin);
      await tester.enterText(pin, '468135');
      final save = find.widgetWithText(FilledButton, S.stockOpeningSave);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.stockOpeningPosts, 1);
      expect(find.text(S.stockOpeningSaved), findsOneWidget);
      await cubit.lock();
      await tester.pumpAndSettle();
      expect(cubit.state.stockOpening, isNull);
      expect(find.text(S.stockOpeningSaved), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('stock review separates units and costs and clears on lock', (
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
    await tester.pumpWidget(MunshiApp(access: access));
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openStock('rice');
    await tester.pumpAndSettle();
    expect(find.text(S.stockReview), findsOneWidget);
    expect(find.text('375'), findsNWidgets(2));
    expect(find.text('375.00'), findsNothing);
    expect(find.text('g'), findsNWidgets(3));
    expect(find.text(S.stockHasMovements), findsOneWidget);
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    expect(access.state.stock!.product.id, 'rice');
    await access.lock();
    await tester.pumpAndSettle();
    expect(access.state.stock, isNull);
    expect(find.text(S.stockReview), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'saved price requires positive exact amount, unit, reason and separate confirmation',
    (tester) async {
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
        'Original price',
        1793620800000,
      );
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openPrices(const CatalogueItem('rice', 'Rice premium', 'g'));
      await tester.pumpAndSettle();
      expect(find.text('250'), findsOneWidget);
      expect(find.text('250.00'), findsNothing);
      await fill(tester, 'price-rate', '0');
      await tap(tester, S.priceReview);
      expect(find.text(S.priceInvalid), findsOneWidget);
      expect(repo.priceReview, isNull);
      await fill(tester, 'price-rate', '265.');
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(find.text('265.'), findsOneWidget);
      await fill(tester, 'price-rate', '265.50');
      await fill(tester, 'price-reason', 'Reviewed shelf change');
      await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();
      await tap(tester, S.priceReview);
      await tester.pumpAndSettle();
      expect(repo.priceApplies, 0);
      expect(repo.priceReview!.command.ratePaisa, 26550);
      expect(find.text('265.50'), findsOneWidget);
      await Future.wait([access.applyPrice(), access.applyPrice()]);
      await tester.pumpAndSettle();
      expect(repo.priceApplies, 1);
      expect(find.text(S.priceSaved), findsOneWidget);
      await access.lock();
      await tester.pumpAndSettle();
      expect(access.state.priceFlow, isNull);
      expect(find.text('Reviewed shelf change'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'templates preserve edited name and require explicit measurement choice',
    (tester) async {
      final repo = UiRepository(needsSetup: false);
      final session = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: session));
      await tester.pumpAndSettle();
      await session.login('owner', '468135');
      await session.openProduct();
      await tester.pumpAndSettle();
      await fill(tester, 'product-name', 'Edited rice premium 25 kg');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.productPieces).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.optionalTemplate));
      await tester.pumpAndSettle();
      Future<void> choose(String label) async {
        final field = find.byType(DropdownButtonFormField<String>).first;
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await choose(S.templateWeight);
      expect(find.text('Edited rice premium 25 kg'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, S.reviewProduct),
            )
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text(S.keepTemplateUnit));
      await tester.tap(find.text(S.keepTemplateUnit));
      await tester.pumpAndSettle();
      await choose(S.templateVolume);
      await tester.ensureVisible(find.text(S.dismissTemplate));
      await tester.tap(find.text(S.dismissTemplate));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(find.text('Edited rice premium 25 kg'), findsOneWidget);
      await tap(tester, S.reviewProduct);
      expect(repo.productDraft!.command.baseUnit, 'pc');
      expect(repo.productDraft!.command.templateId, 'loose-weight');
      expect(repo.productDraft!.command.templateRevision, 1);
      expect(repo.productPosts, 0);
      await session.lock();
      await tester.pumpAndSettle();
      expect(find.text('Edited rice premium 25 kg'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('barcode review preserves exact zeroes and repeats save once', (
    tester,
  ) async {
    final repo = UiRepository(needsSetup: false);
    final access = AccessCubit(repo, automaticTimer: false);
    await tester.pumpWidget(MunshiApp(access: access));
    await tester.pumpAndSettle();
    await access.login('owner', '468135');
    await access.openMetadata(const CatalogueItem('oil', 'Oil 1 L', 'pc'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.linkBarcode).last);
    await tester.pumpAndSettle();
    await fill(tester, 'metadata-value', '000123');
    await tester.tap(find.byTooltip(S.theme));
    await tester.pumpAndSettle();
    expect(find.text('000123'), findsOneWidget);
    await tap(tester, S.metadataReview);
    expect(repo.metadataApplies, 0);
    expect(repo.metadataReview!.command.value, '000123');
    expect(find.text('Oil 1 L'), findsOneWidget);
    await Future.wait([access.applyMetadata(), access.applyMetadata()]);
    await tester.pumpAndSettle();
    expect(repo.metadataApplies, 1);
    expect(find.text(S.metadataSaved), findsOneWidget);
    await access.lock();
    await tester.pumpAndSettle();
    expect(find.text('000123'), findsNothing);
    expect(access.state.metadata, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'product needs explicit unit and review; repeated save posts once',
    (tester) async {
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openProduct();
      await tester.pumpAndSettle();
      await fill(tester, 'product-name', 'Oil 1 L');
      await tap(tester, S.reviewProduct);
      expect(find.text(S.productUnitRequired), findsOneWidget);
      expect(repo.productDraft, isNull);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.productPieces).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(find.text('Oil 1 L'), findsOneWidget);
      await tap(tester, S.reviewProduct);
      expect(repo.productPosts, 0);
      expect(repo.productDraft!.command.baseUnit, 'pc');
      final one = access.saveProduct(), two = access.saveProduct();
      await Future.wait([one, two]);
      await tester.pumpAndSettle();
      expect(repo.productPosts, 1);
      expect(find.text(S.productSaved), findsOneWidget);
      await tester.ensureVisible(find.text(S.productDone));
      await tester.tap(find.text(S.productDone));
      await tester.pumpAndSettle();
      expect(access.state.page, AccessPage.catalogue);
      await access.lock();
      await tester.pumpAndSettle();
      expect(find.text('Oil 1 L'), findsNothing);
      repo.user = const AccessUser('cashier', 'Synthetic cashier', 'cashier');
      await access.login('cashier', '246802');
      await access.openCatalogue();
      await tester.pumpAndSettle();
      expect(find.text(S.addProduct), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'catalogue separates units, searches literally and clears on lock',
    (tester) async {
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openCatalogue();
      await tester.pumpAndSettle();
      expect(find.text(S.baseUnit), findsOneWidget);
      expect(find.text('Oil 1 L'), findsOneWidget);
      expect(find.text('pc'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'nothing');
      await tester.tap(find.text(S.searchProducts));
      await tester.pumpAndSettle();
      expect(repo.catalogueQuery, 'nothing');
      expect(find.text(S.productEmpty), findsOneWidget);
      await tester.tap(find.byTooltip(S.theme));
      await tester.pumpAndSettle();
      expect(find.text('nothing'), findsOneWidget);
      await access.lock();
      await tester.pumpAndSettle();
      expect(find.text('nothing'), findsNothing);
      expect(access.state.catalogue, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'appearance persists across app restart without erasing a PIN draft',
    (tester) async {
      final root = Directory.current.createTempSync(
        'synthetic_access_appearance_',
      );
      final store = TrackedAppearance(root);
      try {
        final initial = (await tester.runAsync(store.load))!;
        var access = AccessCubit(
          UiRepository(needsSetup: false),
          automaticTimer: false,
        );
        await tester.pumpWidget(
          MunshiApp(
            access: access,
            appearance: store,
            initialAppearance: initial,
          ),
        );
        await tester.pumpAndSettle();
        await fill(tester, S.username, 'draft-owner');
        await fill(tester, S.pin, '468135');
        await tester.runAsync(() async {
          await tester.tap(find.byTooltip(S.theme));
          await store.pending!;
        });
        await tester.pumpAndSettle();
        expect(find.text('draft-owner'), findsOneWidget);
        final pin = tester.widget<TextFormField>(
          find.byKey(const ValueKey(S.pin)),
        );
        expect(pin.controller!.text, '468135');
        expect(
          Theme.of(tester.element(find.byType(Scaffold))).brightness,
          Brightness.dark,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        final restarted = (await tester.runAsync(
          () => AppearanceStore(root).load(),
        ))!;
        expect(restarted.dark, true);
        access = AccessCubit(
          UiRepository(needsSetup: false),
          automaticTimer: false,
        );
        await tester.pumpWidget(
          MunshiApp(
            access: access,
            appearance: AppearanceStore(root),
            initialAppearance: restarted,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(Scaffold))).brightness,
          Brightness.dark,
        );
        expect(find.text('draft-owner'), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        File(
          '${root.path}/appearance/future-version.json',
        ).writeAsStringSync('preserve synthetic future bytes');
        final unreadable = (await tester.runAsync(
          () => AppearanceStore(root).load(),
        ))!;
        access = AccessCubit(
          UiRepository(needsSetup: false),
          automaticTimer: false,
        );
        await tester.pumpWidget(
          MunshiApp(
            access: access,
            appearance: store,
            initialAppearance: unreadable,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(S.appearanceUnsaved), findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(find.byTooltip(S.theme));
          try {
            await store.pending!;
          } catch (_) {
            /* UI surfaces failure. */
          }
        });
        await tester.pumpAndSettle();
        expect(find.text(S.appearanceUnsaved), findsOneWidget);
        expect(
          File(
            '${root.path}/appearance/future-version.json',
          ).readAsStringSync(),
          'preserve synthetic future bytes',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      } finally {
        final target = root.resolveSymbolicLinksSync(),
            base = Directory.current.resolveSymbolicLinksSync();
        if (!target.startsWith(
          '$base${Platform.pathSeparator}synthetic_access_',
        ))
          throw StateError('Unsafe appearance UI cleanup');
        root.deleteSync(recursive: true);
      }
    },
  );
  testWidgets(
    'restore requires exact review and explicit PIN; repeat Enter runs once and clears access',
    (tester) async {
      final review = (await tester.runAsync(restoreUiReview))!;
      final repo = UiRepository(needsSetup: false)..restoreFixture = review;
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openRestore();
      await tester.pumpAndSettle();
      await tap(tester, S.restoreReview);
      expect(repo.restoreApplies, 0);
      await fill(tester, 'restore-path', review.candidatePath);
      await fill(tester, 'restore-reason', review.reason);
      await tap(tester, S.restoreReview);
      await tester.pumpAndSettle();
      expect(find.text(review.databaseHash), findsOneWidget);
      await tap(tester, S.restoreConfirm);
      expect(repo.restoreApplies, 0);
      await fill(tester, 'restore-pin', '468135');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repo.restoreApplies, 1);
      expect(access.state.page, AccessPage.login);
      expect(access.state.user, isNull);
      expect(find.text('468135'), findsNothing);
      await access.login('owner', '468135');
      await access.openRestore();
      await tester.pumpAndSettle();
      expect(find.text(S.restoreInstalled), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'cleanup review requires explicit PIN confirmation and repeated Enter resolves once',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final plan = (await tester.runAsync(cleanupUiPlan))!;
      final repo = UiRepository(needsSetup: false)..cleanupFixture = plan;
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.reviewCleanup(2, 30);
      await tester.pumpAndSettle();
      expect(repo.cleanupApplies, 0);
      expect(find.text(S.cleanupIntro), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('cleanup-pin')));
      await tester.enterText(
        find.byKey(const ValueKey('cleanup-pin')),
        '468135',
      );
      await tester.pumpAndSettle();
      await tap(tester, S.cleanupConfirm);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repo.cleanupApplies, 1);
      expect(find.text('468135'), findsNothing);
      expect(find.text(S.cleanupDone), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'retention is an explicit preview with no apply or deletion action',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final access = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openRetention();
      await tester.pumpAndSettle();
      expect(repo.retentionPreviews, 0);
      expect(find.text(S.retentionHelp), findsOneWidget);
      await tap(tester, S.retentionGenerate);
      await tester.pumpAndSettle();
      expect(repo.retentionPreviews, 1);
      expect(find.text(S.retentionSummary(1, 7, 30)), findsOneWidget);
      expect(repo.backupsCreated, 0);
      expect(repo.externalCopies, 0);
      expect(find.text('Delete'), findsNothing);
      expect(find.text('Apply'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'destination draft requires explicit Save and never claims physical certification',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final session = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: session));
      await tester.pumpAndSettle();
      await session.login('owner', '468135');
      await session.openBackups();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(S.external));
      await tester.tap(find.text(S.external));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(S.externalEnable));
      await tester.tap(find.text(S.externalEnable));
      await tester.pumpAndSettle();
      await fill(tester, 'external-path', r'C:\Synthetic\media');
      expect(repo.externalBackupStatus.enabled, false);
      expect(repo.externalCopies, 0);
      final save = find.widgetWithText(OutlinedButton, S.externalSave);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.externalBackupStatus.enabled, true);
      expect(repo.externalCopies, 0);
      final copy = find.widgetWithText(OutlinedButton, S.externalCopy);
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(repo.externalCopies, 1);
      expect(find.text(S.externalQualification), findsOneWidget);
      expect(find.text(S.externalUncertified), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'automatic backup switch takes effect only after Admin saves and failures stay visible',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = UiRepository(needsSetup: false);
      final session = AccessCubit(repo, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: session));
      await tester.pumpAndSettle();
      await session.login('owner', '468135');
      await session.openBackups();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(S.schedule));
      await tester.tap(find.text(S.schedule));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(S.scheduleEnable));
      await tester.tap(find.text(S.scheduleEnable));
      await tester.pumpAndSettle();
      expect(repo.automaticBackupStatus.enabled, false);
      expect(repo.backupsCreated, 0);
      final save = find.widgetWithText(OutlinedButton, S.scheduleSave);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repo.automaticBackupStatus.enabled, true);
      expect(repo.backupsCreated, 0);
      repo.automaticBackupStatus = const BackupScheduleStatus(
        enabled: true,
        revision: 1,
        phase: 'failed',
      );
      session.checkIdle();
      await tester.pumpAndSettle();
      expect(find.text(S.scheduleWarning), findsOneWidget);
      await session.lock();
      session.checkIdle();
      await tester.pumpAndSettle();
      expect(session.state.user, isNull);
      expect(session.state.page, AccessPage.login);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Admin backup requires explicit action and preserves separate-drive warning',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = UiRepository(needsSetup: false);
      final realAccess = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: realAccess));
      await tester.pumpAndSettle();
      await realAccess.login('owner', '468135');
      await realAccess.openBackups();
      await tester.pumpAndSettle();
      expect(repository.backupsCreated, 0);
      expect(find.text(S.backupNever), findsOneWidget);
      await tap(tester, S.backupCreate);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repository.backupsCreated, 1);
      expect(find.text(S.backupSaved), findsOneWidget);
      expect(find.text(S.backupLocalOnly), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, S.restore), findsOneWidget);
      expect(repository.restoreApplies, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Admin creates a user only after matching PIN and clears secrets',
    (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = UiRepository(needsSetup: false);
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await access.openUsers();
      await tester.pumpAndSettle();
      await tap(tester, S.addUser);
      await fill(tester, S.userName, 'Synthetic assistant');
      await fill(tester, S.username, 'assistant');
      await fill(tester, S.pin, '246802');
      await fill(tester, S.confirmPin, '246803');
      await tap(tester, S.addUser);
      expect(repository.usersCreated, 0);
      expect(find.text(S.mismatch), findsOneWidget);
      await fill(tester, S.confirmPin, '246802');
      await tap(tester, S.addUser);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repository.usersCreated, 1);
      expect(find.text('246802'), findsNothing);
      expect(find.text(S.userSaved), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  test(
    'text, primary actions and keyboard focus retain sufficient contrast',
    () {
      double contrast(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return x > y ? (x + 0.05) / (y + 0.05) : (y + 0.05) / (x + 0.05);
      }

      for (final brightness in Brightness.values) {
        final theme = munshiTheme(brightness);
        final scheme = theme.colorScheme;
        expect(
          contrast(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(scheme.onSurfaceVariant, scheme.surfaceContainerLow),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
        for (final style in [
          theme.textButtonTheme.style!,
          theme.outlinedButtonTheme.style!,
        ]) {
          final foreground = style.foregroundColor!.resolve({})!;
          expect(
            contrast(foreground, scheme.surfaceContainerLow),
            greaterThanOrEqualTo(4.5),
          );
          expect(
            contrast(foreground, scheme.surface),
            greaterThanOrEqualTo(4.5),
          );
        }
        expect(
          contrast(
            theme.inputDecorationTheme.floatingLabelStyle!.color!,
            theme.inputDecorationTheme.fillColor!,
          ),
          greaterThanOrEqualTo(4.5),
        );
        final focus =
            (theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder)
                .borderSide
                .color;
        expect(
          contrast(focus, theme.inputDecorationTheme.fillColor!),
          greaterThanOrEqualTo(3),
        );
        expect(
          contrast(focus, scheme.surfaceContainerLow),
          greaterThanOrEqualTo(3),
        );
      }
    },
  );
  for (final size in [
    const Size(1366, 768),
    const Size(1920, 1080),
    const Size(1093, 614),
  ]) {
    testWidgets(
      'setup fits $size, preserves input on theme change and gates submit',
      (tester) async {
        final scaled = size.width == 1093;
        tester.view.physicalSize = scaled ? const Size(1366, 768) : size;
        tester.view.devicePixelRatio = scaled ? 1.25 : 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = UiRepository()..pendingSetup = Completer<String?>();
        final access = AccessCubit(repository, automaticTimer: false);
        await tester.pumpWidget(MunshiApp(access: access));
        await tester.pumpAndSettle();
        expect(find.text(S.setup), findsOneWidget);
        await tap(tester, S.create);
        expect(repository.setups, 0);
        expect(find.text(S.required), findsWidgets);
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: find.byKey(const ValueKey(S.name)),
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasFocus,
          true,
        );
        await fill(tester, S.name, 'Synthetic کریانہ مالک 123');
        await fill(tester, S.username, 'owner');
        await fill(tester, S.pin, '468135');
        await fill(tester, S.confirmPin, '111111');
        await tap(tester, S.create);
        expect(find.text(S.mismatch), findsOneWidget);
        await fill(tester, S.confirmPin, '468135');
        await tester.tap(find.byTooltip(S.theme));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextFormField>(find.byKey(const ValueKey(S.username)))
              .controller!
              .text,
          'owner',
        );
        expect(
          tester
              .widget<TextFormField>(find.byKey(const ValueKey(S.pin)))
              .controller!
              .text,
          '468135',
        );
        await tap(tester, S.create);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(repository.setups, 1);
        expect(access.state.busy, true);
        expect(
          tester
              .widget<TextFormField>(find.byKey(const ValueKey(S.pin)))
              .controller!
              .text,
          '',
        );
        repository.pendingSetup!.complete('MUNSHI-SYNTHETIC-UI-CODE');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('offline-code')), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, S.continueLabel),
              )
              .onPressed,
          isNull,
        );
        await tester.ensureVisible(find.byType(CheckboxListTile));
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pump();
        await tap(tester, S.continueLabel);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('offline-code')), findsNothing);
        expect(find.text(S.unlockIntro), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'lock hides code, clears recovery inputs and Cashier has no Admin action',
    (tester) async {
      final repository = UiRepository(needsSetup: false);
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.recoverLink));
      await tester.pumpAndSettle();
      await fill(tester, S.recoveryCode, 'MUNSHI-PRIVATE-UI-INPUT');
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const ValueKey(S.recoveryCode)),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        true,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(find.text(S.unlockIntro), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.text(S.recoverLink));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey(S.recoveryCode)))
            .controller!
            .text,
        '',
      );
      await tester.ensureVisible(find.text(S.back));
      await tester.pumpAndSettle();
      await tester.tap(find.text(S.back));
      await tester.pumpAndSettle();
      repository.user = const AccessUser(
        'cash',
        'Synthetic Cashier',
        'cashier',
      );
      await fill(tester, S.username, 'cashier');
      await fill(tester, S.pin, '468135');
      await tap(tester, S.unlock);
      await tester.pumpAndSettle();
      expect(find.text(S.rotate), findsNothing);
      expect(find.text(S.lock), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'unavailable storage has no saved-success status and retry is explicit',
    (tester) async {
      final repository = UiRepository()..failStart = true;
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      expect(find.text(S.unavailable), findsOneWidget);
      expect(find.text(S.storageUnavailable), findsOneWidget);
      expect(find.text(S.local), findsNothing);
      repository.failStart = false;
      await tap(tester, S.retry);
      await tester.pumpAndSettle();
      expect(find.text(S.setup), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Admin saves shop identity with an explicitly selected existing drawer',
    (tester) async {
      final repository = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'admin',
          'Synthetic Admin',
          'admin',
          needsShopSetup: true,
        )
        ..drawers = [(id: 'original-cash', name: 'Original drawer')];
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await fill(tester, S.username, 'owner');
      await fill(tester, S.pin, '468135');
      await tap(tester, S.unlock);
      await tester.pumpAndSettle();
      expect(find.text(S.shopSetup), findsOneWidget);
      await tap(tester, S.saveShop);
      expect(repository.shopsSaved, 0);
      await fill(tester, S.shopName, 'Synthetic کریانہ 123');
      await tap(tester, S.saveShop);
      expect(repository.shopsSaved, 0);
      final choice = find.byKey(const ValueKey('cash-drawer-choice'));
      await tester.ensureVisible(choice);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Original drawer').last);
      await tester.pumpAndSettle();
      await tap(tester, S.saveShop);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repository.shopsSaved, 1);
      expect(repository.chosenCash, 'original-cash');
      expect(access.state.user!.shop!.name, 'Synthetic کریانہ 123');
      expect(find.widgetWithText(OutlinedButton, S.accounts), findsOneWidget);
      expect(find.text(S.shopSetup), findsNothing);
      await access.lock();
      await access.login('owner', '468135');
      expect(access.state.page, AccessPage.workspace);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'unfinished shop setup requests Admin without exposing its form to Manager',
    (tester) async {
      final repository = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'manager',
          'Synthetic Manager',
          'manager',
          needsShopSetup: true,
        );
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('manager', '468135');
      await tester.pumpAndSettle();
      expect(find.text(S.adminSetupNeeded), findsOneWidget);
      expect(find.text(S.shopSetup), findsNothing);
      expect(find.text(S.saveShop), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'reviewed opening stays pending until PIN confirmation and whole amounts omit decimals',
    (tester) async {
      final repository = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'admin',
          'Synthetic Admin',
          'admin',
          shop: ShopProfile('Synthetic shop', '', 'Main', 'cash-drawer'),
        );
      final access = AccessCubit(repository, automaticTimer: false);
      await tester.pumpWidget(MunshiApp(access: access));
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, S.accounts));
      await tester.pumpAndSettle();
      expect(find.text(S.needsOpening), findsNWidgets(2));
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, S.reviewOpening),
            )
            .onPressed,
        isNull,
      );
      await fill(tester, S.openingPolicy, '1000.00');
      final limitButton = find.widgetWithText(FilledButton, S.reviewLimit);
      await tester.ensureVisible(limitButton);
      await tester.pumpAndSettle();
      await tester.tap(limitButton);
      await tester.pumpAndSettle();
      expect(repository.openingMaximum, 100000);
      final opening = find.widgetWithText(TextButton, S.reviewOpening);
      await tester.ensureVisible(opening);
      await tester.pumpAndSettle();
      await tester.tap(opening);
      await tester.pumpAndSettle();
      await fill(tester, S.openingAmount, '1000.00');
      await fill(tester, S.openingDate, '2026-11-01');
      await fill(tester, S.openingNote, 'Synthetic verified drawer count');
      await tap(tester, S.reviewOpening);
      await tester.pumpAndSettle();
      expect(find.text(S.openingReviewTitle), findsOneWidget);
      expect(find.text('1,000'), findsOneWidget);
      expect(find.text('1,000.00'), findsNothing);
      expect(repository.openingPosts, 0);
      await fill(tester, S.pin, '468135');
      await tap(tester, S.saveOpening);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repository.openingPosts, 1);
      expect(repository.postedOpening!.amountPaisa, 100000);
      expect(find.text('1,000'), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'idle locks without timer refresh; late login cannot revive locked access',
    () async {
      final repository = UiRepository(needsSetup: false);
      final access = AccessCubit(
        repository,
        idleTimeout: Duration.zero,
        automaticTimer: false,
      );
      await access.start();
      await access.login('owner', '468135');
      access.checkIdle();
      await Future<void>.delayed(Duration.zero);
      expect(access.state.page, AccessPage.login);
      expect(access.state.user, isNull);
      expect(repository.locks, greaterThan(0));
    },
  );
}
