import 'package:bloc/bloc.dart';
import 'reports_repository.dart';

enum ReportsTab { summary, balances, reconciliation, audit }

class ReportsState {
  final bool busy;
  final ReportsTab tab;
  final String selectedDate;
  final DailyReportsSnapshot? snapshot;
  final String? error;

  const ReportsState({
    this.busy = false,
    this.tab = ReportsTab.summary,
    required this.selectedDate,
    this.snapshot,
    this.error,
  });

  ReportsState copyWith({
    bool? busy,
    ReportsTab? tab,
    String? selectedDate,
    DailyReportsSnapshot? snapshot,
    String? error,
    bool clearError = false,
  }) => ReportsState(
    busy: busy ?? this.busy,
    tab: tab ?? this.tab,
    selectedDate: selectedDate ?? this.selectedDate,
    snapshot: snapshot ?? this.snapshot,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Strictly read-only Cubit for Core Daily Reports & Statements (S80–S87).
class ReportsCubit extends Cubit<ReportsState> {
  final ReportsRepository repository;
  final String actorId;
  bool _working = false;

  ReportsCubit(
    this.repository, {
    required this.actorId,
    String? initialDate,
  }) : super(
         ReportsState(
           selectedDate:
               initialDate ?? DateTime.now().toIso8601String().substring(0, 10),
         ),
       );

  bool _validIsoDate(String value) {
    final trimmed = value.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return false;
    final parsed = DateTime.tryParse(trimmed);
    return parsed != null &&
        parsed.toIso8601String().substring(0, 10) == trimmed;
  }

  @override
  void emit(ReportsState state) {
    if (isClosed) return;
    super.emit(state);
  }

  void selectTab(ReportsTab tab) {
    emit(state.copyWith(tab: tab, clearError: true));
  }

  Future<void> load({String? date}) async {
    if (_working) return;
    final targetDate = (date ?? state.selectedDate).trim();
    if (!_validIsoDate(targetDate)) {
      emit(state.copyWith(error: 'Enter a valid YYYY-MM-DD report date.'));
      return;
    }
    _working = true;
    emit(
      state.copyWith(busy: true, selectedDate: targetDate, clearError: true),
    );
    try {
      final snap = await repository.loadReport(
        actorId: actorId,
        date: targetDate,
      );
      emit(state.copyWith(busy: false, snapshot: snap, clearError: true));
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error: 'Daily reports and reconciliation views could not be loaded.',
        ),
      );
    } finally {
      _working = false;
    }
  }
}
