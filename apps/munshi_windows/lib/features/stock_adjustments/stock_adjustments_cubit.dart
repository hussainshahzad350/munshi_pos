import 'package:bloc/bloc.dart';
import 'stock_adjustments_repository.dart';

enum StockAdjustmentsTab { stockCount, supplierClaim }

class StockAdjustmentsState {
  final bool busy;
  final StockAdjustmentsTab tab;
  final StockAdjustmentsSnapshot? snapshot;
  final String? selectedProductId;
  final String? selectedSupplierId;
  final String claimReason;
  final String? notice;
  final String? error;

  const StockAdjustmentsState({
    this.busy = false,
    this.tab = StockAdjustmentsTab.stockCount,
    this.snapshot,
    this.selectedProductId,
    this.selectedSupplierId,
    this.claimReason = 'damaged',
    this.notice,
    this.error,
  });

  StockAdjustmentProduct? get selectedProduct {
    final id = selectedProductId;
    final list = snapshot?.products ?? const [];
    if (id == null) return list.isEmpty ? null : list.first;
    for (final p in list) {
      if (p.id == id) return p;
    }
    return list.isEmpty ? null : list.first;
  }

  StockAdjustmentsState copyWith({
    bool? busy,
    StockAdjustmentsTab? tab,
    StockAdjustmentsSnapshot? snapshot,
    String? selectedProductId,
    String? selectedSupplierId,
    String? claimReason,
    String? notice,
    bool clearNotice = false,
    String? error,
    bool clearError = false,
  }) => StockAdjustmentsState(
    busy: busy ?? this.busy,
    tab: tab ?? this.tab,
    snapshot: snapshot ?? this.snapshot,
    selectedProductId: selectedProductId ?? this.selectedProductId,
    selectedSupplierId: selectedSupplierId ?? this.selectedSupplierId,
    claimReason: claimReason ?? this.claimReason,
    notice: clearNotice ? null : (notice ?? this.notice),
    error: clearError ? null : (error ?? this.error),
  );
}

class StockAdjustmentsCubit extends Cubit<StockAdjustmentsState> {
  final StockAdjustmentsRepository repository;
  final String actorId;
  final String Function() todayIso;
  bool _working = false;

  StockAdjustmentsCubit(
    this.repository, {
    required this.actorId,
    String Function()? todayIso,
  }) : todayIso =
           todayIso ?? (() => DateTime.now().toIso8601String().substring(0, 10)),
       super(const StockAdjustmentsState());

  void selectTab(StockAdjustmentsTab tab) =>
      emit(state.copyWith(tab: tab, clearError: true, clearNotice: true));

  void selectProduct(String? id) =>
      emit(state.copyWith(selectedProductId: id, clearError: true));

  @override
  void emit(StockAdjustmentsState state) {
    if (isClosed) return;
    super.emit(state);
  }

  void selectSupplier(String? id) =>
      emit(state.copyWith(selectedSupplierId: id, clearError: true));

  void selectClaimReason(String reason) =>
      emit(state.copyWith(claimReason: reason, clearError: true));

  Future<void> load() async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final snap = await repository.loadSnapshot(actorId: actorId);
      emit(
        state.copyWith(
          busy: false,
          snapshot: snap,
          selectedProductId:
              state.selectedProductId ??
              (snap.products.isEmpty ? null : snap.products.first.id),
          selectedSupplierId:
              state.selectedSupplierId ??
              (snap.suppliers.isEmpty ? null : snap.suppliers.first.id),
          clearError: true,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error: 'Could not load stock balances and suppliers.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  Future<void> postCountShortage({
    required String countedText,
    required String note,
  }) async {
    if (_working) return;
    final product = state.selectedProduct;
    final counted = int.tryParse(countedText.trim());
    if (product == null) {
      emit(state.copyWith(error: 'Select a product first.'));
      return;
    }
    if (counted == null || counted < 0) {
      emit(state.copyWith(error: 'Enter a valid non-negative counted quantity.'));
      return;
    }
    _working = true;
    emit(state.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final docId = await repository.postCountShortage(
        actorId: actorId,
        date: todayIso(),
        productId: product.id,
        countedQuantityBase: counted,
        note: note,
      );
      final snap = await repository.loadSnapshot(actorId: actorId);
      emit(
        state.copyWith(
          busy: false,
          snapshot: snap,
          notice: 'Stock-count shortage posted: $docId',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          busy: false,
          error: e is ArgumentError
              ? '${e.message}'
              : 'Could not post stock-count adjustment.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  Future<void> postSupplierClaim({
    required String quantityText,
    required String claimReference,
  }) async {
    if (_working) return;
    final product = state.selectedProduct;
    final supplierId = state.selectedSupplierId;
    final qty = int.tryParse(quantityText.trim());
    if (product == null) {
      emit(state.copyWith(error: 'Select a product first.'));
      return;
    }
    if (supplierId == null || supplierId.isEmpty) {
      emit(state.copyWith(error: 'Select a supplier first.'));
      return;
    }
    if (qty == null || qty <= 0) {
      emit(state.copyWith(error: 'Enter a positive claim quantity.'));
      return;
    }
    _working = true;
    emit(state.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final docId = await repository.postSupplierClaim(
        actorId: actorId,
        date: todayIso(),
        supplierId: supplierId,
        productId: product.id,
        quantityBase: qty,
        reason: state.claimReason,
        claimReference: claimReference,
      );
      final snap = await repository.loadSnapshot(actorId: actorId);
      emit(
        state.copyWith(
          busy: false,
          snapshot: snap,
          notice: 'Supplier claim posted: $docId',
          clearError: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          busy: false,
          error: e is ArgumentError
              ? '${e.message}'
              : 'Could not post supplier claim.',
        ),
      );
    } finally {
      _working = false;
    }
  }
}
