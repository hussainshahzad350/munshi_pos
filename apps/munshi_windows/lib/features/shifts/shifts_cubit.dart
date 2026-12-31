import 'package:bloc/bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'shifts_repository.dart';

enum ShiftsTab { shift, expenses, movements, accounts }

class ShiftsState {
  final bool busy;
  final ShiftsTab tab;
  final ShiftsOverview? overview;
  final String? selectedCashAccountId;
  final String? selectedExpenseAccountId;
  final String selectedExpenseCategory;
  final bool freightPreset;
  final String? selectedWithdrawalAccountId;
  final String? selectedTransferSourceId;
  final String? selectedTransferDestId;
  final bool transferConfirmed;
  final CloseShiftResult? lastClose;
  final String? lastDocumentId;
  final String? error;
  final String? notice;

  const ShiftsState({
    this.busy = false,
    this.tab = ShiftsTab.shift,
    this.overview,
    this.selectedCashAccountId,
    this.selectedExpenseAccountId,
    this.selectedExpenseCategory = 'Shop transport',
    this.freightPreset = false,
    this.selectedWithdrawalAccountId,
    this.selectedTransferSourceId,
    this.selectedTransferDestId,
    this.transferConfirmed = false,
    this.lastClose,
    this.lastDocumentId,
    this.error,
    this.notice,
  });

  List<ShiftAccountSummary> get accounts => overview?.accounts ?? const [];

  List<ShiftAccountSummary> get cashAccounts => [
    for (final a in accounts)
      if (a.kind == 'cash') a,
  ];

  ActiveShiftSummary? get activeShift => overview?.activeShift;

  ShiftsState copyWith({
    bool? busy,
    ShiftsTab? tab,
    ShiftsOverview? overview,
    String? selectedCashAccountId,
    String? selectedExpenseAccountId,
    String? selectedExpenseCategory,
    bool? freightPreset,
    String? selectedWithdrawalAccountId,
    String? selectedTransferSourceId,
    String? selectedTransferDestId,
    bool? transferConfirmed,
    CloseShiftResult? lastClose,
    String? lastDocumentId,
    bool clearResults = false,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) => ShiftsState(
    busy: busy ?? this.busy,
    tab: tab ?? this.tab,
    overview: overview ?? this.overview,
    selectedCashAccountId: selectedCashAccountId ?? this.selectedCashAccountId,
    selectedExpenseAccountId:
        selectedExpenseAccountId ?? this.selectedExpenseAccountId,
    selectedExpenseCategory:
        selectedExpenseCategory ?? this.selectedExpenseCategory,
    freightPreset: freightPreset ?? this.freightPreset,
    selectedWithdrawalAccountId:
        selectedWithdrawalAccountId ?? this.selectedWithdrawalAccountId,
    selectedTransferSourceId:
        selectedTransferSourceId ?? this.selectedTransferSourceId,
    selectedTransferDestId:
        selectedTransferDestId ?? this.selectedTransferDestId,
    transferConfirmed: transferConfirmed ?? this.transferConfirmed,
    lastClose: clearResults ? null : (lastClose ?? this.lastClose),
    lastDocumentId: clearResults
        ? null
        : (lastDocumentId ?? this.lastDocumentId),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// Feature-scoped Cubit for Cash Shifts, Close, Paid Expenses (E-03 freight),
/// Owner Withdrawals, and Transfers (S70–S79).
class ShiftsCubit extends Cubit<ShiftsState> {
  final ShiftsRepository repository;
  final String actorId;
  bool _working = false;
  final Map<String, String> _pendingRequestIds = {};

  String _pendingRequestId(String slot) =>
      _pendingRequestIds.putIfAbsent(slot, () => 'shift-${secureHex(16)}');

  @override
  void emit(ShiftsState state) {
    if (isClosed) return;
    super.emit(state);
  }

  ShiftsCubit(this.repository, {required this.actorId})
    : super(const ShiftsState());

  bool _validIsoDate(String value) {
    final trimmed = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return false;
    final parsed = DateTime.tryParse(trimmed);
    return parsed != null &&
        parsed.toIso8601String().substring(0, 10) == trimmed;
  }

  ShiftsState _withDefaultSelections(ShiftsState base, ShiftsOverview ov) {
    final cash = [
      for (final a in ov.accounts)
        if (a.kind == 'cash') a,
    ];
    String? pick(String? current, List<ShiftAccountSummary> list) {
      if (current != null && list.any((a) => a.id == current)) return current;
      return list.isNotEmpty ? list.first.id : null;
    }

    final src = pick(base.selectedTransferSourceId, ov.accounts);
    String? dest = base.selectedTransferDestId;
    if (dest == null ||
        dest == src ||
        !ov.accounts.any((a) => a.id == dest)) {
      final alt = ov.accounts.where((a) => a.id != src).toList();
      dest = alt.isNotEmpty ? alt.first.id : null;
    }
    return base.copyWith(
      overview: ov,
      selectedCashAccountId: pick(base.selectedCashAccountId, cash),
      selectedExpenseAccountId: pick(
        base.selectedExpenseAccountId,
        ov.accounts,
      ),
      selectedWithdrawalAccountId: pick(
        base.selectedWithdrawalAccountId,
        ov.accounts,
      ),
      selectedTransferSourceId: src,
      selectedTransferDestId: dest,
    );
  }

  Future<void> load() async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final ov = await repository.loadOverview(actorId: actorId);
      emit(
        _withDefaultSelections(state, ov).copyWith(busy: false, clearError: true),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error: 'Shifts, money accounts, and expenses could not be loaded.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  void selectTab(ShiftsTab tab) {
    emit(state.copyWith(tab: tab, clearError: true, clearNotice: true));
  }

  void selectCashAccount(String? id) {
    emit(state.copyWith(selectedCashAccountId: id, clearError: true));
  }

  void selectExpenseAccount(String? id) {
    emit(state.copyWith(selectedExpenseAccountId: id, clearError: true));
  }

  void selectExpenseCategory(String category) {
    emit(
      state.copyWith(
        selectedExpenseCategory: category,
        freightPreset: category == 'Shop transport' && state.freightPreset,
        clearError: true,
      ),
    );
  }

  void setFreightPreset(bool enabled) {
    emit(
      state.copyWith(
        freightPreset: enabled,
        selectedExpenseCategory: enabled
            ? 'Shop transport'
            : state.selectedExpenseCategory,
        clearError: true,
      ),
    );
  }

  void selectWithdrawalAccount(String? id) {
    emit(state.copyWith(selectedWithdrawalAccountId: id, clearError: true));
  }

  void selectTransferSource(String? id) {
    emit(state.copyWith(selectedTransferSourceId: id, clearError: true));
  }

  void selectTransferDestination(String? id) {
    emit(state.copyWith(selectedTransferDestId: id, clearError: true));
  }

  void setTransferConfirmed(bool value) {
    emit(state.copyWith(transferConfirmed: value, clearError: true));
  }

  Future<bool> openShift({
    required String date,
    required String openingCountInput,
  }) async {
    if (_working) return false;
    final accountId = state.selectedCashAccountId;
    int? count;
    try {
      count = money(openingCountInput);
    } catch (_) {
      count = null;
    }
    if (accountId == null ||
        count == null ||
        count < 0 ||
        !_validIsoDate(date)) {
      emit(
        state.copyWith(
          error:
              'Select a cash account, enter a non-negative opening count, and a valid YYYY-MM-DD date.',
          clearNotice: true,
        ),
      );
      return false;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        clearError: true,
        clearNotice: true,
        clearResults: true,
      ),
    );
    try {
      final docId = await repository.openShift(
        OpenShiftSubmission(
          requestId: _pendingRequestId('open'),
          date: date.trim(),
          cashAccountId: accountId,
          openingCountPaisa: count,
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('open');
      final ov = await repository.loadOverview(actorId: actorId);
      emit(
        _withDefaultSelections(state, ov).copyWith(
          busy: false,
          lastDocumentId: docId,
          notice: 'Cash shift opened.',
          clearError: true,
        ),
      );
      return true;
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error:
              'Shift could not be opened. Only one shift can be open at a time.',
        ),
      );
      return false;
    } finally {
      _working = false;
    }
  }

  Future<bool> closeShift({
    required String date,
    required String countedInput,
    required String reason,
  }) async {
    if (_working) return false;
    final active = state.activeShift;
    int? counted;
    try {
      counted = money(countedInput);
    } catch (_) {
      counted = null;
    }
    if (active == null ||
        counted == null ||
        counted < 0 ||
        reason.trim().isEmpty ||
        !_validIsoDate(date)) {
      emit(
        state.copyWith(
          error:
              'Enter a non-negative counted cash amount, YYYY-MM-DD date, and close reason.',
          clearNotice: true,
        ),
      );
      return false;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        clearError: true,
        clearNotice: true,
        clearResults: true,
      ),
    );
    try {
      final res = await repository.closeShift(
        CloseShiftSubmission(
          requestId: _pendingRequestId('close'),
          date: date.trim(),
          shiftId: active.shiftId,
          countedPaisa: counted,
          reason: reason.trim(),
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('close');
      final ov = await repository.loadOverview(actorId: actorId);
      emit(
        _withDefaultSelections(state, ov).copyWith(
          busy: false,
          lastClose: res,
          lastDocumentId: res.documentId,
          notice: 'Cash shift closed.',
          clearError: true,
        ),
      );
      return true;
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error:
              'Shift could not be closed. Check counted cash and variance approval authority.',
        ),
      );
      return false;
    } finally {
      _working = false;
    }
  }

  Future<bool> recordExpense({
    required String date,
    required String amountInput,
    required String description,
  }) async {
    if (_working) return false;
    final accountId = state.selectedExpenseAccountId;
    final category = state.selectedExpenseCategory;
    final trimmedDesc = description.trim();
    int? amount;
    try {
      amount = money(amountInput);
    } catch (_) {
      amount = null;
    }
    if (accountId == null ||
        amount == null ||
        amount <= 0 ||
        !_validIsoDate(date) ||
        (category == 'Other' && trimmedDesc.isEmpty) ||
        (state.freightPreset && trimmedDesc.isEmpty)) {
      emit(
        state.copyWith(
          error:
              'Select an account, enter a positive amount, YYYY-MM-DD date, and description (required for Other and freight).',
          clearNotice: true,
        ),
      );
      return false;
    }
    final finalDesc =
        state.freightPreset && !trimmedDesc.toLowerCase().contains('freight')
        ? 'Freight: $trimmedDesc'
        : trimmedDesc;
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        clearError: true,
        clearNotice: true,
        clearResults: true,
      ),
    );
    try {
      final docId = await repository.recordExpense(
        PaidExpenseSubmission(
          requestId: _pendingRequestId('expense'),
          date: date.trim(),
          accountId: accountId,
          amountPaisa: amount,
          category: category,
          description: finalDesc,
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('expense');
      final ov = await repository.loadOverview(actorId: actorId);
      emit(
        _withDefaultSelections(state, ov).copyWith(
          busy: false,
          lastDocumentId: docId,
          notice: state.freightPreset
              ? 'Freight expense recorded separately (E-03).'
              : 'Paid expense recorded.',
          clearError: true,
        ),
      );
      return true;
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error:
              'Expense could not be recorded. Check open cash shift and account selection.',
        ),
      );
      return false;
    } finally {
      _working = false;
    }
  }

  Future<bool> recordWithdrawal({
    required String date,
    required String amountInput,
    required String reason,
  }) async {
    if (_working) return false;
    final accountId = state.selectedWithdrawalAccountId;
    int? amount;
    try {
      amount = money(amountInput);
    } catch (_) {
      amount = null;
    }
    if (accountId == null ||
        amount == null ||
        amount <= 0 ||
        reason.trim().isEmpty ||
        !_validIsoDate(date)) {
      emit(
        state.copyWith(
          error:
              'Select an account, enter a positive amount, YYYY-MM-DD date, and reason.',
          clearNotice: true,
        ),
      );
      return false;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        clearError: true,
        clearNotice: true,
        clearResults: true,
      ),
    );
    try {
      final docId = await repository.recordWithdrawal(
        OwnerWithdrawalSubmission(
          requestId: _pendingRequestId('withdrawal'),
          date: date.trim(),
          accountId: accountId,
          amountPaisa: amount,
          reason: reason.trim(),
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('withdrawal');
      final ov = await repository.loadOverview(actorId: actorId);
      emit(
        _withDefaultSelections(state, ov).copyWith(
          busy: false,
          lastDocumentId: docId,
          notice: 'Owner withdrawal recorded.',
          clearError: true,
        ),
      );
      return true;
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error:
              'Owner withdrawal could not be recorded. Check open cash shift and authority.',
        ),
      );
      return false;
    } finally {
      _working = false;
    }
  }

  Future<bool> recordTransfer({
    required String date,
    required String amountInput,
    required String feeInput,
    required String reference,
  }) async {
    if (_working) return false;
    final sourceId = state.selectedTransferSourceId;
    final destId = state.selectedTransferDestId;
    int? amount;
    int? fee;
    try {
      amount = money(amountInput);
    } catch (_) {
      amount = null;
    }
    try {
      fee = feeInput.trim().isEmpty ? 0 : money(feeInput);
    } catch (_) {
      fee = null;
    }
    if (sourceId == null ||
        destId == null ||
        sourceId == destId ||
        amount == null ||
        amount <= 0 ||
        fee == null ||
        fee < 0 ||
        !state.transferConfirmed ||
        reference.trim().isEmpty ||
        !_validIsoDate(date)) {
      emit(
        state.copyWith(
          error:
              'Select distinct accounts, enter positive amount, optional fee, YYYY-MM-DD date, reference, and confirm completion.',
          clearNotice: true,
        ),
      );
      return false;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        clearError: true,
        clearNotice: true,
        clearResults: true,
      ),
    );
    try {
      final docId = await repository.recordTransfer(
        TransferSubmission(
          requestId: _pendingRequestId('transfer'),
          date: date.trim(),
          sourceId: sourceId,
          destinationId: destId,
          amountPaisa: amount,
          feePaisa: fee,
          confirmed: state.transferConfirmed,
          reference: reference.trim(),
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('transfer');
      final ov = await repository.loadOverview(actorId: actorId);
      emit(
        _withDefaultSelections(state, ov).copyWith(
          busy: false,
          transferConfirmed: false,
          lastDocumentId: docId,
          notice: 'Account transfer recorded.',
          clearError: true,
        ),
      );
      return true;
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error:
              'Transfer could not be recorded. Check distinct accounts, open cash shifts, and confirmation.',
        ),
      );
      return false;
    } finally {
      _working = false;
    }
  }
}
