import 'package:bloc/bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/accepted_receiving.dart';
import 'package:pos_data/credentials.dart';
import 'receiving_repository.dart';

class ReceivingState {
  final bool busy;
  final List<OpenPurchaseSource> sources;
  final List<ReceivingAccountOption> accounts;
  final OpenPurchaseSource? selected;
  final AcceptedReceiptReview? review;
  final AcceptedReceiptResult? lastResult;
  final String? error;
  final String? notice;

  const ReceivingState({
    this.busy = false,
    this.sources = const [],
    this.accounts = const [],
    this.selected,
    this.review,
    this.lastResult,
    this.error,
    this.notice,
  });

  ReceivingState copyWith({
    bool? busy,
    List<OpenPurchaseSource>? sources,
    List<ReceivingAccountOption>? accounts,
    OpenPurchaseSource? selected,
    bool clearSelected = false,
    AcceptedReceiptReview? review,
    bool clearReview = false,
    AcceptedReceiptResult? lastResult,
    bool clearLastResult = false,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) => ReceivingState(
    busy: busy ?? this.busy,
    sources: sources ?? this.sources,
    accounts: accounts ?? this.accounts,
    selected: clearSelected ? null : (selected ?? this.selected),
    review: clearReview ? null : (review ?? this.review),
    lastResult: clearLastResult ? null : (lastResult ?? this.lastResult),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// Feature-scoped Cubit for Slice 42 Protected Accepted Receiving.
///
/// Always stamps the active Owner/Manager `actorId` into every prepare and post
/// call and enforces exact integer quantity/money parsing via `pos_core`.
class ReceivingCubit extends Cubit<ReceivingState> {
  final ReceivingRepository repository;
  final String actorId;
  bool _working = false;

  ReceivingCubit(this.repository, {required this.actorId})
    : super(const ReceivingState());

  Future<void> load() async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final sources = await repository.loadOpenSources(actorId: actorId);
      final accounts = await repository.loadAccounts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          sources: sources,
          accounts: accounts,
          clearSelected: true,
          clearReview: true,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'receivingLoadFailed'));
    } finally {
      _working = false;
    }
  }

  void selectSource(OpenPurchaseSource source) {
    if (_working) return;
    emit(
      state.copyWith(
        selected: source,
        clearReview: true,
        clearError: true,
        clearNotice: true,
        clearLastResult: true,
      ),
    );
  }

  void clearSelection() {
    if (_working) return;
    emit(
      state.copyWith(
        clearSelected: true,
        clearReview: true,
        clearError: true,
      ),
    );
  }

  void cancelReview() {
    if (_working) return;
    emit(state.copyWith(clearReview: true, clearError: true));
  }

  Future<void> stageReview({
    required String quantityText,
    required String unit,
    required String date,
    String note = '',
    String freightText = '',
    String? freightAccountId,
    String freightDescription = '',
  }) async {
    final selected = state.selected;
    if (_working || selected == null) return;
    final int acceptingBase;
    final int freightPaisa;
    try {
      acceptingBase = quantity(quantityText.trim(), unit);
      if (acceptingBase <= 0 || acceptingBase > selected.remainingBase) {
        throw ArgumentError('Invalid quantity');
      }
      final trimmedFreight = freightText.trim();
      freightPaisa = trimmedFreight.isEmpty ? 0 : money(trimmedFreight);
      if (freightPaisa < 0) throw ArgumentError('Negative freight');
      if (freightPaisa > 0 &&
          (freightAccountId == null || freightAccountId.trim().isEmpty)) {
        throw ArgumentError('Freight account required');
      }
    } catch (_) {
      emit(state.copyWith(error: 'receivingInvalid'));
      return;
    }

    _working = true;
    emit(state.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final review = await repository.prepareReview(
        actorId: actorId,
        requestId: 'receipt-${secureHex(16)}',
        sourceId: selected.sourceId,
        acceptingBase: acceptingBase,
        date: date.trim(),
        note: note.trim(),
        freightPaisa: freightPaisa,
        freightAccountId: freightPaisa > 0 ? freightAccountId : null,
        freightDescription: freightDescription.trim(),
      );
      if (isClosed) return;
      emit(state.copyWith(busy: false, review: review));
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'receivingFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> confirmReceipt() async {
    final review = state.review;
    if (_working || review == null) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true, clearNotice: true));
    try {
      final result = await repository.postReceipt(review, actorId: actorId);
      final sources = await repository.loadOpenSources(actorId: actorId);
      final accounts = await repository.loadAccounts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          sources: sources,
          accounts: accounts,
          clearSelected: true,
          clearReview: true,
          lastResult: result,
          notice: 'receivingSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'receivingFailed'));
    } finally {
      _working = false;
    }
  }
}
