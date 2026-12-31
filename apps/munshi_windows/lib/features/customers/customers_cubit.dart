import 'package:bloc/bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/credentials.dart';
import 'customers_repository.dart';

class CustomersState {
  final bool busy;
  final String searchQuery;
  final List<CustomerSummary> customers;
  final String? selectedCustomerId;
  final List<CustomerLedgerEntry> ledger;
  final List<CustomerAccountOption> accounts;
  final String? selectedAccountId;
  final bool electronicConfirmed;
  final CollectionResult? lastCollection;
  final WaiverResult? lastWaiver;
  final String? error;
  final String? notice;

  const CustomersState({
    this.busy = false,
    this.searchQuery = '',
    this.customers = const [],
    this.selectedCustomerId,
    this.ledger = const [],
    this.accounts = const [],
    this.selectedAccountId,
    this.electronicConfirmed = false,
    this.lastCollection,
    this.lastWaiver,
    this.error,
    this.notice,
  });

  CustomerSummary? get selectedCustomer {
    if (selectedCustomerId == null) return null;
    for (final c in customers) {
      if (c.id == selectedCustomerId) return c;
    }
    return null;
  }

  CustomerAccountOption? get selectedAccount {
    if (selectedAccountId == null) return null;
    for (final a in accounts) {
      if (a.id == selectedAccountId) return a;
    }
    return null;
  }

  CustomersState copyWith({
    bool? busy,
    String? searchQuery,
    List<CustomerSummary>? customers,
    String? selectedCustomerId,
    bool clearSelectedCustomer = false,
    List<CustomerLedgerEntry>? ledger,
    List<CustomerAccountOption>? accounts,
    String? selectedAccountId,
    bool? electronicConfirmed,
    CollectionResult? lastCollection,
    WaiverResult? lastWaiver,
    bool clearResults = false,
    String? error,
    bool clearError = false,
    String? notice,
    bool clearNotice = false,
  }) => CustomersState(
    busy: busy ?? this.busy,
    searchQuery: searchQuery ?? this.searchQuery,
    customers: customers ?? this.customers,
    selectedCustomerId: clearSelectedCustomer
        ? null
        : (selectedCustomerId ?? this.selectedCustomerId),
    ledger: ledger ?? this.ledger,
    accounts: accounts ?? this.accounts,
    selectedAccountId: selectedAccountId ?? this.selectedAccountId,
    electronicConfirmed: electronicConfirmed ?? this.electronicConfirmed,
    lastCollection: clearResults
        ? null
        : (lastCollection ?? this.lastCollection),
    lastWaiver: clearResults ? null : (lastWaiver ?? this.lastWaiver),
    error: clearError ? null : (error ?? this.error),
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

/// Feature-scoped Cubit for Customers, Udhaar Ledger, Collections, and Waivers (S50–S53).
class CustomersCubit extends Cubit<CustomersState> {
  final CustomersRepository repository;
  final String actorId;
  bool _working = false;
  final Map<String, String> _pendingRequestIds = {};

  String _pendingRequestId(String slot, String prefix) =>
      _pendingRequestIds.putIfAbsent(slot, () => '$prefix-${secureHex(16)}');

  CustomersCubit(this.repository, {required this.actorId})
    : super(const CustomersState());

  bool _validIsoDate(String value) {
    final trimmed = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return false;
    final parsed = DateTime.tryParse(trimmed);
    return parsed != null &&
        parsed.toIso8601String().substring(0, 10) == trimmed;
  }

  Future<void> load({String? search}) async {
    if (_working) return;
    _working = true;
    final query = search ?? state.searchQuery;
    emit(state.copyWith(busy: true, searchQuery: query, clearError: true));
    try {
      final customers = await repository.loadCustomers(
        actorId: actorId,
        search: query,
      );
      final accounts = await repository.loadReceivingAccounts(actorId: actorId);
      String? selectedId = state.selectedCustomerId;
      if (selectedId == null || !customers.any((c) => c.id == selectedId)) {
        selectedId = customers.isNotEmpty ? customers.first.id : null;
      }
      final ledger = selectedId == null
          ? const <CustomerLedgerEntry>[]
          : await repository.loadCustomerLedger(
              actorId: actorId,
              customerId: selectedId,
            );
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          customers: customers,
          selectedCustomerId: selectedId,
          clearSelectedCustomer: selectedId == null,
          ledger: ledger,
          accounts: accounts,
          selectedAccountId:
              state.selectedAccountId ??
              (accounts.isNotEmpty ? accounts.first.id : null),
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'customersLoadFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> selectCustomer(String customerId) async {
    if (_working) return;
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        selectedCustomerId: customerId,
        clearError: true,
        clearNotice: true,
        clearResults: true,
      ),
    );
    try {
      final ledger = await repository.loadCustomerLedger(
        actorId: actorId,
        customerId: customerId,
      );
      if (isClosed) return;
      emit(state.copyWith(busy: false, ledger: ledger));
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'customersLoadFailed'));
    } finally {
      _working = false;
    }
  }

  void selectAccount(String? id) => emit(
    state.copyWith(
      selectedAccountId: id,
      electronicConfirmed: false,
      clearError: true,
    ),
  );

  void setElectronicConfirmed(bool value) =>
      emit(state.copyWith(electronicConfirmed: value, clearError: true));

  Future<void> postCollection({
    required String tenderText,
    required String changeText,
    required String reference,
    required String date,
  }) async {
    if (_working) return;
    final customer = state.selectedCustomer;
    final account = state.selectedAccount;
    if (customer == null || account == null) {
      emit(state.copyWith(error: 'customersCollectionInvalid'));
      return;
    }

    final int tenderPaisa;
    var changePaisa = 0;
    final trimmedDate = date.trim();
    try {
      if (!_validIsoDate(trimmedDate)) throw ArgumentError('Invalid date');
      tenderPaisa = money(tenderText.trim());
      if (tenderPaisa <= 0) throw ArgumentError('Positive tender required');
      if (account.kind == 'cash') {
        final trimmedChange = changeText.trim();
        changePaisa = trimmedChange.isEmpty ? 0 : money(trimmedChange);
        if (changePaisa < 0 || changePaisa >= tenderPaisa) {
          throw ArgumentError('Invalid change');
        }
      } else if (!state.electronicConfirmed) {
        throw ArgumentError('Confirm electronic receipt');
      }
    } catch (_) {
      emit(state.copyWith(error: 'customersCollectionInvalid'));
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
      final result = await repository.postCollection(
        CollectionSubmission(
          requestId: _pendingRequestId('collection', 'col'),
          date: trimmedDate,
          customerId: customer.id,
          accountId: account.id,
          tenderPaisa: tenderPaisa,
          actualChangePaisa: changePaisa,
          confirmed: state.electronicConfirmed,
          reference: reference.trim(),
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('collection');
      final customers = await repository.loadCustomers(
        actorId: actorId,
        search: state.searchQuery,
      );
      final accounts = await repository.loadReceivingAccounts(actorId: actorId);
      final ledger = await repository.loadCustomerLedger(
        actorId: actorId,
        customerId: customer.id,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          customers: customers,
          accounts: accounts,
          ledger: ledger,
          electronicConfirmed: false,
          lastCollection: result,
          notice: 'customersCollectionSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'customersCollectionFailed'));
    } finally {
      _working = false;
    }
  }

  Future<void> postWaiver({
    required String amountText,
    required String reason,
    required String date,
  }) async {
    if (_working) return;
    final customer = state.selectedCustomer;
    if (customer == null) {
      emit(state.copyWith(error: 'customersWaiverInvalid'));
      return;
    }

    final int amountPaisa;
    final trimmedDate = date.trim();
    final trimmedReason = reason.trim();
    try {
      if (!_validIsoDate(trimmedDate) || trimmedReason.isEmpty) {
        throw ArgumentError('Date and reason required');
      }
      amountPaisa = money(amountText.trim());
      if (amountPaisa <= 0 || amountPaisa > customer.duesPaisa) {
        throw ArgumentError('Waiver must be positive and within current dues');
      }
    } catch (_) {
      emit(state.copyWith(error: 'customersWaiverInvalid'));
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
      final result = await repository.postWaiver(
        WaiverSubmission(
          requestId: _pendingRequestId('waiver', 'waiv'),
          date: trimmedDate,
          customerId: customer.id,
          amountPaisa: amountPaisa,
          reason: trimmedReason,
        ),
        actorId: actorId,
      );
      _pendingRequestIds.remove('waiver');
      final customers = await repository.loadCustomers(
        actorId: actorId,
        search: state.searchQuery,
      );
      final ledger = await repository.loadCustomerLedger(
        actorId: actorId,
        customerId: customer.id,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          customers: customers,
          ledger: ledger,
          lastWaiver: result,
          notice: 'customersWaiverSaved',
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(busy: false, error: 'customersWaiverFailed'));
    } finally {
      _working = false;
    }
  }
}
