import 'package:pos_data/purchase_source_command.dart';
import 'package:pos_data/purchase_sources.dart';
import 'package:pos_data/supplier_opening.dart';
import 'package:pos_data/supplier_creation.dart';
import 'package:pos_data/suppliers.dart';
import 'package:pos_data/stock_loss.dart';
import 'package:pos_data/stock_opening.dart';
import 'package:pos_data/stock_review.dart';
import 'dart:convert';
import 'package:pos_data/catalogue.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/saved_prices.dart';
import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/shop_setup.dart';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/account_request_journal.dart';
import 'package:pos_data/user_management.dart';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/recovery.dart';

const migrationNames = [
  '001_foundation.sql',
  '002_positive_stock.sql',
  '003_returns.sql',
  '004_cash_collections.sql',
  '005_equal_exchange.sql',
  '006_collection_corrections.sql',
  '007_customer_waivers.sql',
  '008_authentication.sql',
  '009_shop_setup.sql',
  '010_account_setup.sql',
  '011_catalogue.sql',
  '012_saved_prices.sql',
];

Future<List<String>> bundledMigrations() async => [
  for (final name in migrationNames)
    await rootBundle.loadString('assets/sql/$name'),
];

/// Windows application data belongs to the user, independently of executable updates.
Directory windowsDataHome(Map<String, String> environment) {
  final local = environment['LOCALAPPDATA'];
  if (local == null || local.trim().isEmpty || !Directory(local).isAbsolute) {
    throw StateError('Windows local application data is unavailable');
  }
  return Directory('$local/MunshiPOS');
}

class AccessUser {
  final String id, name, role;
  final ShopProfile? shop;
  final bool needsShopSetup;
  const AccessUser(
    this.id,
    this.name,
    this.role, {
    this.shop,
    this.needsShopSetup = false,
  });
}

class RestoreEntry {
  final RestoreReview review;
  final RestoreResult? result;
  const RestoreEntry(this.review, this.result);
}

class RestoreFlow {
  final RestoreReview? review;
  final List<RestoreEntry> history;
  const RestoreFlow({this.review, this.history = const []});
}

class OpeningOverview {
  final List<SetupAccount> accounts;
  final int? maximumPaisa;
  final AccountOpeningCommand? pending;
  final bool pendingOtherAdmin;
  const OpeningOverview(
    this.accounts,
    this.maximumPaisa, {
    this.pending,
    this.pendingOtherAdmin = false,
  });
}

class MetadataFlow {
  final CatalogueItem? product;
  final List<CatalogueCategory> categories;
  final CatalogueReview? review;
  final CatalogueDetails? details;
  const MetadataFlow(this.product, this.categories, this.review, this.details);
}

class PriceFlow {
  final CatalogueItem product;
  final PriceEntry? current;
  final List<PriceEntry> history;
  final PriceReview? review;
  const PriceFlow(this.product, this.current, this.history, this.review);
}

/// Narrow UI boundary. Bearer sessions stay private to this repository.
class StockOpeningFlow {
  final CatalogueItem product;
  final Map<String, int> limits;
  final PendingStockOpening? pending;
  final bool hasMovements;
  StockOpeningFlow(
    this.product,
    Map<String, int> limits,
    this.pending,
    this.hasMovements,
  ) : limits = Map.unmodifiable(limits);
}

class StockLossFlow {
  final CatalogueItem product;
  final Map<String, int> limits;
  final PendingStockLoss? pending;
  final int quantityBase, valuePaisa;
  StockLossFlow(
    this.product,
    Map<String, int> limits,
    this.pending,
    this.quantityBase,
    this.valuePaisa,
  ) : limits = Map.unmodifiable(limits);
}

class SupplierOpeningFlow {
  final SupplierItem supplier;
  final Map<String, int> limits;
  final PendingSupplierOpening? pending;
  final bool hasActivity;
  SupplierOpeningFlow(
    this.supplier,
    Map<String, int> limits,
    this.pending,
    this.hasActivity,
  ) : limits = Map.unmodifiable(limits);
}

class PurchaseSourceFlow {
  final SupplierItem supplier;
  final CataloguePage products;
  final PendingPurchaseSource? pending;
  const PurchaseSourceFlow(this.supplier, this.products, this.pending);
}

abstract interface class AccessRepository {
  Future<PurchaseSourceFlow> purchaseSource(
    String supplierId,
    String search,
    String? afterId,
  );
  Future<void> stagePurchaseSource(PurchaseSourceCommand command);
  Future<void> savePurchaseSource(PurchaseSourceCommand command);
  Future<void> dismissPurchaseSource(PurchaseSourceCommand command, bool saved);
  Future<PendingSupplier?> pendingSupplier();
  Future<void> stageSupplier(SupplierCommand command);
  Future<void> saveSupplier(SupplierCommand command);
  Future<void> dismissSupplier(SupplierCommand command, bool saved);
  Future<SupplierPage> suppliers(String search, String? afterId);
  Future<SupplierReview> supplier(
    String id,
    String? entryAfterId,
    String? sourceAfterId,
  );
  Future<SupplierPurchaseReview> supplierPurchase(
    String supplierId,
    String sourceId,
    String? afterId,
  );
  Future<StockLossFlow> stockLoss(String productId);
  Future<void> reviewLossLimit(String requestId, String role, int maximumPaisa);
  Future<void> stageStockLoss(StockLossInput input);
  Future<void> applyStockLoss(StockLossCommand command, String pin);
  Future<void> dismissStockLoss(StockLossCommand command, bool saved);
  Future<SupplierOpeningFlow> supplierOpening(String supplierId);
  Future<void> reviewSupplierOpeningLimit(
    String requestId,
    String role,
    int maximumPaisa,
  );
  Future<void> stageSupplierOpening(SupplierOpeningCommand command);
  Future<void> applySupplierOpening(SupplierOpeningCommand command, String pin);
  Future<void> dismissSupplierOpening(
    SupplierOpeningCommand command,
    bool saved,
  );
  Future<StockOpeningFlow> stockOpening(String productId);
  Future<void> reviewStockLimit(
    String requestId,
    String role,
    int maximumPaisa,
  );
  Future<void> stageStockOpening(StockOpeningCommand command);
  Future<void> applyStockOpening(StockOpeningCommand command, String pin);
  Future<void> dismissStockOpening(StockOpeningCommand command, bool saved);
  Future<StockReview> stockReview(String productId, String? afterId);
  Future<PriceFlow> prices(CatalogueItem product);
  Future<void> stagePrice(PriceCommand command);
  Future<void> applyPrice(PriceCommand command);
  Future<void> dismissPrice(PriceCommand command);
  Future<MetadataFlow> metadata(CatalogueItem? product);
  Future<void> stageMetadata(CatalogueCommand command);
  Future<void> applyMetadata(CatalogueCommand command);
  Future<void> dismissMetadata(CatalogueCommand command);
  Future<PendingProduct?> pendingProduct();
  Future<void> stageProduct(ProductCommand command);
  Future<void> saveProduct(ProductCommand command);
  Future<void> dismissProduct(ProductCommand command);
  Future<CataloguePage> catalogue(String search, String? afterId);
  Future<List<RestoreEntry>> restoreHistory();
  Future<RestoreReview> reviewRestore(String path, String reason);
  Future<RestoreResult> applyRestore(RestoreReview review, String pin);
  bool get cleanupNeedsAttention;
  Future<CleanupPlan> freezeCleanup(int latest, int days);
  Future<CleanupResult> applyCleanup(CleanupPlan plan, String pin);
  Future<RetentionPreview> previewRetention(int keepLatest, int keepDays);
  ExternalBackupStatus get externalBackupStatus;
  Future<ExternalBackupStatus> externalStatus();
  Future<ExternalBackupStatus> saveExternal(
    String requestId,
    bool enabled,
    String path,
    int revision,
  );
  Future<ExternalBackupStatus> copyExternalNow();
  BackupScheduleStatus get automaticBackupStatus;
  Future<BackupScheduleStatus> scheduleStatus();
  Future<BackupScheduleStatus> saveSchedule(
    String requestId,
    bool enabled,
    int minutes,
    int revision,
  );
  Future<LocalBackupStatus> backupStatus();
  Future<LocalBackupStatus> createBackup(String requestId);
  Future<List<ManagedUser>> users();
  Future<void> createUser(
    String requestId,
    String username,
    String name,
    String role,
    String pin,
  );
  Future<void> changeUser(
    String requestId,
    ManagedUser expected,
    String role,
    bool active,
    String reason,
  );
  Future<bool> start();
  Future<String?> setup(String username, String name, String pin);
  Future<AccessUser> login(String username, String pin);
  Future<AccessUser> current();
  Future<void> lock();
  Future<void> recover(String username, String code, String pin);
  Future<String?> rotate(String requestId, String pin);
  Future<List<({String id, String name})>> cashDrawers();
  Future<AccessUser> saveShop(
    String requestId,
    String name,
    String phone,
    String registerName,
    String? existingCashId,
  );
  Future<void> close();
  Future<OpeningOverview> openings();
  Future<void> reviewOpeningLimit(String requestId, int maximumPaisa);
  Future<String> postOpening(AccountOpeningCommand command, String pin);
  Future<void> cancelOpening(String reason);
}

class SqliteAccessRepository implements AccessRepository {
  final void Function(PurchaseSourceBoundary)? purchaseSourceFault;

  @override
  Future<PurchaseSourceFlow> purchaseSource(
    String supplierId,
    String search,
    String? afterId,
  ) => owner.use((db) async {
    final auth = Authentication(db, runtime);
    final pending = await PurchaseSources(auth).pending(_session);
    final supplier = await Suppliers(
      auth,
    ).review(_session, pending?.command.supplierId ?? supplierId);
    final products = pending == null
        ? await Catalogue(auth).read(_session, search: search, afterId: afterId)
        : CataloguePage([], null);
    return PurchaseSourceFlow(supplier.supplier, products, pending);
  });
  @override
  Future<void> stagePurchaseSource(PurchaseSourceCommand command) => owner.use(
    (db) => PurchaseSources(
      Authentication(db, runtime),
      fault: purchaseSourceFault,
    ).stage(_session, command),
  );
  @override
  Future<void> savePurchaseSource(PurchaseSourceCommand command) async {
    await owner.use(
      (db) => PurchaseSources(
        Authentication(db, runtime),
        fault: purchaseSourceFault,
      ).post(_session, command),
    );
  }

  @override
  Future<void> dismissPurchaseSource(
    PurchaseSourceCommand command,
    bool saved,
  ) => owner.use(
    (db) => PurchaseSources(
      Authentication(db, runtime),
    ).dismiss(_session, command, saved: saved),
  );

  final void Function(SupplierBoundary)? supplierFault;
  @override
  Future<PendingSupplier?> pendingSupplier() => owner.use(
    (db) => SupplierCreation(Authentication(db, runtime)).pending(_session),
  );
  @override
  Future<void> stageSupplier(SupplierCommand command) => owner.use(
    (db) => SupplierCreation(
      Authentication(db, runtime),
      fault: supplierFault,
    ).stage(_session, command),
  );
  @override
  Future<void> saveSupplier(SupplierCommand command) async {
    await owner.use(
      (db) => SupplierCreation(
        Authentication(db, runtime),
        fault: supplierFault,
      ).post(_session, command),
    );
  }

  @override
  Future<void> dismissSupplier(SupplierCommand command, bool saved) =>
      owner.use(
        (db) => SupplierCreation(
          Authentication(db, runtime),
        ).dismiss(_session, command, saved: saved),
      );

  @override
  Future<SupplierPage> suppliers(String search, String? afterId) => owner.use(
    (db) => Suppliers(
      Authentication(db, runtime),
    ).list(_session, search: search, afterId: afterId),
  );
  @override
  Future<SupplierReview> supplier(
    String id,
    String? entryAfterId,
    String? sourceAfterId,
  ) => owner.use(
    (db) => Suppliers(Authentication(db, runtime)).review(
      _session,
      id,
      entryAfterId: entryAfterId,
      sourceAfterId: sourceAfterId,
    ),
  );
  @override
  Future<SupplierPurchaseReview> supplierPurchase(
    String supplierId,
    String sourceId,
    String? afterId,
  ) => owner.use(
    (db) => Suppliers(
      Authentication(db, runtime),
    ).purchase(_session, supplierId, sourceId, afterId: afterId),
  );

  final void Function(PriceBoundary)? priceFault;
  final void Function(StockOpeningBoundary)? stockOpeningFault;
  final void Function(SupplierOpeningBoundary)? supplierOpeningFault;
  final void Function(StockLossBoundary)? stockLossFault;
  @override
  Future<StockLossFlow> stockLoss(String productId) => owner.use((db) async {
    final auth = Authentication(db, runtime),
        service = StockLosses(Authentication(db, runtime));
    final pending = await service.pending(_session);
    final review = await StockReviews(
      auth,
    ).read(_session, pending?.command.productId ?? productId);
    return StockLossFlow(
      review.product,
      await service.limits(_session),
      pending,
      review.positions.first.quantityBase,
      review.positions.first.valuePaisa,
    );
  });
  @override
  Future<void> reviewLossLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) => owner.use(
    (db) => StockLosses(
      Authentication(db, runtime),
    ).reviewLimit(_session, requestId, role, maximumPaisa),
  );
  @override
  Future<void> stageStockLoss(StockLossInput input) async {
    await owner.use(
      (db) => StockLosses(
        Authentication(db, runtime),
        fault: stockLossFault,
      ).prepare(_session, input),
    );
  }

  @override
  Future<void> applyStockLoss(StockLossCommand command, String pin) =>
      owner.use((db) async {
        final service = StockLosses(
          Authentication(db, runtime),
          fault: stockLossFault,
        );
        final pending = await service.pending(_session);
        if (pending?.saved == true &&
            pending?.command.requestId == command.requestId) {
          await service.post(_session, command);
          return;
        }
        final approval = await service.approve(_session, pin, command);
        await service.post(_session, command, approval: approval);
      });
  @override
  Future<void> dismissStockLoss(StockLossCommand command, bool saved) =>
      owner.use(
        (db) => StockLosses(
          Authentication(db, runtime),
        ).dismiss(_session, command, saved: saved),
      );
  @override
  Future<SupplierOpeningFlow> supplierOpening(String supplierId) =>
      owner.use((db) async {
        final auth = Authentication(db, runtime),
            service = SupplierOpenings(Authentication(db, runtime));
        final pending = await service.pending(_session);
        final selected = pending?.command.supplierId ?? supplierId;
        final review = await Suppliers(auth).review(_session, selected);
        return SupplierOpeningFlow(
          review.supplier,
          await service.limits(_session),
          pending,
          await service.hasActivity(_session, selected),
        );
      });
  @override
  Future<void> reviewSupplierOpeningLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) => owner.use(
    (db) => SupplierOpenings(
      Authentication(db, runtime),
    ).reviewLimit(_session, requestId, role, maximumPaisa),
  );
  @override
  Future<void> stageSupplierOpening(SupplierOpeningCommand command) =>
      owner.use(
        (db) => SupplierOpenings(
          Authentication(db, runtime),
          fault: supplierOpeningFault,
        ).stage(_session, command),
      );
  @override
  Future<void> applySupplierOpening(
    SupplierOpeningCommand command,
    String pin,
  ) => owner.use((db) async {
    final service = SupplierOpenings(
      Authentication(db, runtime),
      fault: supplierOpeningFault,
    );
    final pending = await service.pending(_session);
    if (pending?.saved == true &&
        pending?.command.requestId == command.requestId) {
      await service.post(_session, command);
      return;
    }
    final approval = await service.approve(_session, pin, command);
    await service.post(_session, command, approval: approval);
  });
  @override
  Future<void> dismissSupplierOpening(
    SupplierOpeningCommand command,
    bool saved,
  ) => owner.use(
    (db) => SupplierOpenings(
      Authentication(db, runtime),
    ).dismiss(_session, command, saved: saved),
  );
  @override
  Future<StockOpeningFlow> stockOpening(String productId) =>
      owner.use((db) async {
        final auth = Authentication(db, runtime),
            service = StockOpenings(Authentication(db, runtime));
        final pending = await service.pending(_session);
        final review = await StockReviews(
          auth,
        ).read(_session, pending?.command.productId ?? productId);
        return StockOpeningFlow(
          review.product,
          await service.limits(_session),
          pending,
          review.hasMovements,
        );
      });
  @override
  Future<void> reviewStockLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) => owner.use(
    (db) => StockOpenings(
      Authentication(db, runtime),
    ).reviewLimit(_session, requestId, role, maximumPaisa),
  );
  @override
  Future<void> stageStockOpening(StockOpeningCommand command) => owner.use(
    (db) => StockOpenings(
      Authentication(db, runtime),
      fault: stockOpeningFault,
    ).stage(_session, command),
  );
  @override
  Future<void> applyStockOpening(StockOpeningCommand command, String pin) =>
      owner.use((db) async {
        final service = StockOpenings(
          Authentication(db, runtime),
          fault: stockOpeningFault,
        );
        final pending = await service.pending(_session);
        if (pending?.saved == true &&
            pending?.command.requestId == command.requestId) {
          await service.post(_session, command);
          return;
        }
        final approval = await service.approve(_session, pin, command);
        await service.post(_session, command, approval: approval);
      });
  @override
  Future<void> dismissStockOpening(StockOpeningCommand command, bool saved) =>
      owner.use(
        (db) => StockOpenings(
          Authentication(db, runtime),
        ).dismiss(_session, command, saved: saved),
      );
  @override
  Future<StockReview> stockReview(String productId, String? afterId) =>
      owner.use(
        (db) => StockReviews(
          Authentication(db, runtime),
        ).read(_session, productId, afterId: afterId),
      );
  @override
  Future<PriceFlow> prices(CatalogueItem product) => owner.use((db) async {
    final service = SavedPrices(Authentication(db, runtime));
    final review = await service.pending(_session),
        id = review?.command.productId ?? product.id;
    final identity = await service.identity(_session, id);
    final selected = CatalogueItem(id, identity.name, identity.baseUnit);
    return PriceFlow(
      selected,
      await service.current(_session, id),
      await service.history(_session, id),
      review,
    );
  });
  @override
  Future<void> stagePrice(PriceCommand command) => owner.use(
    (db) => SavedPrices(
      Authentication(db, runtime),
      fault: priceFault,
    ).stage(_session, command),
  );
  @override
  Future<void> applyPrice(PriceCommand command) => owner.use(
    (db) => SavedPrices(
      Authentication(db, runtime),
      fault: priceFault,
    ).apply(_session, command),
  );
  @override
  Future<void> dismissPrice(PriceCommand command) => owner.use(
    (db) => SavedPrices(Authentication(db, runtime)).dismiss(_session, command),
  );
  @override
  Future<MetadataFlow> metadata(CatalogueItem? product) => owner.use((
    db,
  ) async {
    final service = CatalogueMetadata(Authentication(db, runtime));
    final review = await service.pending(_session);
    final selected = review == null
        ? product
        : review.command.productId == null
        ? null
        : CatalogueItem(
            review.command.productId!,
            review.productName!,
            review.baseUnit!,
          );
    return MetadataFlow(
      selected,
      await service.categories(_session),
      review,
      selected == null ? null : await service.details(_session, selected.id),
    );
  });
  @override
  Future<void> stageMetadata(CatalogueCommand command) => owner.use(
    (db) =>
        CatalogueMetadata(Authentication(db, runtime)).stage(_session, command),
  );
  @override
  Future<void> applyMetadata(CatalogueCommand command) => owner.use(
    (db) =>
        CatalogueMetadata(Authentication(db, runtime)).apply(_session, command),
  );
  @override
  Future<void> dismissMetadata(CatalogueCommand command) => owner.use(
    (db) => CatalogueMetadata(
      Authentication(db, runtime),
    ).dismiss(_session, command),
  );
  final void Function(ProductBoundary)? productFault;
  @override
  Future<PendingProduct?> pendingProduct() => owner.use(
    (db) => ProductCreation(Authentication(db, runtime)).pending(_session),
  );
  @override
  Future<void> stageProduct(ProductCommand command) => owner.use(
    (db) => ProductCreation(
      Authentication(db, runtime),
      fault: productFault,
    ).stage(_session, command),
  );
  @override
  Future<void> saveProduct(ProductCommand command) => owner.use((db) async {
    await ProductCreation(
      Authentication(db, runtime),
      fault: productFault,
    ).post(_session, command);
  });
  @override
  Future<void> dismissProduct(ProductCommand command) => owner.use(
    (db) =>
        ProductCreation(Authentication(db, runtime)).dismiss(_session, command),
  );
  @override
  Future<CataloguePage> catalogue(String search, String? afterId) => owner.use(
    (db) => Catalogue(
      Authentication(db, runtime),
    ).read(_session, search: search, afterId: afterId),
  );
  ProtectedRestore get _restore =>
      ProtectedRestore(owner, runtime, fault: restoreFault);
  final void Function(RestoreBoundary)? restoreFault;
  @override
  Future<List<RestoreEntry>> restoreHistory() async {
    final entries = <RestoreEntry>[];
    for (final review in await _restore.reviews(_session)) {
      entries.add(
        RestoreEntry(review, await _restore.outcome(_session, review)),
      );
    }
    return List.unmodifiable(entries.reversed);
  }

  @override
  Future<RestoreReview> reviewRestore(String path, String reason) =>
      _restore.freeze(_session, Directory(path.trim()), reason);
  @override
  Future<RestoreResult> applyRestore(RestoreReview review, String pin) async {
    try {
      return await _restore.apply(_session, review, pin);
    } finally {
      await lock();
    }
  }

  @override
  bool cleanupNeedsAttention = false;
  final void Function(CleanupBoundary)? cleanupFault;
  final DateTime Function()? retentionClock;
  RetentionCleanup get _cleanup => RetentionCleanup(
    LocalBackups(owner, runtime),
    now: retentionClock,
    fault: cleanupFault,
  );
  Future<void> _recoverCleanup() async {
    try {
      await _cleanup.recover();
      cleanupNeedsAttention = false;
    } catch (_) {
      cleanupNeedsAttention = true;
    }
  }

  @override
  Future<CleanupPlan> freezeCleanup(int latest, int days) async =>
      _cleanup.freeze(_session, latest, days);
  @override
  Future<CleanupResult> applyCleanup(CleanupPlan plan, String pin) async {
    try {
      return await _cleanup.apply(_session, plan, pin);
    } catch (_) {
      cleanupNeedsAttention = _cleanup.needsAttention;
      rethrow;
    }
  }

  @override
  Future<RetentionPreview> previewRetention(
    int keepLatest,
    int keepDays,
  ) async => BackupRetentionPreview(
    LocalBackups(owner, runtime),
  ).preview(_session, keepLatest: keepLatest, keepDays: keepDays);
  @override
  ExternalBackupStatus externalBackupStatus = const ExternalBackupStatus();
  ExternalBackups get _external =>
      ExternalBackups(LocalBackups(owner, runtime), nowMillis: backupClock);
  @override
  Future<ExternalBackupStatus> externalStatus() async =>
      externalBackupStatus = await _external.status(_session);
  @override
  Future<ExternalBackupStatus> saveExternal(
    String requestId,
    bool enabled,
    String path,
    int revision,
  ) async => externalBackupStatus = await _external.review(
    _session,
    requestId,
    enabled: enabled,
    path: path,
    expectedRevision: revision,
  );
  @override
  Future<ExternalBackupStatus> copyExternalNow() async =>
      externalBackupStatus = await _external.copyNow(_session);
  final bool automaticBackups;
  final int Function()? backupClock;
  Timer? _backupTimer;
  bool _backupRunning = false;
  @override
  BackupScheduleStatus automaticBackupStatus = const BackupScheduleStatus();
  BackupSchedule get _schedule =>
      BackupSchedule(LocalBackups(owner, runtime), nowMillis: backupClock);
  @override
  Future<BackupScheduleStatus> scheduleStatus() async =>
      automaticBackupStatus = await _schedule.status(_session);
  @override
  Future<BackupScheduleStatus> saveSchedule(
    String requestId,
    bool enabled,
    int minutes,
    int revision,
  ) async => automaticBackupStatus = await _schedule.review(
    _session,
    requestId,
    enabled: enabled,
    minutes: minutes,
    expectedRevision: revision,
  );
  Future<void> pulseBackups() async {
    if (_backupRunning) return;
    _backupRunning = true;
    await _recoverCleanup();
    try {
      automaticBackupStatus = await _schedule.tick();
    } catch (_) {
      automaticBackupStatus = const BackupScheduleStatus(phase: 'error');
    } finally {
      try {
        externalBackupStatus = await _external.tick();
      } catch (_) {
        externalBackupStatus = const ExternalBackupStatus(phase: 'error');
      }
      _backupRunning = false;
    }
  }

  @override
  Future<LocalBackupStatus> backupStatus() async =>
      LocalBackups(owner, runtime).status(_session);
  @override
  Future<LocalBackupStatus> createBackup(String requestId) async =>
      LocalBackups(owner, runtime).create(_session, requestId);
  @override
  Future<List<ManagedUser>> users() => owner.use(
    (db) => UserManagement(Authentication(db, runtime)).list(_session),
  );
  @override
  Future<void> createUser(
    String requestId,
    String username,
    String name,
    String role,
    String pin,
  ) => owner.use((db) async {
    await Authentication(db, runtime).createUser(
      adminSession: _session,
      requestId: requestId,
      id: requestId,
      username: username.trim(),
      name: name.trim(),
      role: role,
      pin: pin,
    );
  });
  @override
  Future<void> changeUser(
    String requestId,
    ManagedUser expected,
    String role,
    bool active,
    String reason,
  ) => owner.use(
    (db) => UserManagement(Authentication(db, runtime)).change(
      session: _session,
      requestId: requestId,
      expected: expected,
      role: role,
      active: active,
      reason: reason,
    ),
  );
  final ApplicationDatabase owner;
  final AuthRuntime runtime;
  final void Function(AccountSetupBoundary)? accountFault;
  String? _token;
  SqliteAccessRepository(
    this.owner, {
    AuthRuntime? runtime,
    this.accountFault,
    this.automaticBackups = true,
    this.backupClock,
    this.cleanupFault,
    this.retentionClock,
    this.restoreFault,
    this.productFault,
    this.priceFault,
    this.supplierFault,
    this.purchaseSourceFault,
    this.stockOpeningFault,
    this.supplierOpeningFault,
    this.stockLossFault,
  }) : runtime = runtime ?? AuthRuntime();

  @override
  Future<bool> start() async {
    await owner.start();
    await _recoverCleanup();
    if (automaticBackups && _backupTimer == null) {
      _backupTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => unawaited(pulseBackups()),
      );
      unawaited(pulseBackups());
    }
    return owner.use((db) => Authentication(db, runtime).needsSetup());
  }

  @override
  Future<String?> setup(String username, String name, String pin) => owner.use(
    (db) async => (await Authentication(db, runtime).bootstrap(
      requestId: 'initial-admin-setup',
      id: 'initial-admin',
      username: username.trim(),
      name: name.trim(),
      pin: pin,
    )).recoveryCode,
  );

  @override
  Future<AccessUser> login(String username, String pin) =>
      owner.use((db) async {
        final auth = Authentication(db, runtime);
        final token = await auth.login(username.trim(), pin);
        final user = await auth.current(token);
        _token = token;
        final shop = await ShopSetup(auth).read(token);
        return AccessUser(
          user.id,
          user.name,
          user.role,
          shop: shop,
          needsShopSetup: shop == null,
        );
      });
  String get _session => _token ?? (throw AuthenticationFailure());
  @override
  Future<AccessUser> current() => owner.use((db) async {
    final auth = Authentication(db, runtime);
    final user = await auth.current(_session);
    final shop = await ShopSetup(auth).read(_session);
    return AccessUser(
      user.id,
      user.name,
      user.role,
      shop: shop,
      needsShopSetup: shop == null,
    );
  });
  @override
  Future<void> lock() async {
    final token = _token;
    _token = null;
    if (token != null) {
      await owner.use((db) => Authentication(db, runtime).logout(token));
    }
  }

  @override
  Future<void> recover(String username, String code, String pin) async {
    final normalized = normalizedRecoveryCode(code);
    final login = username.trim().toLowerCase();
    // Same logical code reset has the same retry key across application restarts.
    // No PIN, recovery code or draft credential is written by the UI.
    final request = sha256.convert(
      utf8.encode(jsonEncode([login, normalized])),
    );
    await owner.use(
      (db) => AdminRecovery(Authentication(db, runtime)).recover(
        requestId: 'offline-reset-$request',
        username: login,
        code: normalized,
        newPin: pin,
      ),
    );
  }

  @override
  Future<String?> rotate(String requestId, String pin) => owner.use(
    (db) async => (await AdminRecovery(
      Authentication(db, runtime),
    ).rotate(_session, requestId, pin: pin)).code,
  );
  @override
  Future<List<({String id, String name})>> cashDrawers() => owner.use(
    (db) async => List.unmodifiable(
      await ShopSetup(Authentication(db, runtime)).cashDrawers(_session),
    ),
  );
  @override
  Future<AccessUser> saveShop(
    String requestId,
    String name,
    String phone,
    String registerName,
    String? existingCashId,
  ) => owner.use((db) async {
    final auth = Authentication(db, runtime);
    final shop = await ShopSetup(auth).save(
      session: _session,
      requestId: requestId,
      name: name,
      phone: phone,
      registerName: registerName,
      existingCashId: existingCashId,
    );
    final user = await auth.current(_session);
    return AccessUser(user.id, user.name, user.role, shop: shop);
  });
  @override
  Future<void> close() async {
    _backupTimer?.cancel();
    try {
      await lock();
    } finally {
      await owner.dispose();
    }
  }

  @override
  Future<OpeningOverview> openings() => owner.use((db) async {
    final auth = Authentication(db, runtime),
        setup = AccountSetup(Authentication(db, runtime));
    final user = await auth.current(_session);
    final accounts = await setup.accounts(_session);
    final limit = await setup.reviewedLimit(_session);
    final journal = AccountRequestJournal(owner.home);
    final intent = journal.read();
    AccountOpeningCommand? pending;
    var otherAdmin = false;
    if (intent != null) {
      if (intent.actorId != user.id) {
        otherAdmin = true;
      } else {
        final saved = await setup.committed(_session, intent.command);
        if (saved != null)
          journal.complete(user.id, intent.command, saved);
        else if (await setup.cancelled(_session, intent.command))
          journal.archiveCancelled(user.id, intent.command);
        else
          pending = intent.command;
      }
    }
    return OpeningOverview(
      List.unmodifiable(accounts),
      limit?.maximumPaisa,
      pending: pending,
      pendingOtherAdmin: otherAdmin,
    );
  });
  @override
  Future<void> reviewOpeningLimit(String requestId, int maximumPaisa) =>
      owner.use(
        (db) => AccountSetup(
          Authentication(db, runtime),
        ).reviewLimit(_session, requestId, maximumPaisa),
      );
  @override
  Future<String> postOpening(AccountOpeningCommand command, String pin) =>
      owner.use((db) async {
        final auth = Authentication(db, runtime),
            setup = AccountSetup(
              Authentication(db, runtime),
              fault: accountFault,
            );
        final user = await auth.current(_session);
        final journal = AccountRequestJournal(owner.home);
        final prior = await setup.committed(_session, command);
        if (prior != null) {
          final intent = journal.read();
          if (intent != null &&
              intent.actorId == user.id &&
              intent.command.requestId == command.requestId) {
            journal.complete(user.id, command, prior);
          }
          return prior;
        }
        if (await setup.cancelled(_session, command))
          throw StateError('Opening draft was cancelled');
        journal.stage(user.id, command);
        final approval = await setup.approve(_session, pin, command);
        final id = await setup.post(_session, command, approval: approval);
        if (await setup.committed(_session, command) != id)
          throw StateError('Opening outcome not confirmed');
        journal.complete(user.id, command, id);
        return id;
      });
  @override
  Future<void> cancelOpening(String reason) => owner.use((db) async {
    final auth = Authentication(db, runtime),
        setup = AccountSetup(Authentication(db, runtime));
    final user = await auth.current(_session);
    final journal = AccountRequestJournal(owner.home),
        intent = AccountRequestJournal(owner.home).read();
    if (intent == null) return;
    if (intent.actorId != user.id)
      throw StateError('Original Admin must resolve this pending request');
    await setup.cancel(_session, intent.command, reason);
    journal.archiveCancelled(user.id, intent.command);
  });
}
