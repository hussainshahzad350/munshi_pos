import 'package:bloc/bloc.dart';
import 'dashboard_repository.dart';

class DashboardState {
  final bool busy;
  final ShopDashboardSnapshot? snapshot;
  final String? error;

  const DashboardState({this.busy = false, this.snapshot, this.error});

  DashboardState copyWith({
    bool? busy,
    ShopDashboardSnapshot? snapshot,
    String? error,
    bool clearError = false,
  }) => DashboardState(
    busy: busy ?? this.busy,
    snapshot: snapshot ?? this.snapshot,
    error: clearError ? null : (error ?? this.error),
  );
}

class DashboardCubit extends Cubit<DashboardState> {
  final DashboardRepository repository;
  final String actorId;
  final String Function() todayIso;
  bool _working = false;

  DashboardCubit(
    this.repository, {
    required this.actorId,
    String Function()? todayIso,
  }) : todayIso =
           todayIso ??
           (() => DateTime.now().toIso8601String().substring(0, 10)),
       super(const DashboardState());

  @override
  void emit(DashboardState state) {
    if (isClosed) return;
    super.emit(state);
  }

  Future<void> load({String? date}) async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final snap = await repository.loadSummary(
        date: date ?? todayIso(),
        actorId: actorId,
      );
      emit(state.copyWith(busy: false, snapshot: snap, clearError: true));
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          error: 'Could not load shop dashboard summary.',
        ),
      );
    } finally {
      _working = false;
    }
  }
}
