import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/features/backup/backup_cubit.dart';
import 'package:munshi_pos/features/backup/backup_repository.dart';

IntegrityReport _report({
  bool integrityOk = true,
  bool foreignKeysOk = true,
  bool schemaCompatible = true,
  ChecksumStatus? checksumStatus = ChecksumStatus.valid,
  Map<String, int> mismatches = const {'stock_reconciliation': 0},
}) => IntegrityReport(
  targetLabel: 'test.db',
  checkedAtUtc: '2026-12-31T10:00:00.000Z',
  schemaVersion: 14,
  maxSupportedSchemaVersion: 14,
  schemaCompatible: schemaCompatible,
  integrityOk: integrityOk,
  integrityErrors: integrityOk ? const [] : const ['corrupt page'],
  foreignKeysOk: foreignKeysOk,
  foreignKeyErrors: foreignKeysOk ? const [] : const ['fk violation'],
  checksumStatus: checksumStatus,
  reconciliationMismatches: mismatches,
  checkedViews: mismatches.keys.toList(),
);

BackupOverview _overview({String dir = '/backups'}) => BackupOverview(
  defaultBackupDirectory: dir,
  lastBackup: null,
  recentAuditEntries: const [],
  schemaVersion: 14,
);

BackupManifestRecord _manifest(String path) => BackupManifestRecord(
  filename: 'munshi_backup_2026-12-31_100000.db',
  filePath: path,
  sidecarPath: '$path.sha256.json',
  sha256Hex: 'a' * 64,
  bytes: 8192,
  createdAtUtc: '2026-12-31T10:00:00.000Z',
  schemaVersion: 14,
  actorId: 'owner-1',
);

class _ControllableBackupRepository implements BackupRepository {
  Future<BackupOverview> Function()? onLoad;
  Future<BackupManifestRecord> Function(String dest, String actorId)? onCreate;
  Future<IntegrityReport> Function()? onVerifyLive;
  Future<IntegrityReport> Function(String path)? onVerifyFile;
  Future<RestoreOutcomeSummary> Function(String path, String actorId)? onRestore;

  @override
  Future<BackupOverview> loadOverview({required String actorId}) =>
      onLoad != null ? onLoad!() : Future.value(_overview());

  @override
  Future<BackupManifestRecord> createBackup({
    required String destinationDirectory,
    required String actorId,
  }) => onCreate != null
      ? onCreate!(destinationDirectory, actorId)
      : Future.value(_manifest('$destinationDirectory/bkp.db'));

  @override
  Future<IntegrityReport> verifyLiveDatabase({required String actorId}) =>
      onVerifyLive != null ? onVerifyLive!() : Future.value(_report());

  @override
  Future<IntegrityReport> verifyBackupFile({
    required String filePath,
    required String actorId,
  }) => onVerifyFile != null
      ? onVerifyFile!(filePath)
      : Future.value(_report());

  @override
  Future<RestoreOutcomeSummary> restoreFromBackup({
    required String backupFilePath,
    required String actorId,
    String? adminPin,
  }) => onRestore != null
      ? onRestore!(backupFilePath, actorId)
      : Future.value(
          RestoreOutcomeSummary(
            sourceFilename: 'bkp.db',
            sourcePath: backupFilePath,
            safetySnapshotPath: '/pre/pre_restore.db',
            safetySnapshotFilename: 'pre_restore.db',
            postRestoreReport: _report(),
            restoredAtUtc: '2026-12-31T10:05:00.000Z',
          ),
        );
}

void main() {
  test('load populates default path and handles generic exceptions', () async {
    final repo = _ControllableBackupRepository();
    final cubit = BackupCubit(repo, actorId: 'owner-1');
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.state.busy, isFalse);
    expect(cubit.state.destinationPath, '/backups');
    expect(cubit.state.error, isNull);

    repo.onLoad = () => Future.error(StateError('boom'));
    await cubit.load();
    expect(cubit.state.busy, isFalse);
    expect(cubit.state.error, contains('could not be loaded'));
  });

  test(
    'setDestinationPath and setRestorePath clear prior error and candidate report',
    () async {
      final repo = _ControllableBackupRepository();
      final cubit = BackupCubit(repo, actorId: 'owner-1');
      addTearDown(cubit.close);

      await cubit.createBackup(destinationDirectory: '   ');
      expect(cubit.state.error, contains('destination folder'));

      cubit.setDestinationPath('/custom/dir');
      expect(cubit.state.destinationPath, '/custom/dir');
      expect(cubit.state.error, isNull);

      await cubit.verifyCandidateBackup(filePath: '/a/b.db');
      expect(cubit.state.candidateReport, isNotNull);

      cubit.setRestorePath('/a/c.db');
      expect(cubit.state.restorePath, '/a/c.db');
      expect(cubit.state.candidateReport, isNull);
    },
  );

  test(
    'createBackup handles success, BackupValidationException, and unexpected errors',
    () async {
      final repo = _ControllableBackupRepository();
      final cubit = BackupCubit(repo, actorId: 'owner-1');
      addTearDown(cubit.close);

      // Success populates lastCreatedBackup and default restorePath.
      await cubit.createBackup(destinationDirectory: '/out');
      expect(cubit.state.lastCreatedBackup, isNotNull);
      expect(cubit.state.restorePath, '/out/bkp.db');
      expect(cubit.state.notice, contains('Backup saved'));

      // Validation error preserves report and displays exact message.
      final failedReport = _report(integrityOk: false);
      repo.onCreate = (_, _) => Future.error(
        BackupValidationException('Pre-backup failed', report: failedReport),
      );
      await cubit.createBackup(destinationDirectory: '/out');
      expect(cubit.state.liveReport, failedReport);
      expect(cubit.state.error, 'Pre-backup failed');

      // Unexpected I/O error emits user-safe message.
      repo.onCreate = (_, _) => Future.error(Exception('disk full'));
      await cubit.createBackup(destinationDirectory: '/out');
      expect(cubit.state.error, contains('permissions and free disk space'));
    },
  );

  test(
    'verifyLiveDatabase covers passed, failed integrity, and thrown error branches',
    () async {
      final repo = _ControllableBackupRepository();
      final cubit = BackupCubit(repo, actorId: 'owner-1');
      addTearDown(cubit.close);

      await cubit.verifyLiveDatabase();
      expect(cubit.state.notice, 'Database integrity check passed.');
      expect(cubit.state.error, isNull);

      repo.onVerifyLive = () async => _report(
        mismatches: const {'stock_reconciliation': 2},
        checksumStatus: null,
      );
      await cubit.verifyLiveDatabase();
      expect(cubit.state.notice, isNull);
      expect(cubit.state.error, contains('reported issues'));

      repo.onVerifyLive = () => Future.error(StateError('locked'));
      await cubit.verifyLiveDatabase();
      expect(cubit.state.error, contains('Could not run integrity'));
    },
  );

  test(
    'verifyCandidateBackup covers blank path, valid, missing sidecar, mismatch, corrupt/incompatible, and exception',
    () async {
      final repo = _ControllableBackupRepository();
      final cubit = BackupCubit(repo, actorId: 'owner-1');
      addTearDown(cubit.close);

      await cubit.verifyCandidateBackup(filePath: ' ');
      expect(cubit.state.error, contains('backup .db file path'));

      await cubit.verifyCandidateBackup(filePath: '/b/ok.db');
      expect(cubit.state.notice, contains('SHA-256 checksum passed'));

      // Missing sidecar manifest branch.
      repo.onVerifyFile = (_) async =>
          _report(checksumStatus: ChecksumStatus.missing);
      await cubit.verifyCandidateBackup(filePath: '/b/no_sidecar.db');
      expect(cubit.state.error, contains('Missing SHA-256 sidecar manifest'));

      // Tamper mismatch branch.
      repo.onVerifyFile = (_) async =>
          _report(checksumStatus: ChecksumStatus.mismatch);
      await cubit.verifyCandidateBackup(filePath: '/b/tampered.db');
      expect(cubit.state.error, contains('Backup verification failed'));

      // Corrupt / newer schema branch.
      repo.onVerifyFile = (_) async => _report(schemaCompatible: false);
      await cubit.verifyCandidateBackup(filePath: '/b/newer.db');
      expect(cubit.state.error, contains('Backup verification failed'));

      // Unexpected exception branch.
      repo.onVerifyFile = (_) => Future.error(Exception('io error'));
      await cubit.verifyCandidateBackup(filePath: '/b/err.db');
      expect(cubit.state.error, contains('Could not inspect'));
    },
  );

  test(
    'restoreFromBackup covers blank path, success, BackupValidationException, and unexpected errors',
    () async {
      final repo = _ControllableBackupRepository();
      final cubit = BackupCubit(repo, actorId: 'owner-1');
      addTearDown(cubit.close);

      await cubit.restoreFromBackup(filePath: '');
      expect(cubit.state.error, contains('backup .db file path'));

      await cubit.restoreFromBackup(filePath: '/b/good.db');
      expect(cubit.state.lastRestore, isNotNull);
      expect(cubit.state.notice, contains('Restored bkp.db'));

      final badReport = _report(checksumStatus: ChecksumStatus.mismatch);
      repo.onRestore = (_, _) => Future.error(
        BackupValidationException('Checksum mismatch', report: badReport),
      );
      await cubit.restoreFromBackup(filePath: '/b/bad.db');
      expect(cubit.state.candidateReport, badReport);
      expect(cubit.state.error, 'Checksum mismatch');

      repo.onRestore = (_, _) => Future.error(StateError('rename failed'));
      await cubit.restoreFromBackup(filePath: '/b/fail.db');
      expect(cubit.state.error, contains('previous database was kept safe'));
    },
  );

  test(
    'BackupCubit guards post-await emit safely when closed mid-operation',
    () async {
      final completer = Completer<BackupOverview>();
      final repo = _ControllableBackupRepository()
        ..onLoad = () => completer.future;
      final cubit = BackupCubit(repo, actorId: 'owner-1');

      final pending = cubit.load();
      await cubit.close();
      completer.complete(_overview());
      await expectLater(pending, completes);
    },
  );
}
