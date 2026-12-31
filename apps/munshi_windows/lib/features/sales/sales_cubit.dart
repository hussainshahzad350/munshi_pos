import 'package:bloc/bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'expiry_policy.dart';
import 'sales_repository.dart';

class SalesState {
  final bool busy;
  final List<SellableProduct> products;
  final List<SalesCustomerOption> customers;
  final List<SalesAccountOption> accounts;
  final List<RecentSaleSummary> recentSales;
  final List<SaleCartLine> cart;
  final String searchQuery;
  final String? selectedCustomerId;
  final String? selectedAccountId;
  final String checkoutDate;
  final bool electronicConfirmed;
  final SaleCheckoutResult? lastResult;
  final String? error;
  final String? notice;

  const SalesState({
    this.busy = false,
    this.products = const [],
    this.customers = const [],
    this.accounts = const [],
    this.recentSales = const [],
    this.cart = const [],
    this.searchQuery = '',
    this.selectedCustomerId,
    this.selectedAccountId,
    required this.checkoutDate,
    this.electronicConfirmed = false,
    this.lastResult,
    this.error,
    this.notice,
  });

  int get totalPaisa => cart.fold<int>(
    0,
    (sum, line) => bounded(sum + line.amountPaisa, maxAmount),
  );

  List<({SaleCartLine line, ExpiryEvaluation evaluation})> get expiryWarnings {
    final warnings = <({SaleCartLine line, ExpiryEvaluation evaluation})>[];
    for (final line in cart) {
      if (line.expiryYearMonth == null || line.expiryYearMonth!.isEmpty) {
        continue;
      }
      try {
        final eval = evaluateMonthYearExpiry(line.expiryYearMonth, checkoutDate);
        if (eval.needsWarning) {
          warnings.add((line: line, evaluation: eval));
        }
      } catch (_) {
        // Invalid format rejected during add/update.
      }
    }
    return warnings;
  }

  /// Automatic E-04 Owner Mode audit note attached when checkout proceeds with
  /// expiring (<=30d) or expired items.
  String? get autoExpiryAuditNote {
    final warnings = expiryWarnings;
    if (warnings.isEmpty) return null;
    final parts = [
      for (final w in warnings)
        '${w.line.productName} (${w.line.productId}): ${w.evaluation.status.name} ${w.evaluation.yearMonth} (month-end ${w.evaluation.lastDayIso})',
    ];
    return 'E-04 Owner Mode non-blocking expiry checkout: ${parts.join('; ')}';
  }

  SalesState copyWith({
    bool? busy,
    List<SellableProduct>? products,
    List<SalesCustomerOption>? customers,
    List<SalesAccountOption>? accounts,
    List<RecentSaleSummary>? recentSales,
    List<SaleCartLine>? cart,
    String? searchQuery,
    String? selectedCustomerId,
    String? selectedAccountId,
    String? checkoutDate,
    bool? electronicConfirmed,
    SaleCheckoutResult? lastResult,
    bool clearLastResult = false,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) => SalesState(
    busy: busy ?? this.busy,
    products: products ?? this.products,
    customers: customers ?? this.customers,
    accounts: accounts ?? this.accounts,
    recentSales: recentSales ?? this.recentSales,
    cart: cart ?? this.cart,
    searchQuery: searchQuery ?? this.searchQuery,
    selectedCustomerId: selectedCustomerId ?? this.selectedCustomerId,
    selectedAccountId: selectedAccountId ?? this.selectedAccountId,
    checkoutDate: checkoutDate ?? this.checkoutDate,
    electronicConfirmed: electronicConfirmed ?? this.electronicConfirmed,
    lastResult: clearLastResult ? null : (lastResult ?? this.lastResult),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// Feature-scoped Cubit for Sales/POS cart & checkout (S10–S14, E-04).
class SalesCubit extends Cubit<SalesState> {
  final SalesRepository repository;
  final String actorId;
  bool _working = false;
  String? _pendingCheckoutRequestId;

  String get _checkoutRequestId =>
      _pendingCheckoutRequestId ??= 'sale-${secureHex(16)}';

  SalesCubit(
    this.repository, {
    required this.actorId,
    String? initialDate,
  }) : super(
         SalesState(
           checkoutDate:
               initialDate ?? DateTime.now().toIso8601String().substring(0, 10),
         ),
       );

  Future<void> load({String? search}) async {
    if (_working) return;
    _working = true;
    final query = search ?? state.searchQuery;
    emit(state.copyWith(busy: true, searchQuery: query, clearError: true));
    try {
      final products = await repository.loadCatalog(
        actorId: actorId,
        search: query,
      );
      final customers = await repository.loadCustomers(actorId: actorId);
      final accounts = await repository.loadReceivingAccounts(actorId: actorId);
      final recent = await repository.loadRecentSales(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          products: products,
          customers: customers,
          accounts: accounts,
          recentSales: recent,
          selectedCustomerId: state.selectedCustomerId ??
              (customers.isNotEmpty ? customers.first.id : null),
          selectedAccountId: state.selectedAccountId ??
              (accounts.isNotEmpty ? accounts.first.id : null),
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'salesLoadFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> scanBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (_working || trimmed.isEmpty) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final product = await repository.lookupBarcode(
        actorId: actorId,
        barcode: trimmed,
      );
      if (isClosed) return;
      if (product == null) {
        emit(state.copyWith(busy: false, error: 'salesBarcodeNotFound'));
        return;
      }
      if (product.savedRatePaisa == null) {
        emit(state.copyWith(busy: false, error: 'salesPriceRequired'));
        return;
      }
      final unit = product.defaultSellUnit;
      final qtyBase = (unit == 'kg' || unit == 'L') ? 1000 : 1;
      final line = SaleCartLine(
        productId: product.id,
        productName: product.name,
        baseUnit: product.baseUnit,
        quantityBase: qtyBase,
        unit: unit,
        ratePaisa: product.savedRatePaisa!,
        expiryYearMonth: product.defaultExpiryYearMonth,
      );
      emit(
        state.copyWith(
          busy: false,
          cart: [...state.cart, line],
          clearLastResult: true,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'salesLoadFailed'));
    } finally {
      _working = false;
    }
  }

  void addProductLine({
    required SellableProduct product,
    required String quantityText,
    required String unit,
    required String rateText,
    String expiryYearMonth = '',
  }) {
    if (_working) return;
    try {
      final qtyBase = quantity(quantityText.trim(), unit);
      final ratePaisa = money(rateText.trim());
      if (qtyBase <= 0 || ratePaisa <= 0) {
        throw ArgumentError('Positive quantity and rate required');
      }
      final trimmedExpiry = expiryYearMonth.trim();
      if (trimmedExpiry.isNotEmpty) {
        parseMonthYearLastDay(trimmedExpiry);
      }
      final line = SaleCartLine(
        productId: product.id,
        productName: product.name,
        baseUnit: product.baseUnit,
        quantityBase: qtyBase,
        unit: unit,
        ratePaisa: ratePaisa,
        expiryYearMonth: trimmedExpiry.isEmpty ? null : trimmedExpiry,
      );
      emit(
        state.copyWith(
          cart: [...state.cart, line],
          clearError: true,
          clearNotice: true,
          clearLastResult: true,
        ),
      );
    } catch (_) {
      emit(state.copyWith(error: 'salesLineInvalid'));
    }
  }

  void removeCartLine(int index) {
    if (_working || index < 0 || index >= state.cart.length) return;
    final next = [...state.cart]..removeAt(index);
    emit(state.copyWith(cart: next, clearError: true));
  }

  void selectCustomer(String? id) =>
      emit(state.copyWith(selectedCustomerId: id, clearError: true));

  void selectAccount(String? id) => emit(
    state.copyWith(
      selectedAccountId: id,
      electronicConfirmed: false,
      clearError: true,
    ),
  );

  void setCheckoutDate(String date) =>
      emit(state.copyWith(checkoutDate: date.trim(), clearError: true));

  void setElectronicConfirmed(bool value) =>
      emit(state.copyWith(electronicConfirmed: value, clearError: true));

  Future<void> completeSale({
    required String paidText,
    required String tenderText,
    required String date,
  }) async {
    if (_working) return;
    if (state.cart.isEmpty || state.selectedCustomerId == null) {
      emit(state.copyWith(error: 'salesInvalidCheckout'));
      return;
    }

    final int paidPaisa;
    int? cashTenderPaisa;
    var actualChangePaisa = 0;
    final trimmedDate = date.trim();
    try {
      final parsedDate = DateTime.tryParse(trimmedDate);
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmedDate) ||
          parsedDate == null ||
          parsedDate.toIso8601String().substring(0, 10) != trimmedDate) {
        throw ArgumentError('Invalid date');
      }
      final trimmedPaid = paidText.trim();
      paidPaisa = trimmedPaid.isEmpty ? 0 : money(trimmedPaid);
      if (paidPaisa < 0 || paidPaisa > state.totalPaisa) {
        throw ArgumentError('Paid amount must be between 0 and cart total');
      }
      if (paidPaisa > 0) {
        if (state.selectedAccountId == null) {
          throw ArgumentError('Account required');
        }
        final acct = state.accounts.firstWhere(
          (a) => a.id == state.selectedAccountId,
        );
        if (acct.kind == 'cash') {
          final trimmedTender = tenderText.trim();
          cashTenderPaisa = trimmedTender.isEmpty
              ? paidPaisa
              : money(trimmedTender);
          if (cashTenderPaisa < paidPaisa) {
            throw ArgumentError('Cash tender cannot be less than paid amount');
          }
          actualChangePaisa = cashTenderPaisa - paidPaisa;
        } else if (!state.electronicConfirmed) {
          throw ArgumentError('Confirm electronic receipt before checkout');
        }
      }
    } catch (_) {
      emit(state.copyWith(error: 'salesInvalidCheckout'));
      return;
    }

    // Re-evaluate E-04 warnings against the submitted checkout date.
    final datedState = state.copyWith(checkoutDate: trimmedDate);
    final expiryAuditNote = datedState.autoExpiryAuditNote;

    _working = true;
    emit(datedState.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final result = await repository.checkout(
        SaleCheckoutRequest(
          requestId: _checkoutRequestId,
          date: trimmedDate,
          customerId: state.selectedCustomerId!,
          lines: state.cart,
          paidPaisa: paidPaisa,
          accountId: paidPaisa > 0 ? state.selectedAccountId : null,
          electronicConfirmed: state.electronicConfirmed,
          cashTenderPaisa: cashTenderPaisa,
          actualChangePaisa: actualChangePaisa,
          expiryAuditNote: expiryAuditNote,
        ),
        actorId: actorId,
      );
      _pendingCheckoutRequestId = null;
      final products = await repository.loadCatalog(
        actorId: actorId,
        search: state.searchQuery,
      );
      final customers = await repository.loadCustomers(actorId: actorId);
      final accounts = await repository.loadReceivingAccounts(actorId: actorId);
      final recent = await repository.loadRecentSales(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          products: products,
          customers: customers,
          accounts: accounts,
          recentSales: recent,
          cart: const [],
          electronicConfirmed: false,
          lastResult: result,
          notice: 'salesSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'salesFailed'));
    } finally {
      _working = false;
    }
  }
}
