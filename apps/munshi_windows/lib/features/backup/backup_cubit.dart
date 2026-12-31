import 'package:bloc/bloc.dart';
import 'backup_repository.dart';

class BackupState {
  final bool busy;
  final String? busyAction;
  final BackupOverview? overview;
  final String destinationPath;
  final String restorePath;
  final BackupManifestRecord? lastCreatedBackup;
  final IntegrityReport? liveReport;
  final IntegrityReport? candidateReport;
  final RestoreOutcomeSummary? lastRestore;
  final String? notice;
  final String? error;

  const BackupState({
    this.busy = false,
    this.busyAction,
    this.overview,
    this.destinationPath = '',
    this.restorePath = '',
    this.lastCreatedBackup,
    this.liveReport,
    this.candidateReport,
    this.lastRestore,
    this.notice,
    this.error,
  });

  BackupManifestRecord? get displayLastBackup =>
      lastCreatedBackup ?? overview?.lastBackup;

  BackupState copyWith({
    bool? busy,
    String? busyAction,
    bool clearBusyAction = false,
    BackupOverview? overview,
    String? destinationPath,
    String? restorePath,
    BackupManifestRecord? lastCreatedBackup,
    IntegrityReport? liveReport,
    IntegrityReport? candidateReport,
    bool clearCandidateReport = false,
    RestoreOutcomeSummary? lastRestore,
    String? notice,
    bool clearNotice = false,
    String? error,
    bool clearError = false,
  }) => BackupState(
    busy: busy ?? this.busy,
    busyAction: clearBusyAction ? null : (busyAction ?? this.busyAction),
    overview: overview ?? this.overview,
    destinationPath: destinationPath ?? this.destinationPath,
    restorePath: restorePath ?? this.restorePath,
    lastCreatedBackup: lastCreatedBackup ?? this.lastCreatedBackup,
    liveReport: liveReport ?? this.liveReport,
    candidateReport: clearCandidateReport
        ? null
        : (candidateReport ?? this.candidateReport),
    lastRestore: lastRestore ?? this.lastRestore,
    notice: clearNotice ? null : (notice ?? this.notice),
    error: clearError ? null : (error ?? this.error),
  );
}

/// Cubit managing offline SQLite backup creation, integrity/reconciliation
/// verification, and safe atomic restore with pre-restore rollback protection.
class BackupCubit extends Cubit<BackupState> {
  final BackupRepository repository;
  final String actorId;
  bool _working = false;

  BackupCubit(this.repository, {required this.actorId})
    : super(const BackupState());

  @override
  void emit(BackupState state) {
    if (isClosed) return;
    super.emit(state);
  }

  void setDestinationPath(String value) {
    emit(state.copyWith(destinationPath: value, clearError: true));
  }

  void setRestorePath(String value) {
    emit(
      state.copyWith(
        restorePath: value,
        clearCandidateReport: true,
        clearError: true,
      ),
    );
  }

  Future<void> load() async {
    if (_working) return;
    _working = true;
    emit(state.copyWith(busy: true, busyAction: 'load', clearError: true));
    try {
      final overview = await repository.loadOverview(actorId: actorId);
      final nextDest = state.destinationPath.isEmpty
          ? overview.defaultBackupDirectory
          : state.destinationPath;
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          overview: overview,
          destinationPath: nextDest,
          clearError: true,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          error: 'Backup status and audit log could not be loaded.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  Future<void> createBackup({String? destinationDirectory}) async {
    if (_working) return;
    final dest = (destinationDirectory ?? state.destinationPath).trim();
    if (dest.isEmpty) {
      emit(state.copyWith(error: 'Enter a destination folder path first.'));
      return;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        busyAction: 'backup',
        destinationPath: dest,
        clearNotice: true,
        clearError: true,
      ),
    );
    try {
      final manifest = await repository.createBackup(
        destinationDirectory: dest,
        actorId: actorId,
      );
      final overview = await repository.loadOverview(actorId: actorId);
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          overview: overview,
          lastCreatedBackup: manifest,
          restorePath: state.restorePath.isEmpty
              ? manifest.filePath
              : state.restorePath,
          notice: 'Backup saved: ${manifest.filename}',
          clearError: true,
        ),
      );
    } on BackupValidationException catch (e) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          liveReport: e.report ?? state.liveReport,
          error: e.message,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          error: 'Backup could not be completed. Check folder permissions and free disk space.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  Future<void> verifyLiveDatabase() async {
    if (_working) return;
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        busyAction: 'verify_live',
        clearNotice: true,
        clearError: true,
      ),
    );
    try {
      final report = await repository.verifyLiveDatabase(actorId: actorId);
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          liveReport: report,
          notice: report.passed
              ? 'Database integrity check passed.'
              : null,
          error: report.passed
              ? null
              : 'Database integrity check reported issues. Review details below.',
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          error: 'Could not run integrity verification on the live database.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  Future<void> verifyCandidateBackup({String? filePath}) async {
    if (_working) return;
    final path = (filePath ?? state.restorePath).trim();
    if (path.isEmpty) {
      emit(state.copyWith(error: 'Enter or select a backup .db file path first.'));
      return;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        busyAction: 'verify_file',
        restorePath: path,
        clearNotice: true,
        clearError: true,
      ),
    );
    try {
      final report = await repository.verifyBackupFile(
        filePath: path,
        actorId: actorId,
      );
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          candidateReport: report,
          notice: report.passed
              ? 'Backup file integrity and SHA-256 checksum passed.'
              : null,
          error: report.passed
              ? null
              : (report.checksumMissing
                    ? 'Missing SHA-256 sidecar manifest (.sha256.json). Restore requires a verified manifest.'
                    : 'Backup verification failed. Do not restore this file.'),
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          error: 'Could not inspect the selected backup file.',
        ),
      );
    } finally {
      _working = false;
    }
  }

  Future<void> restoreFromBackup({String? filePath}) async {
    if (_working) return;
    final path = (filePath ?? state.restorePath).trim();
    if (path.isEmpty) {
      emit(state.copyWith(error: 'Enter or select a backup .db file path first.'));
      return;
    }
    _working = true;
    emit(
      state.copyWith(
        busy: true,
        busyAction: 'restore',
        restorePath: path,
        clearNotice: true,
        clearError: true,
      ),
    );
    try {
      final outcome = await repository.restoreFromBackup(
        backupFilePath: path,
        actorId: actorId,
      );
      final overview = await repository.loadOverview(actorId: actorId);
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          overview: overview,
          lastRestore: outcome,
          liveReport: outcome.postRestoreReport,
          notice:
              'Restored ${outcome.sourceFilename}. Safety snapshot saved: ${outcome.safetySnapshotFilename}',
          clearError: true,
        ),
      );
    } on BackupValidationException catch (e) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          candidateReport: e.report ?? state.candidateReport,
          error: e.message,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          busy: false,
          clearBusyAction: true,
          error:
              'Restore failed and the previous database was kept safe. Check disk space and file access.',
        ),
      );
    } finally {
      _working = false;
    }
  }
}
