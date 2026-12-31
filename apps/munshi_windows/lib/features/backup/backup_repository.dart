import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/backup_inspection.dart';
import 'package:pos_data/database.dart';

import '../reports/reports_repository.dart' show kReconciliationViews;

/// Sidecar SHA-256 checksum validation state for a backup `.db` file.
enum ChecksumStatus { valid, missing, mismatch }

/// Manifest metadata written to `<backup>.sha256.json`.
class BackupManifestRecord {
  final String filename;
  final String filePath;
  final String sidecarPath;
  final String sha256Hex;
  final int bytes;
  final String createdAtUtc;
  final int schemaVersion;
  final String actorId;

  const BackupManifestRecord({
    required this.filename,
    required this.filePath,
    required this.sidecarPath,
    required this.sha256Hex,
    required this.bytes,
    required this.createdAtUtc,
    required this.schemaVersion,
    required this.actorId,
  });

  Map<String, Object?> toJson() => {
    'filename': filename,
    'sha256': sha256Hex,
    'bytes': bytes,
    'created_at': createdAtUtc,
    'schema_version': schemaVersion,
    'actor_id': actorId,
  };

  static BackupManifestRecord fromJson(
    Map<String, Object?> json, {
    required String filePath,
    required String sidecarPath,
  }) {
    final filename = json['filename'];
    final sha256Hex = json['sha256'];
    final bytes = json['bytes'];
    final createdAt = json['created_at'];
    final schemaVersion = json['schema_version'];
    final actorId = json['actor_id'];
    if (filename is! String ||
        sha256Hex is! String ||
        bytes is! int ||
        createdAt is! String ||
        schemaVersion is! int ||
        actorId is! String) {
      throw const FormatException('Invalid backup sidecar manifest JSON.');
    }
    return BackupManifestRecord(
      filename: filename,
      filePath: filePath,
      sidecarPath: sidecarPath,
      sha256Hex: sha256Hex,
      bytes: bytes,
      createdAtUtc: createdAt,
      schemaVersion: schemaVersion,
      actorId: actorId,
    );
  }
}

/// Complete integrity & reconciliation verification report for either the live
/// database or an offline backup file.
class IntegrityReport {
  final String targetLabel;
  final String checkedAtUtc;
  final int schemaVersion;
  final int maxSupportedSchemaVersion;
  final bool schemaCompatible;
  final bool integrityOk;
  final List<String> integrityErrors;
  final bool foreignKeysOk;
  final List<String> foreignKeyErrors;
  final ChecksumStatus? checksumStatus;
  final String? expectedSha256;
  final String? actualSha256;
  final Map<String, int> reconciliationMismatches;
  final List<String> checkedViews;
  final String? openError;

  const IntegrityReport({
    required this.targetLabel,
    required this.checkedAtUtc,
    required this.schemaVersion,
    required this.maxSupportedSchemaVersion,
    required this.schemaCompatible,
    required this.integrityOk,
    required this.integrityErrors,
    required this.foreignKeysOk,
    required this.foreignKeyErrors,
    this.checksumStatus,
    this.expectedSha256,
    this.actualSha256,
    required this.reconciliationMismatches,
    required this.checkedViews,
    this.openError,
  });

  bool get reconciliationOk =>
      reconciliationMismatches.values.every((count) => count == 0);

  int get totalReconciliationMismatches =>
      reconciliationMismatches.values.fold(0, (a, b) => a + b);

  bool get checksumFailed => checksumStatus == ChecksumStatus.mismatch;

  bool get checksumMissing => checksumStatus == ChecksumStatus.missing;

  bool get passed =>
      openError == null &&
      schemaCompatible &&
      integrityOk &&
      foreignKeysOk &&
      reconciliationOk &&
      !checksumFailed &&
      !checksumMissing;
}

/// Audit log entry for `backup_created` / `backup_restored` events.
class BackupAuditEntry {
  final String id;
  final String documentId;
  final String timestampUtc;
  final String actorId;
  final String action;
  final String reason;

  const BackupAuditEntry({
    required this.id,
    required this.documentId,
    required this.timestampUtc,
    required this.actorId,
    required this.action,
    required this.reason,
  });
}

/// Overview loaded when opening the Backup & restore view.
class BackupOverview {
  final String defaultBackupDirectory;
  final BackupManifestRecord? lastBackup;
  final List<BackupAuditEntry> recentAuditEntries;
  final int schemaVersion;

  const BackupOverview({
    required this.defaultBackupDirectory,
    required this.lastBackup,
    required this.recentAuditEntries,
    required this.schemaVersion,
  });
}

/// Outcome returned after a safe, atomic restore completes.
class RestoreOutcomeSummary {
  final String sourceFilename;
  final String sourcePath;
  final String safetySnapshotPath;
  final String safetySnapshotFilename;
  final IntegrityReport postRestoreReport;
  final String restoredAtUtc;

  const RestoreOutcomeSummary({
    required this.sourceFilename,
    required this.sourcePath,
    required this.safetySnapshotPath,
    required this.safetySnapshotFilename,
    required this.postRestoreReport,
    required this.restoredAtUtc,
  });
}

/// Thrown when a backup or restore validation gate rejects an operation.
class BackupValidationException implements Exception {
  final String message;
  final IntegrityReport? report;

  const BackupValidationException(this.message, {this.report});

  @override
  String toString() => message;
}

/// Feature-scoped repository contract for offline SQLite Backup, Restore &
/// Integrity Verification (T15).
abstract interface class BackupRepository {
  Future<BackupOverview> loadOverview({required String actorId});

  Future<BackupManifestRecord> createBackup({
    required String destinationDirectory,
    required String actorId,
  });

  Future<IntegrityReport> verifyLiveDatabase({required String actorId});

  Future<IntegrityReport> verifyBackupFile({
    required String filePath,
    required String actorId,
  });

  Future<RestoreOutcomeSummary> restoreFromBackup({
    required String backupFilePath,
    required String actorId,
    String? adminPin,
  });
}

/// Concrete SQLite-backed implementation reusing [ApplicationDatabase]
/// (`VACUUM INTO` hot snapshots + `swapDatabaseFile` close/swap/reopen with
/// automatic rollback) and [kReconciliationViews].
class SqliteBackupRepository implements BackupRepository {
  final ApplicationDatabase owner;
  final DateTime Function() clock;
  final Directory? overrideDefaultBackupDir;
  final Future<bool> Function(String actorId, String pin)? adminPinVerifier;
  final void Function()? onSessionsRevoked;
  int _auditSequence = 0;

  SqliteBackupRepository(
    this.owner, {
    DateTime Function()? clock,
    this.overrideDefaultBackupDir,
    this.adminPinVerifier,
    this.onSessionsRevoked,
  }) : clock = clock ?? (() => DateTime.now().toUtc());

  Directory get _defaultBackupDir =>
      overrideDefaultBackupDir ?? Directory('${owner.home.path}/backups');

  Directory get _preRestoreDir =>
      Directory('${owner.home.path}/pre_restore_backups');

  int get _maxSchemaVersion => owner.schema.version;

  static String formatTimestampForFile(DateTime utc) {
    final u = utc.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${u.year.toString().padLeft(4, '0')}-'
        '${two(u.month)}-${two(u.day)}_'
        '${two(u.hour)}${two(u.minute)}${two(u.second)}';
  }

  String _nextAvailableFilename(
    Directory dir, {
    required String prefix,
    required DateTime now,
  }) {
    final stamp = formatTimestampForFile(now);
    final base = '${prefix}_$stamp.db';
    if (!File('${dir.path}${Platform.pathSeparator}$base').existsSync()) {
      return base;
    }
    var index = 2;
    while (true) {
      final candidate = '${prefix}_${stamp}_$index.db';
      if (!File('${dir.path}${Platform.pathSeparator}$candidate').existsSync()) {
        return candidate;
      }
      index++;
    }
  }

  Future<String> _computeSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  /// Safely replaces [target] with [staging] by moving [target] aside first
  /// (never calling `deleteSync()` on [target] before `rename()` completes).
  /// If moving [staging] into place fails, restores [target] from the backup.
  Future<void> _safeRenameReplace(File staging, File target) async {
    final prev = File('${target.path}.prev_bak');
    final hadExisting = target.existsSync();
    if (prev.existsSync()) {
      prev.deleteSync();
    }
    if (hadExisting) {
      await target.rename(prev.path);
    }
    try {
      await staging.rename(target.path);
    } catch (_) {
      if (hadExisting && prev.existsSync() && !target.existsSync()) {
        try {
          await prev.rename(target.path);
        } catch (_) {}
      }
      rethrow;
    }
    if (hadExisting && prev.existsSync()) {
      try {
        prev.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _atomicWriteFile(File target, String content) async {
    final tmp = File(
      '${target.path}.${pid}_${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await tmp.writeAsString(content, flush: true);
      await _safeRenameReplace(tmp, target);
    } catch (_) {
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> _verifyAdminActor(MunshiDatabase db, String actorId) async {
    final trimmed = actorId.trim();
    if (trimmed.isEmpty) {
      throw const BackupValidationException(
        'Active Owner identity is required for backup/restore operations.',
      );
    }
    final rows = await db
        .customSelect(
          'SELECT role, active FROM auth_users WHERE id = ?',
          variables: [Variable<String>(trimmed)],
        )
        .get();
    if (rows.isEmpty) {
      throw const BackupValidationException(
        'Unauthorized actor: user account does not exist.',
      );
    }
    final row = rows.single;
    final role = row.read<String>('role');
    final active = row.read<int>('active') == 1;
    if (!active || role != 'admin') {
      throw const BackupValidationException(
        'Only an active Owner (admin) account may perform backup or restore.',
      );
    }
  }

  String _sidecarPathFor(String dbFilePath) => '$dbFilePath.sha256.json';

  Future<void> _recordAuditEvent(
    MunshiDatabase db, {
    required String actorId,
    required String action,
    required String reason,
    required DateTime nowUtc,
  }) async {
    final seq = ++_auditSequence;
    final stamp = nowUtc.toUtc().microsecondsSinceEpoch;
    final docId = 'doc_${action}_${stamp}_$seq';
    final reqId = 'req_${action}_${stamp}_$seq';
    final auditId = 'aud_${action}_${stamp}_$seq';
    final iso = nowUtc.toUtc().toIso8601String();

    await db.transaction(() async {
      await db.customStatement(
        'INSERT INTO documents '
        '(id, request_id, kind, actor_id, effective_at, entered_at, zone, reason, reverses_id) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL)',
        [
          docId,
          reqId,
          'correction',
          actorId,
          iso,
          iso,
          'Asia/Karachi',
          reason,
        ],
      );
      await db.customStatement(
        'INSERT INTO audit_events (id, document_id, actor_id, action, reason) '
        'VALUES (?, ?, ?, ?, ?)',
        [auditId, docId, actorId, action, reason],
      );
    });
  }

  Future<void> _verifyReadActor(MunshiDatabase db, String actorId) async {
    final trimmed = actorId.trim();
    if (trimmed.isEmpty) throw AuthenticationFailure();
    final total = (await db
            .customSelect('SELECT count(*) AS n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) throw AuthenticationFailure();
    final rows = await db
        .customSelect(
          'SELECT role, active FROM auth_users WHERE id = ?',
          variables: [Variable<String>(trimmed)],
        )
        .get();
    if (rows.length != 1) throw AuthenticationFailure();
    final role = rows.single.read<String>('role');
    final active = rows.single.read<int>('active') == 1;
    if (!active || role != 'admin') throw AuthenticationFailure();
  }

  @override
  Future<BackupOverview> loadOverview({required String actorId}) async {
    final auditEntries = await owner.use((db) async {
      await _verifyReadActor(db, actorId);
      final rows = await db
          .customSelect(
            'SELECT a.id, a.document_id, d.effective_at, a.actor_id, a.action, a.reason '
            'FROM audit_events a '
            'JOIN documents d ON d.id = a.document_id '
            "WHERE a.action IN ('backup_created', 'backup_restored') "
            'ORDER BY d.effective_at DESC, d.entered_at DESC, a.id DESC '
            'LIMIT 25',
          )
          .get();
      return [
        for (final row in rows)
          BackupAuditEntry(
            id: row.read<String>('id'),
            documentId: row.read<String>('document_id'),
            timestampUtc: row.read<String>('effective_at'),
            actorId: row.read<String>('actor_id'),
            action: row.read<String>('action'),
            reason: row.read<String>('reason'),
          ),
      ];
    });

    BackupManifestRecord? lastBackup;
    if (_defaultBackupDir.existsSync()) {
      final manifests = <BackupManifestRecord>[];
      for (final entity in _defaultBackupDir.listSync()) {
        if (entity is File && entity.path.endsWith('.sha256.json')) {
          try {
            final decoded =
                jsonDecode(await entity.readAsString()) as Map<String, Object?>;
            final dbPath = entity.path.substring(
              0,
              entity.path.length - '.sha256.json'.length,
            );
            manifests.add(
              BackupManifestRecord.fromJson(
                decoded,
                filePath: dbPath,
                sidecarPath: entity.path,
              ),
            );
          } catch (_) {
            // Skip malformed manifests when listing overview.
          }
        }
      }
      manifests.sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
      if (manifests.isNotEmpty) lastBackup = manifests.first;
    }

    return BackupOverview(
      defaultBackupDirectory: _defaultBackupDir.path,
      lastBackup: lastBackup,
      recentAuditEntries: auditEntries,
      schemaVersion: _maxSchemaVersion,
    );
  }

  @override
  Future<BackupManifestRecord> createBackup({
    required String destinationDirectory,
    required String actorId,
  }) async {
    final trimmedDir = destinationDirectory.trim();
    if (trimmedDir.isEmpty) {
      throw const BackupValidationException(
        'Choose a valid destination folder for the backup.',
      );
    }
    if (actorId.trim().isEmpty) {
      throw const BackupValidationException(
        'Active Owner identity is required to create a backup.',
      );
    }

    final destDir = Directory(trimmedDir);
    final destType = FileSystemEntity.typeSync(destDir.path, followLinks: false);
    if (destType == FileSystemEntityType.link ||
        (destType != FileSystemEntityType.notFound &&
            destType != FileSystemEntityType.directory)) {
      throw const BackupValidationException(
        'Backup destination must be a regular directory (symlinks are not allowed).',
      );
    }
    if (destType == FileSystemEntityType.notFound) {
      destDir.createSync(recursive: true);
    }

    // Verify active Owner (admin) authority before touching files.
    await owner.use((db) => _verifyAdminActor(db, actorId));

    final nowUtc = clock().toUtc();
    final filename = _nextAvailableFilename(
      destDir,
      prefix: 'munshi_backup',
      now: nowUtc,
    );
    final finalDbFile = File('${destDir.path}${Platform.pathSeparator}$filename');
    final tmpDbFile = File('${finalDbFile.path}.tmp');
    final sidecarFile = File(_sidecarPathFor(finalDbFile.path));

    // Step 1: Pre-backup integrity verification on the live database.
    final preCheck = await verifyLiveDatabase(actorId: actorId);
    if (!preCheck.passed) {
      throw BackupValidationException(
        'Pre-backup integrity check failed; backup was cancelled.',
        report: preCheck,
      );
    }

    try {
      // Step 2: Hot, consistent snapshot via SQLite VACUUM INTO a .tmp file.
      final bytes = await owner.vacuumIntoSnapshot(tmpDbFile);

      // Step 3: Verify the temporary snapshot before promoting it.
      final tmpInspection = inspectSqliteFile(
        tmpDbFile,
        reconciliationViews: kReconciliationViews,
        maxSupportedSchemaVersion: _maxSchemaVersion,
      );
      if (!tmpInspection.passed) {
        throw BackupValidationException(
          'Created snapshot failed integrity verification.',
          report: _toIntegrityReport(
            tmpInspection,
            targetLabel: filename,
            checkedAtUtc: nowUtc.toIso8601String(),
          ),
        );
      }

      // Step 4: Compute SHA-256 checksum on the verified .tmp file.
      final sha256Hex = await _computeSha256(tmpDbFile);

      // Step 5: Atomically promote .tmp to final backup filename without
      // deleting any existing destination first.
      await _safeRenameReplace(tmpDbFile, finalDbFile);

      // Step 6: Save sidecar SHA-256 manifest JSON atomically.
      final manifest = BackupManifestRecord(
        filename: filename,
        filePath: finalDbFile.path,
        sidecarPath: sidecarFile.path,
        sha256Hex: sha256Hex,
        bytes: bytes,
        createdAtUtc: nowUtc.toIso8601String(),
        schemaVersion: tmpInspection.schemaVersion,
        actorId: actorId,
      );
      await _atomicWriteFile(
        sidecarFile,
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      );

      // Step 7: Record immutable audit_events row stamped with active Owner.
      final shortHash = sha256Hex.length >= 12
          ? sha256Hex.substring(0, 12)
          : sha256Hex;
      await owner.use(
        (db) => _recordAuditEvent(
          db,
          actorId: actorId,
          action: 'backup_created',
          reason: 'Backup created: $filename (sha256: $shortHash)',
          nowUtc: nowUtc,
        ),
      );

      return manifest;
    } catch (_) {
      if (tmpDbFile.existsSync()) {
        try {
          tmpDbFile.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  IntegrityReport _toIntegrityReport(
    SqliteFileInspection inspection, {
    required String targetLabel,
    required String checkedAtUtc,
    ChecksumStatus? checksumStatus,
    String? expectedSha256,
    String? actualSha256,
  }) => IntegrityReport(
    targetLabel: targetLabel,
    checkedAtUtc: checkedAtUtc,
    schemaVersion: inspection.schemaVersion,
    maxSupportedSchemaVersion: inspection.maxSupportedSchemaVersion,
    schemaCompatible: inspection.schemaCompatible,
    integrityOk: inspection.integrityOk,
    integrityErrors: inspection.integrityErrors,
    foreignKeysOk: inspection.foreignKeysOk,
    foreignKeyErrors: inspection.foreignKeyErrors,
    checksumStatus: checksumStatus,
    expectedSha256: expectedSha256,
    actualSha256: actualSha256,
    reconciliationMismatches: inspection.reconciliationMismatches,
    checkedViews: inspection.checkedViews,
    openError: inspection.openError,
  );

  @override
  Future<IntegrityReport> verifyLiveDatabase({required String actorId}) async {
    final nowUtc = clock().toUtc().toIso8601String();
    return owner.use((db) async {
      await _verifyReadActor(db, actorId);
      final versionRow = await db
          .customSelect('PRAGMA user_version;')
          .getSingle();
      final schemaVersion = versionRow.data.values.first as int? ?? 0;

      final integrityRows = await db
          .customSelect('PRAGMA integrity_check;')
          .get();
      final integrityMessages = [
        for (final row in integrityRows) '${row.data.values.first ?? ''}',
      ];
      final integrityOk =
          integrityMessages.length == 1 &&
          integrityMessages.single.trim().toLowerCase() == 'ok';
      final integrityErrors = integrityOk ? const <String>[] : integrityMessages;

      final fkRows = await db.customSelect('PRAGMA foreign_key_check;').get();
      final fkErrors = [
        for (final row in fkRows)
          'table=${row.data['table']} rowid=${row.data['rowid']} '
              'parent=${row.data['parent']} fkid=${row.data['fkid']}',
      ];

      final existingViewRows = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type='view'")
          .get();
      final existingViews = {
        for (final r in existingViewRows) r.read<String>('name'),
      };

      final checkedViews = <String>[];
      final mismatches = <String, int>{};
      for (final view in kReconciliationViews) {
        if (!existingViews.contains(view)) continue;
        checkedViews.add(view);
        final countRow = await db
            .customSelect('SELECT count(*) AS n FROM "$view"')
            .getSingle();
        mismatches[view] = countRow.read<int>('n');
      }

      final schemaCompatible =
          schemaVersion >= 1 && schemaVersion <= _maxSchemaVersion;

      return IntegrityReport(
        targetLabel: 'Live database (shop.sqlite)',
        checkedAtUtc: nowUtc,
        schemaVersion: schemaVersion,
        maxSupportedSchemaVersion: _maxSchemaVersion,
        schemaCompatible: schemaCompatible,
        integrityOk: integrityOk,
        integrityErrors: integrityErrors,
        foreignKeysOk: fkErrors.isEmpty,
        foreignKeyErrors: fkErrors,
        reconciliationMismatches: mismatches,
        checkedViews: checkedViews,
      );
    });
  }

  @override
  Future<IntegrityReport> verifyBackupFile({
    required String filePath,
    required String actorId,
  }) async {
    await owner.use((db) => _verifyReadActor(db, actorId));
    final trimmed = filePath.trim();
    final nowUtc = clock().toUtc().toIso8601String();
    if (trimmed.isEmpty) {
      return IntegrityReport(
        targetLabel: '(no file selected)',
        checkedAtUtc: nowUtc,
        schemaVersion: 0,
        maxSupportedSchemaVersion: _maxSchemaVersion,
        schemaCompatible: false,
        integrityOk: false,
        integrityErrors: const ['Enter or choose a backup file path.'],
        foreignKeysOk: false,
        foreignKeyErrors: const [],
        reconciliationMismatches: const {},
        checkedViews: const [],
        openError: 'No backup file path provided.',
      );
    }

    final file = File(trimmed);
    final label = _basename(trimmed);

    if (!isRegularFileWithoutFollowingLinks(file.path)) {
      return IntegrityReport(
        targetLabel: label,
        checkedAtUtc: nowUtc,
        schemaVersion: 0,
        maxSupportedSchemaVersion: _maxSchemaVersion,
        schemaCompatible: false,
        integrityOk: false,
        integrityErrors: const [
          'Backup file was not found or is not a regular file (symlinks are rejected).',
        ],
        foreignKeysOk: false,
        foreignKeyErrors: const [],
        reconciliationMismatches: const {},
        checkedViews: const [],
        openError: 'Backup file was not found or is not a regular file.',
      );
    }

    final inspection = inspectSqliteFile(
      file,
      reconciliationViews: kReconciliationViews,
      maxSupportedSchemaVersion: _maxSchemaVersion,
    );

    final actualSha = await _computeSha256(file);
    final actualBytes = file.lengthSync();
    final sidecar = File(_sidecarPathFor(file.path));
    ChecksumStatus checksumStatus = ChecksumStatus.missing;
    String? expectedSha;

    if (isRegularFileWithoutFollowingLinks(sidecar.path)) {
      try {
        final decoded =
            jsonDecode(await sidecar.readAsString()) as Map<String, Object?>;
        final rawExpected = decoded['sha256'];
        final rawFilename = decoded['filename'];
        final rawBytes = decoded['bytes'];
        final rawSchemaVersion = decoded['schema_version'];
        final rawActorId = decoded['actor_id'];
        if (rawExpected is String && rawExpected.trim().isNotEmpty) {
          expectedSha = rawExpected.trim().toLowerCase();
          final shaMatches = expectedSha == actualSha.toLowerCase();
          final filenameMatches =
              rawFilename is String && rawFilename == label;
          final bytesMatch = rawBytes is int && rawBytes == actualBytes;
          final schemaMatches =
              rawSchemaVersion is int &&
              rawSchemaVersion == inspection.schemaVersion;
          final actorValid =
              rawActorId is String && rawActorId.trim().isNotEmpty;
          checksumStatus = (shaMatches &&
                  filenameMatches &&
                  bytesMatch &&
                  schemaMatches &&
                  actorValid)
              ? ChecksumStatus.valid
              : ChecksumStatus.mismatch;
          if (!shaMatches) {
            // Keep expectedSha as the declared hash.
          } else if (!filenameMatches ||
              !bytesMatch ||
              !schemaMatches ||
              !actorValid) {
            expectedSha = '(manifest metadata mismatch)';
          }
        } else {
          checksumStatus = ChecksumStatus.mismatch;
          expectedSha = '(invalid manifest)';
        }
      } catch (_) {
        checksumStatus = ChecksumStatus.mismatch;
        expectedSha = '(unreadable manifest)';
      }
    } else if (FileSystemEntity.typeSync(sidecar.path, followLinks: false) ==
        FileSystemEntityType.link) {
      checksumStatus = ChecksumStatus.mismatch;
      expectedSha = '(symlinked manifest rejected)';
    }

    return _toIntegrityReport(
      inspection,
      targetLabel: label,
      checkedAtUtc: nowUtc,
      checksumStatus: checksumStatus,
      expectedSha256: expectedSha,
      actualSha256: actualSha,
    );
  }

  @override
  Future<RestoreOutcomeSummary> restoreFromBackup({
    required String backupFilePath,
    required String actorId,
    String? adminPin,
  }) async {
    final trimmedPath = backupFilePath.trim();
    if (trimmedPath.isEmpty) {
      throw const BackupValidationException(
        'Select a backup file to restore.',
      );
    }

    // Verify active Owner (admin) authority and optional PIN confirmation.
    await owner.use((db) => _verifyAdminActor(db, actorId));
    final verifier = adminPinVerifier;
    if (verifier != null) {
      final pin = adminPin?.trim() ?? '';
      if (pin.isEmpty || !await verifier(actorId.trim(), pin)) {
        throw const BackupValidationException(
          'Admin PIN confirmation failed. Restore cancelled without changing the live database.',
        );
      }
    }

    final candidateFile = File(trimmedPath);
    if (!isRegularFileWithoutFollowingLinks(candidateFile.path)) {
      throw const BackupValidationException(
        'Selected backup file does not exist or is not a regular file (symlinks are rejected).',
      );
    }

    // Step (a): Validate backup integrity, foreign keys, schema compatibility,
    // reconciliation views, and mandatory sidecar SHA-256 manifest.
    final candidateReport = await verifyBackupFile(
      filePath: trimmedPath,
      actorId: actorId,
    );
    if (!candidateReport.schemaCompatible) {
      throw BackupValidationException(
        'Incompatible backup schema version v${candidateReport.schemaVersion} '
        '(supported: v1–v$_maxSchemaVersion). Restore cancelled without changing the live database.',
        report: candidateReport,
      );
    }
    if (candidateReport.checksumMissing) {
      throw BackupValidationException(
        'Missing SHA-256 sidecar manifest (.sha256.json). Restore requires a verified manifest '
        'and was cancelled without changing the live database.',
        report: candidateReport,
      );
    }
    if (candidateReport.checksumFailed) {
      throw BackupValidationException(
        'SHA-256 checksum or manifest verification failed. The backup file may be tampered or corrupted. '
        'Restore cancelled without changing the live database.',
        report: candidateReport,
      );
    }
    if (!candidateReport.passed) {
      throw BackupValidationException(
        'Backup file failed integrity verification. Restore cancelled without changing the live database.',
        report: candidateReport,
      );
    }

    final verifiedSha = candidateReport.actualSha256!.toLowerCase();

    // Step (b): Create a timestamped pre-restore safety snapshot of the live DB.
    final nowUtc = clock().toUtc();
    if (!_preRestoreDir.existsSync()) {
      _preRestoreDir.createSync(recursive: true);
    }
    final safetyFilename = _nextAvailableFilename(
      _preRestoreDir,
      prefix: 'pre_restore',
      now: nowUtc,
    );
    final safetyFile = File(
      '${_preRestoreDir.path}${Platform.pathSeparator}$safetyFilename',
    );
    await owner.vacuumIntoSnapshot(safetyFile);

    final safetyInspection = inspectSqliteFile(
      safetyFile,
      reconciliationViews: kReconciliationViews,
      maxSupportedSchemaVersion: _maxSchemaVersion,
    );
    if (!safetyInspection.passed) {
      if (safetyFile.existsSync()) {
        try {
          safetyFile.deleteSync();
        } catch (_) {}
      }
      throw const BackupValidationException(
        'Could not create a valid pre-restore safety snapshot. Restore cancelled.',
      );
    }

    // Step (c) & (d): Stage candidate, re-hash staged bytes (TOCTOU guard),
    // close live connection, clear stale sidecars with retry, safely swap via
    // rename-backup-first (never deleting live DB before replacement lands),
    // reopen, verify integrity + foreign keys + reconciliation views, revoke
    // all active sessions, and record audit event.
    final sourceFilename = _basename(trimmedPath);

    await owner.swapDatabaseFile(
      swap: (liveFile) async {
        final staging = File('${liveFile.path}.restore_tmp');
        if (staging.existsSync()) staging.deleteSync();
        final bytes = await candidateFile.readAsBytes();
        await staging.writeAsBytes(bytes, flush: true);
        final stagedSha = (await _computeSha256(staging)).toLowerCase();
        if (stagedSha != verifiedSha) {
          try {
            staging.deleteSync();
          } catch (_) {}
          throw const BackupValidationException(
            'Backup file changed during restore (TOCTOU SHA-256 mismatch). '
            'Restore cancelled before modifying the live database.',
          );
        }
        await _safeRenameReplace(staging, liveFile);
      },
      rollback: (liveFile) async {
        final staging = File('${liveFile.path}.rollback_tmp');
        if (staging.existsSync()) staging.deleteSync();
        final bytes = await safetyFile.readAsBytes();
        await staging.writeAsBytes(bytes, flush: true);
        await _safeRenameReplace(staging, liveFile);
      },
      verifyReopen: (db) async {
        final integrityRows = await db
            .customSelect('PRAGMA integrity_check;')
            .get();
        final ok =
            integrityRows.length == 1 &&
            '${integrityRows.single.data.values.first ?? ''}'
                    .trim()
                    .toLowerCase() ==
                'ok';
        if (!ok) {
          throw StateError('Restored database failed PRAGMA integrity_check.');
        }

        final fkRows = await db.customSelect('PRAGMA foreign_key_check;').get();
        if (fkRows.isNotEmpty) {
          throw StateError(
            'Restored database failed PRAGMA foreign_key_check (${fkRows.length} violation(s)).',
          );
        }

        final versionRow = await db
            .customSelect('PRAGMA user_version;')
            .getSingle();
        final restoredVersion = versionRow.data.values.first as int? ?? 0;
        final existingViewRows = await db
            .customSelect("SELECT name FROM sqlite_master WHERE type='view'")
            .get();
        final existingViews = {
          for (final r in existingViewRows) r.read<String>('name'),
        };
        for (final view in kReconciliationViews) {
          if (view == 'negative_stock_reconciliation' && restoredVersion < 13) {
            continue;
          }
          if (!existingViews.contains(view)) {
            throw StateError(
              'Restored database is missing required reconciliation view: $view.',
            );
          }
          final cnt = (await db
                  .customSelect('SELECT count(*) AS n FROM "$view"')
                  .getSingle())
              .read<int>('n');
          if (cnt != 0) {
            throw StateError(
              'Restored database has $cnt mismatch row(s) in $view.',
            );
          }
        }
      },
    );

    // Revoke all active sessions after DB swap and notify host to lock UI.
    await owner.use((db) async {
      await db.customStatement(
        'UPDATE auth_sessions SET revoked = 1 WHERE revoked = 0',
      );
    });
    onSessionsRevoked?.call();

    // Record immutable audit event stamped with the active Owner user_id.
    await owner.use(
      (db) => _recordAuditEvent(
        db,
        actorId: actorId,
        action: 'backup_restored',
        reason:
            'Restored from $sourceFilename (safety snapshot: $safetyFilename)',
        nowUtc: nowUtc,
      ),
    );

    final postReport = await verifyLiveDatabase(actorId: actorId);

    return RestoreOutcomeSummary(
      sourceFilename: sourceFilename,
      sourcePath: candidateFile.path,
      safetySnapshotPath: safetyFile.path,
      safetySnapshotFilename: safetyFilename,
      postRestoreReport: postReport,
      restoredAtUtc: nowUtc.toIso8601String(),
    );
  }
}
