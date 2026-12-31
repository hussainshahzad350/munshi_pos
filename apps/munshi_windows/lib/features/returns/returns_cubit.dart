import 'package:bloc/bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'returns_repository.dart';

enum ReturnsMode { itemReturn, equalExchange, settleRefund }

class ReturnsState {
  final bool busy;
  final ReturnsMode mode;
  final List<ReturnableSaleLine> lines;
  final List<OpenRefundObligation> openRefunds;
  final List<RefundAccountOption> refundAccounts;
  final List<ExchangeProductOption> exchangeProducts;
  final ReturnResult? lastReturn;
  final EqualExchangeResult? lastExchange;
  final RefundSettlementResult? lastRefund;
  final String? error;
  final String? notice;

  const ReturnsState({
    this.busy = false,
    this.mode = ReturnsMode.itemReturn,
    this.lines = const [],
    this.openRefunds = const [],
    this.refundAccounts = const [],
    this.exchangeProducts = const [],
    this.lastReturn,
    this.lastExchange,
    this.lastRefund,
    this.error,
    this.notice,
  });

  ReturnsState copyWith({
    bool? busy,
    ReturnsMode? mode,
    List<ReturnableSaleLine>? lines,
    List<OpenRefundObligation>? openRefunds,
    List<RefundAccountOption>? refundAccounts,
    List<ExchangeProductOption>? exchangeProducts,
    ReturnResult? lastReturn,
    EqualExchangeResult? lastExchange,
    RefundSettlementResult? lastRefund,
    bool clearResults = false,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) => ReturnsState(
    busy: busy ?? this.busy,
    mode: mode ?? this.mode,
    lines: lines ?? this.lines,
    openRefunds: openRefunds ?? this.openRefunds,
    refundAccounts: refundAccounts ?? this.refundAccounts,
    exchangeProducts: exchangeProducts ?? this.exchangeProducts,
    lastReturn: clearResults ? null : (lastReturn ?? this.lastReturn),
    lastExchange: clearResults ? null : (lastExchange ?? this.lastExchange),
    lastRefund: clearResults ? null : (lastRefund ?? this.lastRefund),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// Feature-scoped Cubit for Returns, Equal Exchanges, and Customer Refunds (S15–S16).
class ReturnsCubit extends Cubit<ReturnsState> {
  final ReturnsRepository repository;
  final String actorId;
  bool _working = false;
  final Map<String, String> _pendingRequestIds = {};

  String _pendingRequestId(String slot, String prefix) =>
      _pendingRequestIds.putIfAbsent(slot, () => '$prefix-${secureHex(16)}');

  ReturnsCubit(this.repository, {required this.actorId})
    : super(const ReturnsState());

  void selectMode(ReturnsMode mode) {
    if (_working) return;
    emit(state.copyWith(mode: mode, clearError: true, clearNotice: true));
  }

  bool _validIsoDate(String value) {
    final trimmed = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return false;
    final parsed = DateTime.tryParse(trimmed);
    return parsed != null &&
        parsed.toIso8601String().substring(0, 10) == trimmed;
  }

  Future<void> load() async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final lines = await repository.loadReturnableLines(actorId: actorId);
      final refunds = await repository.loadOpenRefunds(actorId: actorId);
      final accounts = await repository.loadRefundAccounts(actorId: actorId);
      final products = await repository.loadExchangeProducts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          lines: lines,
          openRefunds: refunds,
          refundAccounts: accounts,
          exchangeProducts: products,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'returnsLoadFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> postReturn({
    required ReturnableSaleLine line,
    required String quantityText,
    required String unit,
    required String bucket,
    required String date,
    required String reason,
  }) async {
    if (_working) return;
    final int qtyBase;
    final trimmedDate = date.trim();
    final trimmedReason = reason.trim();
    try {
      qtyBase = quantity(quantityText.trim(), unit);
      if (qtyBase <= 0 ||
          qtyBase > line.remainingQuantityBase ||
          !['saleable', 'quarantine'].contains(bucket) ||
          !_validIsoDate(trimmedDate) ||
          trimmedReason.isEmpty) {
        throw ArgumentError('Invalid return');
      }
    } catch (_) {
      emit(state.copyWith(error: 'returnsInvalid'));
      return;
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
      final result = await repository.postReturn(
        ReturnSubmission(
          requestId: _pendingRequestId('return', 'ret'),
          date: trimmedDate,
          saleId: line.saleId,
          lineNumber: line.lineNumber,
          quantityBase: qtyBase,
          bucket: bucket,
          reason: trimmedReason,
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('return');
      final lines = await repository.loadReturnableLines(actorId: actorId);
      final refunds = await repository.loadOpenRefunds(actorId: actorId);
      final products = await repository.loadExchangeProducts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          lines: lines,
          openRefunds: refunds,
          exchangeProducts: products,
          lastReturn: result,
          notice: 'returnsSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'returnsFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> postEqualExchange({
    required ReturnableSaleLine line,
    required String returnQuantityText,
    required String returnUnit,
    required String bucket,
    required ExchangeProductOption replacementProduct,
    required String replacementQuantityText,
    required String replacementUnit,
    required String replacementRateText,
    required String date,
    required String reason,
  }) async {
    if (_working) return;
    final int returnQtyBase;
    final int replacementQtyBase;
    final int replacementRatePaisa;
    final trimmedDate = date.trim();
    final trimmedReason = reason.trim();
    try {
      returnQtyBase = quantity(returnQuantityText.trim(), returnUnit);
      replacementQtyBase = quantity(
        replacementQuantityText.trim(),
        replacementUnit,
      );
      replacementRatePaisa = money(replacementRateText.trim());
      if (returnQtyBase <= 0 ||
          returnQtyBase > line.remainingQuantityBase ||
          replacementQtyBase <= 0 ||
          replacementRatePaisa <= 0 ||
          replacementProduct.id == line.productId ||
          !['saleable', 'quarantine'].contains(bucket) ||
          !_validIsoDate(trimmedDate) ||
          trimmedReason.isEmpty) {
        throw ArgumentError('Invalid exchange');
      }
      final returnCredit = line.creditForQuantity(returnQtyBase);
      final basePerUnit =
          (replacementUnit == 'kg' || replacementUnit == 'L') ? 1000 : 1;
      final replacementAmount = halfUp(
        BigInt.from(replacementQtyBase) * BigInt.from(replacementRatePaisa),
        BigInt.from(basePerUnit),
      );
      if (returnCredit != replacementAmount) {
        emit(state.copyWith(error: 'returnsExchangeMismatch'));
        return;
      }
    } catch (_) {
      emit(state.copyWith(error: 'returnsExchangeInvalid'));
      return;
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
      final result = await repository.postEqualExchange(
        EqualExchangeSubmission(
          requestId: _pendingRequestId('exchange', 'exch'),
          date: trimmedDate,
          saleId: line.saleId,
          lineNumber: line.lineNumber,
          returnQuantityBase: returnQtyBase,
          bucket: bucket,
          reason: trimmedReason,
          replacementProductId: replacementProduct.id,
          replacementQuantityBase: replacementQtyBase,
          replacementUnit: replacementUnit,
          replacementRatePaisa: replacementRatePaisa,
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('exchange');
      final lines = await repository.loadReturnableLines(actorId: actorId);
      final refunds = await repository.loadOpenRefunds(actorId: actorId);
      final products = await repository.loadExchangeProducts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          lines: lines,
          openRefunds: refunds,
          exchangeProducts: products,
          lastExchange: result,
          notice: 'returnsExchangeSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'returnsExchangeFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> settleRefund({
    required OpenRefundObligation obligation,
    required String accountId,
    required String amountText,
    required String date,
    required bool confirmed,
  }) async {
    if (_working) return;
    final int amountPaisa;
    final trimmedDate = date.trim();
    try {
      amountPaisa = money(amountText.trim());
      if (amountPaisa <= 0 ||
          amountPaisa > obligation.remainingPaisa ||
          accountId.isEmpty ||
          !confirmed ||
          !_validIsoDate(trimmedDate)) {
        throw ArgumentError('Invalid refund');
      }
    } catch (_) {
      emit(state.copyWith(error: 'returnsRefundInvalid'));
      return;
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
      final result = await repository.settleRefund(
        RefundSettlementSubmission(
          requestId: _pendingRequestId('refund', 'ref'),
          date: trimmedDate,
          obligationId: obligation.obligationId,
          amountPaisa: amountPaisa,
          accountId: accountId,
          confirmed: confirmed,
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('refund');
      final refunds = await repository.loadOpenRefunds(actorId: actorId);
      final accounts = await repository.loadRefundAccounts(actorId: actorId);
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          openRefunds: refunds,
          refundAccounts: accounts,
          lastRefund: result,
          notice: 'returnsRefundSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'returnsRefundFailed'));
    } finally {
      _working = false;
    }
  }
}
