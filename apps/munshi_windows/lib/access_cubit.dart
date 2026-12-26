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
import 'package:bloc/bloc.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/account_setup.dart';
import 'package:pos_core/exact.dart';
import 'access_repository.dart';
import 'package:pos_data/user_management.dart';
import 'package:pos_data/local_backups.dart';

enum AccessPage {
  starting,
  unavailable,
  setup,
  login,
  recovery,
  code,
  workspace,
  shopSetup,
  openings,
  openingReview,
  users,
  backups,
  retention,
  cleanupReview,
  restore,
  catalogue,
  productForm,
  metadata,
  prices,
  stock,
  stockOpening,
  stockLoss,
  suppliers,
  supplier,
  supplierPurchase,
  supplierForm,
  supplierOpening,
  purchaseSource,
}

/// PINs and bearer sessions never enter emitted state. The one-time offline code
/// is retained only while its acknowledgement page is visible.
class AccessState {
  final AccessPage page;
  final bool busy;
  final AccessUser? user;
  final String? error, code, notice;
  final List<({String id, String name})> drawers;
  final OpeningOverview? openings;
  final AccountOpeningCommand? openingDraft;
  final List<ManagedUser> users;
  final LocalBackupStatus? backups;
  final BackupScheduleStatus? schedule;
  final ExternalBackupStatus? external;
  final RetentionPreview? retention;
  final CleanupPlan? cleanupPlan;
  final CleanupResult? cleanupResult;
  final bool cleanupAttention;
  final RestoreFlow? restoreFlow;
  final CataloguePage? catalogue;
  final PendingProduct? product;
  final MetadataFlow? metadata;
  final PriceFlow? priceFlow;
  final StockReview? stock;
  final StockOpeningFlow? stockOpening;
  final StockLossFlow? stockLoss;
  final SupplierPage? suppliers;
  final SupplierOpeningFlow? supplierOpening;
  final PurchaseSourceFlow? purchaseSource;
  final PendingSupplier? supplierDraft;
  final SupplierReview? supplierReview;
  final SupplierPurchaseReview? supplierPurchase;
  final String supplierSearch;
  final String? supplierAfterId;
  const AccessState(
    this.page, {
    this.busy = false,
    this.user,
    this.error,
    this.code,
    this.notice,
    this.drawers = const [],
    this.openings,
    this.openingDraft,
    this.users = const [],
    this.backups,
    this.schedule,
    this.external,
    this.retention,
    this.cleanupPlan,
    this.cleanupResult,
    this.cleanupAttention = false,
    this.restoreFlow,
    this.catalogue,
    this.product,
    this.metadata,
    this.priceFlow,
    this.stock,
    this.stockOpening,
    this.stockLoss,
    this.suppliers,
    this.supplierOpening,
    this.purchaseSource,
    this.supplierDraft,
    this.supplierReview,
    this.supplierPurchase,
    this.supplierSearch = '',
    this.supplierAfterId,
  });
  AccessState withSchedule(BackupScheduleStatus value) => AccessState(
    page,
    busy: busy,
    user: user,
    error: error,
    code: code,
    notice: notice,
    drawers: drawers,
    openings: openings,
    openingDraft: openingDraft,
    users: users,
    backups: user?.role == 'admin' && page == AccessPage.backups
        ? (value.localStatus ?? backups)
        : backups,
    schedule: value,
    external: external,
    retention: retention,
    cleanupPlan: cleanupPlan,
    cleanupResult: cleanupResult,
    cleanupAttention: cleanupAttention,
    restoreFlow: restoreFlow,
    catalogue: catalogue,
    product: product,
    metadata: metadata,
    priceFlow: priceFlow,
    stock: stock,
    stockOpening: stockOpening,
    stockLoss: stockLoss,
    suppliers: suppliers,
    supplierOpening: supplierOpening,
    purchaseSource: purchaseSource,
    supplierDraft: supplierDraft,
    supplierReview: supplierReview,
    supplierPurchase: supplierPurchase,
    supplierSearch: supplierSearch,
    supplierAfterId: supplierAfterId,
  );
  AccessState withExternal(ExternalBackupStatus value) => AccessState(
    page,
    busy: busy,
    user: user,
    error: error,
    code: code,
    notice: notice,
    drawers: drawers,
    openings: openings,
    openingDraft: openingDraft,
    users: users,
    backups: backups,
    schedule: schedule,
    external: value,
    retention: retention,
    cleanupPlan: cleanupPlan,
    cleanupResult: cleanupResult,
    cleanupAttention: cleanupAttention,
    restoreFlow: restoreFlow,
    catalogue: catalogue,
    product: product,
    metadata: metadata,
    priceFlow: priceFlow,
    stock: stock,
    stockOpening: stockOpening,
    stockLoss: stockLoss,
    suppliers: suppliers,
    supplierOpening: supplierOpening,
    purchaseSource: purchaseSource,
    supplierDraft: supplierDraft,
    supplierReview: supplierReview,
    supplierPurchase: supplierPurchase,
    supplierSearch: supplierSearch,
    supplierAfterId: supplierAfterId,
  );
  AccessState withCleanupAttention(bool value) => AccessState(
    page,
    busy: busy,
    user: user,
    error: error,
    code: code,
    notice: notice,
    drawers: drawers,
    openings: openings,
    openingDraft: openingDraft,
    users: users,
    backups: backups,
    schedule: schedule,
    external: external,
    retention: retention,
    cleanupPlan: cleanupPlan,
    cleanupResult: cleanupResult,
    cleanupAttention: value,
    restoreFlow: restoreFlow,
    catalogue: catalogue,
    product: product,
    metadata: metadata,
    priceFlow: priceFlow,
    stock: stock,
    stockOpening: stockOpening,
    stockLoss: stockLoss,
    suppliers: suppliers,
    supplierOpening: supplierOpening,
    purchaseSource: purchaseSource,
    supplierDraft: supplierDraft,
    supplierReview: supplierReview,
    supplierPurchase: supplierPurchase,
    supplierSearch: supplierSearch,
    supplierAfterId: supplierAfterId,
  );
}

class AccessCubit extends Cubit<AccessState> {
  final AccessRepository repository;
  final Duration idleTimeout;
  final Stopwatch _elapsed = Stopwatch()..start();
  Timer? _timer;
  int _epoch = 0, _lastInput = 0, _lastVerified = 0;
  bool _working = false, _checking = false;
  String? _shopRequest;
  String? _limitRequest;
  AccessCubit(
    this.repository, {
    this.idleTimeout = const Duration(minutes: 5),
    bool automaticTimer = true,
  }) : super(const AccessState(AccessPage.starting)) {
    if (automaticTimer) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => checkIdle());
    }
  }
  bool _live(int epoch) => !isClosed && epoch == _epoch;
  int get privacyGeneration => _epoch;

  Future<void> _run(
    Future<AccessState> Function() action,
    String failure,
  ) async {
    if (_working || isClosed) return;
    _working = true;
    final epoch = _epoch;
    final prior = state;
    emit(
      AccessState(
        prior.page,
        busy: true,
        user: prior.user,
        code: prior.code,
        notice: prior.notice,
        drawers: prior.drawers,
        openings: prior.openings,
        openingDraft: prior.openingDraft,
        users: prior.users,
        backups: prior.backups,
        schedule: prior.schedule,
        external: prior.external,
        retention: prior.retention,
        cleanupPlan: prior.cleanupPlan,
        cleanupResult: prior.cleanupResult,
        cleanupAttention: prior.cleanupAttention,
        restoreFlow: prior.restoreFlow,
        catalogue: prior.catalogue,
        product: prior.product,
        metadata: prior.metadata,
        priceFlow: prior.priceFlow,
        stock: prior.stock,
        stockOpening: prior.stockOpening,
        stockLoss: prior.stockLoss,
        suppliers: prior.suppliers,
        supplierOpening: prior.supplierOpening,
        purchaseSource: prior.purchaseSource,
        supplierDraft: prior.supplierDraft,
        supplierReview: prior.supplierReview,
        supplierPurchase: prior.supplierPurchase,
        supplierSearch: prior.supplierSearch,
        supplierAfterId: prior.supplierAfterId,
      ),
    );
    try {
      final result = await action();
      if (_live(epoch)) {
        _lastInput = _lastVerified = _elapsed.elapsedMilliseconds;
        emit(result);
      } else {
        // A login completing after lock/focus loss must not revive a session.
        await repository.lock();
      }
    } catch (_) {
      if (_live(epoch))
        emit(
          AccessState(
            prior.page,
            user: prior.user,
            code: prior.code,
            error: failure,
            notice: prior.notice,
            drawers: prior.drawers,
            openings: prior.openings,
            openingDraft: prior.openingDraft,
            users: prior.users,
            backups: prior.backups,
            schedule: prior.schedule,
            external: prior.external,
            retention: prior.retention,
            cleanupPlan: prior.cleanupPlan,
            cleanupResult: prior.cleanupResult,
            cleanupAttention: prior.cleanupAttention,
            restoreFlow: prior.restoreFlow,
            catalogue: prior.catalogue,
            product: prior.product,
            metadata: prior.metadata,
            priceFlow: prior.priceFlow,
            stock: prior.stock,
            stockOpening: prior.stockOpening,
            stockLoss: prior.stockLoss,
            suppliers: prior.suppliers,
            supplierOpening: prior.supplierOpening,
            purchaseSource: prior.purchaseSource,
            supplierDraft: prior.supplierDraft,
            supplierReview: prior.supplierReview,
            supplierPurchase: prior.supplierPurchase,
            supplierSearch: prior.supplierSearch,
            supplierAfterId: prior.supplierAfterId,
          ),
        );
    } finally {
      _working = false;
    }
  }

  Future<void> start() => _run(() async {
    try {
      return AccessState(
        await repository.start() ? AccessPage.setup : AccessPage.login,
      );
    } catch (_) {
      return const AccessState(AccessPage.unavailable);
    }
  }, '');
  Future<void> openCatalogue({String search = '', String? afterId}) => _run(
    () async => AccessState(
      AccessPage.catalogue,
      user: await repository.current(),
      catalogue: await repository.catalogue(search, afterId),
    ),
    'catalogueFailed',
  );

  Future<void> openMetadata([CatalogueItem? product]) => _run(
    () async => AccessState(
      AccessPage.metadata,
      user: await repository.current(),
      metadata: await repository.metadata(product),
    ),
    'metadataFailed',
  );
  Future<void> stageMetadata(CatalogueCommand command) => _run(() async {
    await repository.stageMetadata(command);
    return AccessState(
      AccessPage.metadata,
      user: await repository.current(),
      metadata: await repository.metadata(state.metadata?.product),
    );
  }, 'metadataFailed');
  Future<void> applyMetadata() => _run(() async {
    final flow = state.metadata!;
    await repository.applyMetadata(flow.review!.command);
    return AccessState(
      AccessPage.metadata,
      user: await repository.current(),
      metadata: await repository.metadata(flow.product),
    );
  }, 'metadataFailed');
  Future<void> dismissMetadata() => _run(() async {
    final flow = state.metadata!;
    final live = await repository.metadata(flow.product);
    if (!flow.review!.saved && live.review?.saved == true) {
      return AccessState(
        AccessPage.metadata,
        user: await repository.current(),
        metadata: live,
      );
    }
    await repository.dismissMetadata(flow.review!.command);
    return AccessState(
      AccessPage.metadata,
      user: await repository.current(),
      metadata: await repository.metadata(flow.product),
    );
  }, 'metadataFailed');

  Future<void> openSuppliers({String search = '', String? afterId}) => _run(
    () async => AccessState(
      AccessPage.suppliers,
      user: await repository.current(),
      suppliers: await repository.suppliers(search, afterId),
      supplierSearch: search,
      supplierAfterId: afterId,
    ),
    'supplierFailed',
  );
  Future<void> openSupplier(
    String id, {
    String? entryAfterId,
    String? sourceAfterId,
  }) => _run(
    () async => AccessState(
      AccessPage.supplier,
      user: await repository.current(),
      suppliers: state.suppliers,
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
      supplierReview: await repository.supplier(
        id,
        entryAfterId,
        sourceAfterId,
      ),
    ),
    'supplierFailed',
  );
  Future<void> openSupplierPurchase(
    String supplierId,
    String sourceId, {
    String? afterId,
  }) => _run(
    () async => AccessState(
      AccessPage.supplierPurchase,
      user: await repository.current(),
      suppliers: state.suppliers,
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
      supplierReview: state.supplierReview,
      supplierPurchase: await repository.supplierPurchase(
        supplierId,
        sourceId,
        afterId,
      ),
    ),
    'supplierFailed',
  );

  Future<void> openStockLoss(String productId) => _run(
    () async => AccessState(
      AccessPage.stockLoss,
      user: await repository.current(),
      stockLoss: await repository.stockLoss(productId),
    ),
    'stockLossFailed',
  );
  Future<void> reviewLossLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) => _run(() async {
    final id = state.stockLoss!.product.id;
    await repository.reviewLossLimit(requestId, role, maximumPaisa);
    return AccessState(
      AccessPage.stockLoss,
      user: await repository.current(),
      stockLoss: await repository.stockLoss(id),
    );
  }, 'stockLossFailed');
  Future<void> stageStockLoss(StockLossInput command) => _run(() async {
    await repository.stageStockLoss(command);
    return AccessState(
      AccessPage.stockLoss,
      user: await repository.current(),
      stockLoss: await repository.stockLoss(command.productId),
    );
  }, 'stockLossFailed');
  Future<void> applyStockLoss(String pin) => _run(() async {
    final flow = state.stockLoss!;
    await repository.applyStockLoss(flow.pending!.command, pin);
    return AccessState(
      AccessPage.stockLoss,
      user: await repository.current(),
      stockLoss: await repository.stockLoss(flow.product.id),
    );
  }, 'stockLossFailed');
  Future<void> dismissStockLoss() => _run(() async {
    final flow = state.stockLoss!,
        live = await repository.stockLoss(state.stockLoss!.product.id);
    if (flow.pending!.saved || live.pending?.saved != true)
      await repository.dismissStockLoss(
        flow.pending!.command,
        flow.pending!.saved,
      );
    return AccessState(
      AccessPage.stockLoss,
      user: await repository.current(),
      stockLoss: await repository.stockLoss(flow.product.id),
    );
  }, 'stockLossFailed');

  Future<AccessState> _purchaseSourceState(
    String id, {
    String search = '',
    String? afterId,
  }) async => AccessState(
    AccessPage.purchaseSource,
    user: await repository.current(),
    supplierSearch: state.supplierSearch,
    supplierAfterId: state.supplierAfterId,
    purchaseSource: await repository.purchaseSource(id, search, afterId),
  );

  Future<void> openPurchaseSource(
    String id, {
    String search = '',
    String? afterId,
  }) => _run(
    () => _purchaseSourceState(id, search: search, afterId: afterId),
    'purchaseSourceFailed',
  );

  Future<void> stagePurchaseSource(PurchaseSourceCommand command) =>
      _run(() async {
        await repository.stagePurchaseSource(command);
        return _purchaseSourceState(command.supplierId);
      }, 'purchaseSourceFailed');

  Future<void> savePurchaseSource() async {
    final pending = state.purchaseSource?.pending;
    if (pending == null || pending.saved) return;
    final command = pending.command;
    await _run(() async {
      await repository.savePurchaseSource(command);
      return _purchaseSourceState(command.supplierId);
    }, 'purchaseSourceFailed');
  }

  Future<void> dismissPurchaseSource() => _run(() async {
    final pending = state.purchaseSource!.pending!;
    final id = pending.command.supplierId;
    final live = await repository.purchaseSource(id, '', null);
    if (pending.saved || live.pending?.saved != true) {
      await repository.dismissPurchaseSource(pending.command, pending.saved);
    }
    return _purchaseSourceState(id);
  }, 'purchaseSourceFailed');

  Future<void> openSupplierOpening(String supplierId) => _run(
    () async => AccessState(
      AccessPage.supplierOpening,
      user: await repository.current(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
      supplierOpening: await repository.supplierOpening(supplierId),
    ),
    'supplierOpeningFailed',
  );
  Future<void> reviewSupplierOpeningLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) => _run(() async {
    final id = state.supplierOpening!.supplier.id;
    await repository.reviewSupplierOpeningLimit(requestId, role, maximumPaisa);
    return AccessState(
      AccessPage.supplierOpening,
      user: await repository.current(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
      supplierOpening: await repository.supplierOpening(id),
    );
  }, 'supplierOpeningFailed');
  Future<void> stageSupplierOpening(SupplierOpeningCommand command) =>
      _run(() async {
        await repository.stageSupplierOpening(command);
        return AccessState(
          AccessPage.supplierOpening,
          user: await repository.current(),
          supplierSearch: state.supplierSearch,
          supplierAfterId: state.supplierAfterId,
          supplierOpening: await repository.supplierOpening(command.supplierId),
        );
      }, 'supplierOpeningFailed');
  Future<void> applySupplierOpening(String pin) => _run(() async {
    final flow = state.supplierOpening!;
    await repository.applySupplierOpening(flow.pending!.command, pin);
    return AccessState(
      AccessPage.supplierOpening,
      user: await repository.current(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
      supplierOpening: await repository.supplierOpening(flow.supplier.id),
    );
  }, 'supplierOpeningFailed');
  Future<void> dismissSupplierOpening() => _run(() async {
    final flow = state.supplierOpening!,
        live = await repository.supplierOpening(
          state.supplierOpening!.supplier.id,
        );
    if (flow.pending!.saved || live.pending?.saved != true)
      await repository.dismissSupplierOpening(
        flow.pending!.command,
        flow.pending!.saved,
      );
    return AccessState(
      AccessPage.supplierOpening,
      user: await repository.current(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
      supplierOpening: await repository.supplierOpening(flow.supplier.id),
    );
  }, 'supplierOpeningFailed');

  Future<void> openStockOpening(String productId) => _run(
    () async => AccessState(
      AccessPage.stockOpening,
      user: await repository.current(),
      stockOpening: await repository.stockOpening(productId),
    ),
    'stockOpeningFailed',
  );
  Future<void> reviewStockLimit(
    String requestId,
    String role,
    int maximumPaisa,
  ) => _run(() async {
    final id = state.stockOpening!.product.id;
    await repository.reviewStockLimit(requestId, role, maximumPaisa);
    return AccessState(
      AccessPage.stockOpening,
      user: await repository.current(),
      stockOpening: await repository.stockOpening(id),
    );
  }, 'stockOpeningFailed');
  Future<void> stageStockOpening(StockOpeningCommand command) => _run(() async {
    await repository.stageStockOpening(command);
    return AccessState(
      AccessPage.stockOpening,
      user: await repository.current(),
      stockOpening: await repository.stockOpening(command.productId),
    );
  }, 'stockOpeningFailed');
  Future<void> applyStockOpening(String pin) => _run(() async {
    final flow = state.stockOpening!;
    await repository.applyStockOpening(flow.pending!.command, pin);
    return AccessState(
      AccessPage.stockOpening,
      user: await repository.current(),
      stockOpening: await repository.stockOpening(flow.product.id),
    );
  }, 'stockOpeningFailed');
  Future<void> dismissStockOpening() => _run(() async {
    final flow = state.stockOpening!,
        live = await repository.stockOpening(state.stockOpening!.product.id);
    if (flow.pending!.saved || live.pending?.saved != true)
      await repository.dismissStockOpening(
        flow.pending!.command,
        flow.pending!.saved,
      );
    return AccessState(
      AccessPage.stockOpening,
      user: await repository.current(),
      stockOpening: await repository.stockOpening(flow.product.id),
    );
  }, 'stockOpeningFailed');

  Future<void> openStock(String productId, {String? afterId}) => _run(
    () async => AccessState(
      AccessPage.stock,
      user: await repository.current(),
      stock: await repository.stockReview(productId, afterId),
    ),
    'stockFailed',
  );

  Future<void> openPrices(CatalogueItem product) => _run(
    () async => AccessState(
      AccessPage.prices,
      user: await repository.current(),
      priceFlow: await repository.prices(product),
    ),
    'priceFailed',
  );
  Future<void> stagePrice(PriceCommand command) => _run(() async {
    await repository.stagePrice(command);
    return AccessState(
      AccessPage.prices,
      user: await repository.current(),
      priceFlow: await repository.prices(state.priceFlow!.product),
    );
  }, 'priceFailed');
  Future<void> applyPrice() => _run(() async {
    final flow = state.priceFlow!;
    await repository.applyPrice(flow.review!.command);
    return AccessState(
      AccessPage.prices,
      user: await repository.current(),
      priceFlow: await repository.prices(flow.product),
    );
  }, 'priceFailed');
  Future<void> dismissPrice() => _run(() async {
    final flow = state.priceFlow!,
        live = await repository.prices(state.priceFlow!.product);
    if (!flow.review!.saved && live.review?.saved == true)
      return AccessState(
        AccessPage.prices,
        user: await repository.current(),
        priceFlow: live,
      );
    await repository.dismissPrice(flow.review!.command);
    return AccessState(
      AccessPage.prices,
      user: await repository.current(),
      priceFlow: await repository.prices(flow.product),
    );
  }, 'priceFailed');

  Future<void> openSupplierForm() => _run(
    () async => AccessState(
      AccessPage.supplierForm,
      user: await repository.current(),
      supplierDraft: await repository.pendingSupplier(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
    ),
    'supplierCreateFailed',
  );
  Future<void> stageSupplier(SupplierCommand command) => _run(() async {
    await repository.stageSupplier(command);
    return AccessState(
      AccessPage.supplierForm,
      user: await repository.current(),
      supplierDraft: await repository.pendingSupplier(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
    );
  }, 'supplierCreateFailed');
  Future<void> saveSupplier() => _run(() async {
    await repository.saveSupplier(state.supplierDraft!.command);
    return AccessState(
      AccessPage.supplierForm,
      user: await repository.current(),
      supplierDraft: await repository.pendingSupplier(),
      supplierSearch: state.supplierSearch,
      supplierAfterId: state.supplierAfterId,
    );
  }, 'supplierCreateFailed');
  Future<void> dismissSupplier() => _run(() async {
    final prior = state.supplierDraft!,
        live = await repository.pendingSupplier();
    if (!prior.saved && live?.saved == true)
      return AccessState(
        AccessPage.supplierForm,
        user: await repository.current(),
        supplierDraft: live,
        supplierSearch: state.supplierSearch,
        supplierAfterId: state.supplierAfterId,
      );
    await repository.dismissSupplier(prior.command, prior.saved);
    return prior.saved
        ? AccessState(
            AccessPage.suppliers,
            user: await repository.current(),
            suppliers: await repository.suppliers(
              state.supplierSearch,
              state.supplierAfterId,
            ),
            supplierSearch: state.supplierSearch,
            supplierAfterId: state.supplierAfterId,
          )
        : AccessState(
            AccessPage.supplierForm,
            user: await repository.current(),
            supplierSearch: state.supplierSearch,
            supplierAfterId: state.supplierAfterId,
          );
  }, 'supplierCreateFailed');

  Future<void> openProduct() => _run(
    () async => AccessState(
      AccessPage.productForm,
      user: await repository.current(),
      product: await repository.pendingProduct(),
    ),
    'productFailed',
  );
  Future<void> stageProduct(ProductCommand command) => _run(() async {
    await repository.stageProduct(command);
    return AccessState(
      AccessPage.productForm,
      user: await repository.current(),
      product: await repository.pendingProduct(),
    );
  }, 'productFailed');
  Future<void> saveProduct() => _run(() async {
    await repository.saveProduct(state.product!.command);
    return AccessState(
      AccessPage.productForm,
      user: await repository.current(),
      product: await repository.pendingProduct(),
    );
  }, 'productFailed');
  Future<void> dismissProduct() => _run(() async {
    final prior = state.product!;
    final live = await repository.pendingProduct();
    if (!prior.saved && live?.saved == true) {
      return AccessState(
        AccessPage.productForm,
        user: await repository.current(),
        product: live,
      );
    }
    await repository.dismissProduct(prior.command);
    return prior.saved
        ? AccessState(
            AccessPage.catalogue,
            user: await repository.current(),
            catalogue: await repository.catalogue('', null),
          )
        : AccessState(AccessPage.productForm, user: await repository.current());
  }, 'productFailed');

  Future<void> openUsers() => _run(
    () async => AccessState(
      AccessPage.users,
      user: await repository.current(),
      users: await repository.users(),
    ),
    'usersFailed',
  );
  String? _backupRequest;
  String? _scheduleRequest, _scheduleEffect;
  Future<void> newBackup() async {
    if (_working) return;
    _backupRequest = null;
    await createBackup();
  }

  Future<void> openBackups() => _run(
    () async => AccessState(
      AccessPage.backups,
      user: await repository.current(),
      backups: await repository.backupStatus(),
      schedule: await repository.scheduleStatus(),
      external: await repository.externalStatus(),
    ),
    'backupFailed',
  );
  Future<void> openRetention() => _run(() async {
    final user = await repository.current();
    if (user.role != 'admin') throw StateError('Admin required');
    return AccessState(AccessPage.retention, user: user);
  }, 'retentionFailed');
  Future<void> openRestore() => _run(() async {
    final user = await repository.current();
    if (user.role != 'admin') throw StateError('Admin required');
    return AccessState(
      AccessPage.restore,
      user: user,
      restoreFlow: RestoreFlow(history: await repository.restoreHistory()),
    );
  }, 'restoreFailed');
  Future<void> reviewRestore(String path, String reason) => _run(
    () async => AccessState(
      AccessPage.restore,
      user: state.user,
      restoreFlow: RestoreFlow(
        review: await repository.reviewRestore(path, reason),
        history: state.restoreFlow?.history ?? const [],
      ),
    ),
    'restoreFailed',
  );
  Future<void> applyRestore(String pin) => _run(() async {
    try {
      final result = await repository.applyRestore(
        state.restoreFlow!.review!,
        pin,
      );
      return AccessState(
        AccessPage.login,
        notice: result.outcome.name == 'installed'
            ? 'restoreSaved'
            : 'restoreCheck',
      );
    } catch (_) {
      try {
        await repository.lock();
      } catch (_) {
        /* Keep UI locked. */
      }
      try {
        await repository.start();
        return const AccessState(AccessPage.login, notice: 'restoreCheck');
      } catch (_) {
        return const AccessState(AccessPage.unavailable);
      }
    }
  }, 'restoreFailed');
  Future<void> previewRetention(int latest, int days) => _run(
    () async => AccessState(
      AccessPage.retention,
      user: state.user,
      retention: await repository.previewRetention(latest, days),
    ),
    'retentionFailed',
  );
  Future<void> reviewCleanup(int latest, int days) => _run(
    () async => AccessState(
      AccessPage.cleanupReview,
      user: state.user,
      cleanupPlan: await repository.freezeCleanup(latest, days),
    ),
    'cleanupFailed',
  );
  Future<void> applyCleanup(String pin) => _run(() async {
    final plan = state.cleanupPlan!;
    final result = await repository.applyCleanup(plan, pin);
    return AccessState(
      AccessPage.cleanupReview,
      user: state.user,
      cleanupPlan: plan,
      cleanupResult: result,
    );
  }, 'cleanupFailed');
  Future<void> saveSchedule(bool enabled, int minutes) => _run(() async {
    final revision = state.schedule?.revision ?? 0,
        effect = '$enabled/$minutes/${state.schedule?.revision ?? 0}';
    if (_scheduleEffect != effect) {
      _scheduleEffect = effect;
      _scheduleRequest = 'schedule-${secureHex(16)}';
    }
    final result = await repository.saveSchedule(
      _scheduleRequest!,
      enabled,
      minutes,
      revision,
    );
    _scheduleEffect = _scheduleRequest = null;
    return AccessState(
      AccessPage.backups,
      user: state.user,
      backups: state.backups,
      schedule: result,
      notice: 'scheduleSaved',
    );
  }, 'backupFailed');
  Future<void> saveExternal(bool enabled, String path) => _run(() async {
    final value = await repository.saveExternal(
      'external-review-${secureHex(16)}',
      enabled,
      path,
      state.external?.revision ?? 0,
    );
    return AccessState(
      AccessPage.backups,
      user: state.user,
      backups: state.backups,
      schedule: state.schedule,
      external: value,
      notice: 'externalSaved',
    );
  }, 'backupFailed');
  Future<void> copyExternal() => _run(() async {
    final value = await repository.copyExternalNow();
    return AccessState(
      AccessPage.backups,
      user: state.user,
      backups: await repository.backupStatus(),
      schedule: state.schedule,
      external: value,
      notice: value.phase == 'verified' ? 'externalVerified' : 'externalFailed',
    );
  }, 'backupFailed');
  Future<void> createBackup() => _run(() async {
    _backupRequest ??= 'backup-${secureHex(16)}';
    final result = await repository.createBackup(_backupRequest!);
    _backupRequest = null;
    return AccessState(
      AccessPage.backups,
      user: state.user,
      backups: result,
      notice: 'backupSaved',
      schedule: state.schedule,
      external: state.external,
    );
  }, 'backupFailed');
  Future<void> createUser(
    String requestId,
    String username,
    String name,
    String role,
    String pin,
  ) => _run(() async {
    await repository.createUser(requestId, username, name, role, pin);
    return AccessState(
      AccessPage.users,
      user: state.user,
      users: await repository.users(),
      notice: 'userSaved',
    );
  }, 'usersFailed');
  Future<void> changeUser(
    String requestId,
    ManagedUser expected,
    String role,
    bool active,
    String reason,
  ) => _run(() async {
    await repository.changeUser(requestId, expected, role, active, reason);
    // Self-role/status changes revoke the session; immediately return to unlock.
    if (expected.id == state.user?.id) {
      await repository.lock();
      return const AccessState(AccessPage.login, notice: 'userSaved');
    }
    return AccessState(
      AccessPage.users,
      user: state.user,
      users: await repository.users(),
      notice: 'userSaved',
    );
  }, 'usersFailed');
  Future<void> setup(String username, String name, String pin) =>
      _run(() async {
        final code = await repository.setup(username, name, pin);
        return code == null
            ? const AccessState(AccessPage.login, notice: 'setupSaved')
            : AccessState(AccessPage.code, code: code);
      }, 'setupFailed');
  Future<void> login(String username, String pin) => _run(() async {
    final user = await repository.login(username, pin);
    if (user.needsShopSetup && user.role == 'admin') {
      return AccessState(
        AccessPage.shopSetup,
        user: user,
        drawers: await repository.cashDrawers(),
      );
    }
    return AccessState(
      AccessPage.workspace,
      user: user,
      notice: user.needsShopSetup ? 'adminSetupNeeded' : null,
    );
  }, 'loginFailed');
  Future<void> saveShop(
    String name,
    String phone,
    String registerName,
    String? cashId,
  ) => _run(() async {
    _shopRequest ??= 'shop-${secureHex(16)}';
    final user = await repository.saveShop(
      _shopRequest!,
      name,
      phone,
      registerName,
      cashId,
    );
    return AccessState(AccessPage.workspace, user: user);
  }, 'shopSetupFailed');
  void showRecovery() {
    if (!_working && state.page == AccessPage.login) {
      emit(const AccessState(AccessPage.recovery));
    }
  }

  Future<void> openAccounts() => _run(() async {
    final user = await repository.current();
    final overview = await repository.openings();
    _limitRequest = null;
    return AccessState(AccessPage.openings, user: user, openings: overview);
  }, 'openingFailed');
  Future<void> reviewOpeningLimit(String value) => _run(() async {
    _limitRequest ??= 'opening-cap-${secureHex(16)}';
    await repository.reviewOpeningLimit(_limitRequest!, money(value.trim()));
    final overview = await repository.openings();
    _limitRequest = null;
    return AccessState(
      AccessPage.openings,
      user: state.user,
      openings: overview,
    );
  }, 'openingFailed');
  Future<void> prepareOpening({
    SetupAccount? account,
    required String name,
    required String kind,
    required String provider,
    required bool receiveEnabled,
    required String amount,
    required String date,
    required String note,
  }) => _run(() async {
    final overview = state.openings!;
    if (overview.pending != null || overview.pendingOtherAdmin)
      throw StateError('Resolve pending opening first');
    final command = AccountOpeningCommand(
      requestId: 'opening-${secureHex(16)}',
      date: date.trim(),
      accountId: account?.id ?? 'account-${secureHex(16)}',
      name: name,
      kind: kind,
      provider: provider,
      receiveEnabled: receiveEnabled,
      create: account == null,
      amountPaisa: money(amount.trim()),
      note: note,
    );
    return AccessState(
      AccessPage.openingReview,
      user: state.user,
      openings: overview,
      openingDraft: command,
    );
  }, 'openingFailed');
  void resumeOpening() {
    if (!_working && state.openings?.pending != null)
      emit(
        AccessState(
          AccessPage.openingReview,
          user: state.user,
          openings: state.openings,
          openingDraft: state.openings!.pending,
        ),
      );
  }

  Future<void> postOpening(String pin) => _run(() async {
    final command = state.openingDraft!;
    await repository.postOpening(command, pin);
    return AccessState(
      AccessPage.openings,
      user: state.user,
      openings: await repository.openings(),
      notice: 'openingSaved',
    );
  }, 'openingFailed');
  Future<void> cancelOpening(String reason) => _run(() async {
    await repository.cancelOpening(reason);
    return AccessState(
      AccessPage.openings,
      user: state.user,
      openings: await repository.openings(),
      notice: 'openingCancelled',
    );
  }, 'openingFailed');
  void showWorkspace() {
    if (!_working && state.user != null)
      emit(
        AccessState(
          AccessPage.workspace,
          user: state.user,
          backups: state.backups,
          schedule: state.schedule,
          external: state.external,
        ),
      );
  }

  void showLogin() {
    if (!_working && state.user == null)
      emit(const AccessState(AccessPage.login));
  }

  Future<void> recover(String username, String code, String pin) =>
      _run(() async {
        await repository.recover(username, code, pin);
        return const AccessState(AccessPage.login, notice: 'pinReset');
      }, 'recoveryFailed');
  Future<void> rotate(String pin) => _run(() async {
    final user = await repository.current();
    final code = await repository.rotate('issue-${secureHex(16)}', pin);
    if (code == null) throw StateError('Code unavailable');
    return AccessState(AccessPage.code, user: user, code: code);
  }, 'rotationFailed');
  void acknowledgeCode() {
    if (state.page != AccessPage.code || _working) return;
    emit(
      state.user == null
          ? const AccessState(AccessPage.login, notice: 'setupSaved')
          : AccessState(AccessPage.workspace, user: state.user),
    );
  }

  Future<void> lock({bool automatic = false}) async {
    if (isClosed) return;
    final previous = state.page;
    if (previous == AccessPage.starting || previous == AccessPage.unavailable)
      return;
    final hadAccess = state.user != null || previous == AccessPage.code;
    final epoch = ++_epoch;
    _backupRequest = null;
    _scheduleEffect = _scheduleRequest = null;
    // Erase displayed code and authenticated content before asynchronous I/O.
    if (hadAccess ||
        previous == AccessPage.login ||
        previous == AccessPage.recovery) {
      emit(AccessState(AccessPage.login, notice: automatic ? 'locked' : null));
    } else if (previous == AccessPage.setup) {
      emit(const AccessState(AccessPage.setup));
    }
    try {
      await repository.lock();
    } catch (_) {
      /* UI remains locked. */
    }
    if (previous == AccessPage.setup) {
      try {
        final needsSetup = await repository.start();
        if (_live(epoch))
          emit(AccessState(needsSetup ? AccessPage.setup : AccessPage.login));
      } catch (_) {
        if (_live(epoch)) emit(const AccessState(AccessPage.unavailable));
      }
    }
  }

  void activity() {
    if (state.user == null && state.page != AccessPage.code) return;
    if (_elapsed.elapsedMilliseconds - _lastInput >=
        idleTimeout.inMilliseconds) {
      unawaited(lock(automatic: true));
      return;
    }
    _lastInput = _elapsed.elapsedMilliseconds;
    // Only real input refreshes the domain session; timer ticks never do.
    if (state.user != null &&
        !_checking &&
        !_working &&
        _lastInput - _lastVerified >= 30000) {
      _checking = true;
      final epoch = _epoch;
      repository
          .current()
          .then((_) {
            if (_live(epoch)) _lastVerified = _elapsed.elapsedMilliseconds;
          })
          .catchError((Object _) async {
            if (_live(epoch)) await lock(automatic: true);
          })
          .whenComplete(() => _checking = false);
    }
  }

  void checkIdle() {
    if ((state.user != null || state.page == AccessPage.code) &&
        _elapsed.elapsedMilliseconds - _lastInput >=
            idleTimeout.inMilliseconds) {
      unawaited(lock(automatic: true));
    }
    if (!isClosed && state.schedule != repository.automaticBackupStatus)
      emit(state.withSchedule(repository.automaticBackupStatus));
    if (!isClosed && state.external != repository.externalBackupStatus)
      emit(state.withExternal(repository.externalBackupStatus));
    if (!isClosed && state.cleanupAttention != repository.cleanupNeedsAttention)
      emit(state.withCleanupAttention(repository.cleanupNeedsAttention));
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _epoch++;
    try {
      await repository.close();
    } finally {
      await super.close();
    }
  }
}
