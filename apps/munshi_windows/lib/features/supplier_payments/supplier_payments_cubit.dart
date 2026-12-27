import 'package:bloc/bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'supplier_payments_repository.dart';

class SupplierPaymentsState {
  final bool busy;
  final List<PayableSupplierOption> suppliers;
  final List<PaymentAccountOption> accounts;
  final PayableSupplierOption? selectedSupplier;
  final SupplierPaymentDraft? draft;
  final SupplierPaymentResult? lastResult;
  final String? error;
  final String? notice;

  const SupplierPaymentsState({
    this.busy = false,
    this.suppliers = const [],
    this.accounts = const [],
    this.selectedSupplier,
    this.draft,
    this.lastResult,
    this.error,
    this.notice,
  });

  SupplierPaymentsState copyWith({
    bool? busy,
    List<PayableSupplierOption>? suppliers,
    List<PaymentAccountOption>? accounts,
    PayableSupplierOption? selectedSupplier,
    bool clearSelected = false,
    SupplierPaymentDraft? draft,
    bool clearDraft = false,
    SupplierPaymentResult? lastResult,
    bool clearLastResult = false,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) => SupplierPaymentsState(
    busy: busy ?? this.busy,
    suppliers: suppliers ?? this.suppliers,
    accounts: accounts ?? this.accounts,
    selectedSupplier: clearSelected
        ? null
        : (selectedSupplier ?? this.selectedSupplier),
    draft: clearDraft ? null : (draft ?? this.draft),
    lastResult: clearLastResult ? null : (lastResult ?? this.lastResult),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// Feature-scoped Cubit for recording supplier payments / advances.
class SupplierPaymentsCubit extends Cubit<SupplierPaymentsState> {
  final SupplierPaymentsRepository repository;
  final String actorId;
  bool _working = false;

  SupplierPaymentsCubit(this.repository, {required this.actorId})
    : super(const SupplierPaymentsState());

  Future<void> load() async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final suppliers = await repository.loadSuppliers(actorId: actorId);
      final accounts = await repository.loadAccounts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          suppliers: suppliers,
          accounts: accounts,
          clearSelected: true,
          clearDraft: true,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'supplierPaymentLoadFailed'));
    } finally {
      _working = false;
    }
  }

  void selectSupplier(PayableSupplierOption supplier) {
    if (_working) return;
    emit(
      state.copyWith(
        selectedSupplier: supplier,
        clearDraft: true,
        clearError: true,
        clearNotice: true,
        clearLastResult: true,
      ),
    );
  }

  void clearSelection() {
    if (_working) return;
    emit(
      state.copyWith(clearSelected: true, clearDraft: true, clearError: true),
    );
  }

  void cancelReview() {
    if (_working) return;
    emit(state.copyWith(clearDraft: true, clearError: true));
  }

  void stageReview({
    required String? accountId,
    required String amountText,
    required String date,
    required String reason,
  }) {
    final supplier = state.selectedSupplier;
    if (_working || supplier == null) return;
    try {
      if (accountId == null || accountId.isEmpty) {
        throw ArgumentError('Account required');
      }
      final account = state.accounts.firstWhere((a) => a.id == accountId);
      final amountPaisa = money(amountText.trim());
      if (amountPaisa <= 0 || amountPaisa > account.balancePaisa) {
        throw ArgumentError('Amount invalid or exceeds account balance');
      }
      final draft = SupplierPaymentDraft(
        requestId: 'suppay-${secureHex(16)}',
        supplierId: supplier.id,
        supplierName: supplier.name,
        supplierBalanceBeforePaisa: supplier.signedBalancePaisa,
        accountId: account.id,
        accountName: account.name,
        accountKind: account.kind,
        accountBalanceBeforePaisa: account.balancePaisa,
        amountPaisa: amountPaisa,
        date: date.trim(),
        reason: reason.trim(),
      );
      emit(state.copyWith(draft: draft, clearError: true, clearNotice: true));
    } catch (_) {
      emit(state.copyWith(error: 'supplierPaymentInvalid'));
    }
  }

  Future<void> confirmPayment() async {
    final draft = state.draft;
    if (_working || draft == null) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final result = await repository.postPayment(draft, actorId: actorId);
      final suppliers = await repository.loadSuppliers(actorId: actorId);
      final accounts = await repository.loadAccounts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          suppliers: suppliers,
          accounts: accounts,
          clearSelected: true,
          clearDraft: true,
          lastResult: result,
          notice: 'supplierPaymentSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'supplierPaymentFailed'));
    } finally {
      _working = false;
    }
  }
}
