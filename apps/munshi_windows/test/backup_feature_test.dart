import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/backup/backup_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/backup_inspection.dart';
import 'package:pos_data/shop_setup.dart';

import 'access_widget_test.dart' show UiRepository;

Future<List<String>> _loadMigrations() async => [
  for (final name in migrationNames)
    await File('assets/sql/$name').readAsString(),
];

Future<ApplicationDatabase> _openOwner(Directory home) async {
  final owner = ApplicationDatabase(
    home,
    await _loadMigrations(),
    restoreAuthority: (_) async => throw StateError('denied'),
  );
  await owner.start();
  return owner;
}

Future<void> _seedUser(
  ApplicationDatabase owner, {
  required String id,
  required String name,
  String role = 'admin',
  int active = 1,
}) async {
  await owner.use(
    (db) => db.customStatement(
      "INSERT INTO auth_users "
      "(id, username, display_name, role, active, credential_revision, algorithm, salt, verifier) "
      "VALUES (?, ?, ?, ?, ?, 1, 'argon2id-v19-m19456-t2-p1-l32', ?, ?)",
      [id, id, name, role, active, '0' * 32, 'a' * 64],
    ),
  );
}

Future<void> _seedProduct(
  ApplicationDatabase owner, {
  required String id,
  required String name,
}) async {
  await owner.use(
    (db) => db.customStatement(
      "INSERT INTO products (id, name, base_unit) VALUES (?, ?, 'g')",
      [id, name],
    ),
  );
}

class _FakeBackupRepository implements BackupRepository {
  final List<String> calls = [];
  IntegrityReport? nextLiveReport;

  @override
  Future<BackupOverview> loadOverview({required String actorId}) async {
    calls.add('loadOverview:$actorId');
    return const BackupOverview(
      defaultBackupDirectory: r'C:\MunshiBackups',
      lastBackup: null,
      recentAuditEntries: [
        BackupAuditEntry(
          id: 'aud-1',
          documentId: 'doc-1',
          timestampUtc: '2026-12-31T08:00:00.000Z',
          actorId: 'owner-1',
          action: 'backup_created',
          reason: 'Backup created: munshi_backup_2026-12-31_080000.db',
        ),
      ],
      schemaVersion: 12,
    );
  }

  @override
  Future<BackupManifestRecord> createBackup({
    required String destinationDirectory,
    required String actorId,
  }) async {
    calls.add('createBackup:$destinationDirectory:$actorId');
    return BackupManifestRecord(
      filename: 'munshi_backup_2026-12-31_090000.db',
      filePath: '$destinationDirectory/munshi_backup_2026-12-31_090000.db',
      sidecarPath:
          '$destinationDirectory/munshi_backup_2026-12-31_090000.db.sha256.json',
      sha256Hex: 'a' * 64,
      bytes: 4096,
      createdAtUtc: '2026-12-31T09:00:00.000Z',
      schemaVersion: 12,
      actorId: actorId,
    );
  }

  @override
  Future<IntegrityReport> verifyLiveDatabase({required String actorId}) async {
    calls.add('verifyLiveDatabase:$actorId');
    return nextLiveReport ??
        const IntegrityReport(
          targetLabel: 'Live database (shop.sqlite)',
          checkedAtUtc: '2026-12-31T09:00:00.000Z',
          schemaVersion: 12,
          maxSupportedSchemaVersion: 12,
          schemaCompatible: true,
          integrityOk: true,
          integrityErrors: [],
          foreignKeysOk: true,
          foreignKeyErrors: [],
          reconciliationMismatches: {'stock_reconciliation': 0},
          checkedViews: ['stock_reconciliation'],
        );
  }

  @override
  Future<IntegrityReport> verifyBackupFile({
    required String filePath,
    required String actorId,
  }) async {
    calls.add('verifyBackupFile:$filePath:$actorId');
    return IntegrityReport(
      targetLabel: filePath,
      checkedAtUtc: '2026-12-31T09:00:00.000Z',
      schemaVersion: 12,
      maxSupportedSchemaVersion: 12,
      schemaCompatible: true,
      integrityOk: true,
      integrityErrors: const [],
      foreignKeysOk: true,
      foreignKeyErrors: const [],
      checksumStatus: ChecksumStatus.valid,
      expectedSha256: 'a' * 64,
      actualSha256: 'a' * 64,
      reconciliationMismatches: const {'stock_reconciliation': 0},
      checkedViews: const ['stock_reconciliation'],
    );
  }

  @override
  Future<RestoreOutcomeSummary> restoreFromBackup({
    required String backupFilePath,
    required String actorId,
    String? adminPin,
  }) async {
    calls.add('restoreFromBackup:$backupFilePath:$actorId');
    return RestoreOutcomeSummary(
      sourceFilename: 'munshi_backup_2026-12-31_090000.db',
      sourcePath: backupFilePath,
      safetySnapshotPath: 'pre_restore/pre_restore_2026-12-31_090500.db',
      safetySnapshotFilename: 'pre_restore_2026-12-31_090500.db',
      postRestoreReport: await verifyLiveDatabase(actorId: actorId),
      restoredAtUtc: '2026-12-31T09:05:00.000Z',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'creates consistent hot snapshot, valid SHA-256 sidecar, and audit event',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_backup_t15_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      final owner = await _openOwner(home);
      try {
        await _seedUser(owner, id: 'owner-user-1', name: 'Owner');
        await _seedProduct(owner, id: 'p-1', name: 'Basmati Rice');
        final fixedNow = DateTime.utc(2026, 12, 31, 9, 15, 30);
        final repo = SqliteBackupRepository(
          owner,
          clock: () => fixedNow,
          overrideDefaultBackupDir: dest,
        );

        final manifest = await repo.createBackup(
          destinationDirectory: dest.path,
          actorId: 'owner-user-1',
        );

        expect(manifest.filename, 'munshi_backup_2026-12-31_091530.db');
        expect(File(manifest.filePath).existsSync(), isTrue);
        expect(File('${manifest.filePath}.tmp').existsSync(), isFalse);
        expect(File(manifest.sidecarPath).existsSync(), isTrue);

        final sidecarJson =
            jsonDecode(await File(manifest.sidecarPath).readAsString())
                as Map<String, Object?>;
        final actualSha = (await sha256
                .bind(File(manifest.filePath).openRead())
                .first)
            .toString();

        expect(sidecarJson['filename'], manifest.filename);
        expect(sidecarJson['sha256'], actualSha);
        expect(sidecarJson['bytes'], File(manifest.filePath).lengthSync());
        expect(sidecarJson['created_at'], fixedNow.toIso8601String());
        expect(sidecarJson['schema_version'], owner.schema.version);
        expect(sidecarJson['actor_id'], 'owner-user-1');

        final auditRows = await owner.use(
          (db) => db
              .customSelect(
                "SELECT actor_id, action, reason FROM audit_events WHERE action = 'backup_created'",
              )
              .get(),
        );
        expect(auditRows, hasLength(1));
        expect(auditRows.single.read<String>('actor_id'), 'owner-user-1');
        expect(
          auditRows.single.read<String>('reason'),
          contains(manifest.filename),
        );

        final verifyReport = await repo.verifyBackupFile(
          filePath: manifest.filePath,
          actorId: 'owner-user-1',
        );
        expect(verifyReport.passed, isTrue);
        expect(verifyReport.checksumStatus, ChecksumStatus.valid);
        expect(verifyReport.totalReconciliationMismatches, 0);
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'rejects tampered backup (SHA-256 mismatch) and missing sidecar manifest',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_tamper_t15_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      final owner = await _openOwner(home);
      try {
        await _seedUser(owner, id: 'owner-user-1', name: 'Owner');
        await _seedProduct(owner, id: 'p-1', name: 'Original Flour');
        final repo = SqliteBackupRepository(
          owner,
          overrideDefaultBackupDir: dest,
        );

        final manifest = await repo.createBackup(
          destinationDirectory: dest.path,
          actorId: 'owner-user-1',
        );

        // Tamper the manifest expected SHA-256 to simulate a tampered backup.
        final sidecarFile = File(manifest.sidecarPath);
        final json =
            jsonDecode(await sidecarFile.readAsString())
                as Map<String, Object?>;
        json['sha256'] = '0' * 64;
        await sidecarFile.writeAsString(jsonEncode(json));

        final tamperedReport = await repo.verifyBackupFile(
          filePath: manifest.filePath,
          actorId: 'owner-user-1',
        );
        expect(tamperedReport.passed, isFalse);
        expect(tamperedReport.checksumStatus, ChecksumStatus.mismatch);

        await expectLater(
          () => repo.restoreFromBackup(
            backupFilePath: manifest.filePath,
            actorId: 'owner-user-1',
          ),
          throwsA(isA<BackupValidationException>()),
        );

        // Live database product remains intact.
        final count = await owner.use(
          (db) async => (await db
                  .customSelect("SELECT count(*) AS n FROM products")
                  .getSingle())
              .read<int>('n'),
        );
        expect(count, 1);

        // Missing sidecar must fail both verification and restore by default (P0-2).
        sidecarFile.deleteSync();
        final missingSidecarReport = await repo.verifyBackupFile(
          filePath: manifest.filePath,
          actorId: 'owner-user-1',
        );
        expect(missingSidecarReport.passed, isFalse);
        expect(missingSidecarReport.checksumStatus, ChecksumStatus.missing);
        await expectLater(
          () => repo.restoreFromBackup(
            backupFilePath: manifest.filePath,
            actorId: 'owner-user-1',
          ),
          throwsA(isA<BackupValidationException>()),
        );
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'rejects corrupted and newer-schema backup files without touching live DB',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_corrupt_t15_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      dest.createSync(recursive: true);
      final owner = await _openOwner(home);
      try {
        await _seedUser(owner, id: 'owner-user-1', name: 'Owner');
        await _seedProduct(owner, id: 'p-live', name: 'Live Sugar');
        final repo = SqliteBackupRepository(
          owner,
          overrideDefaultBackupDir: dest,
        );

        // Corrupted non-SQLite file.
        final corruptFile = File('${dest.path}/corrupt.db');
        await corruptFile.writeAsString('not a valid sqlite database file');

        await expectLater(
          () => repo.restoreFromBackup(
            backupFilePath: corruptFile.path,
            actorId: 'owner-user-1',
          ),
          throwsA(isA<BackupValidationException>()),
        );

        // Valid v12 snapshot rejected when maxSupportedSchemaVersion < 12.
        final newerFile = File('${dest.path}/newer_schema.db');
        await owner.vacuumIntoSnapshot(newerFile);
        final incompatible = inspectSqliteFile(
          newerFile,
          reconciliationViews: const [],
          maxSupportedSchemaVersion: owner.schema.version - 1,
        );
        expect(incompatible.schemaCompatible, isFalse);
        expect(incompatible.passed, isFalse);

        final report = await repo.verifyBackupFile(
          filePath: corruptFile.path,
          actorId: 'owner-user-1',
        );
        expect(report.passed, isFalse);
        expect(report.integrityOk, isFalse);

        // Verify live database is untouched.
        final products = await owner.use(
          (db) => db.customSelect('SELECT id, name FROM products').get(),
        );
        expect(products, hasLength(1));
        expect(products.single.read<String>('id'), 'p-live');
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'performs full round-trip restore with safety snapshot, audit event, and 0 reconciliation mismatches',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_restore_t15_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      final owner = await _openOwner(home);
      try {
        await _seedUser(owner, id: 'owner-restore-admin', name: 'Owner');
        // Initial state: 1 product.
        await _seedProduct(owner, id: 'p-1', name: 'Wheat Flour');
        var tick = 0;
        var sessionsRevokedCalls = 0;
        final repo = SqliteBackupRepository(
          owner,
          clock: () => DateTime.utc(2026, 12, 31, 10, 0, tick++),
          overrideDefaultBackupDir: dest,
          onSessionsRevoked: () => sessionsRevokedCalls++,
        );

        final snapshot = await repo.createBackup(
          destinationDirectory: dest.path,
          actorId: 'owner-restore-admin',
        );

        // Mutate live DB after backup.
        await _seedProduct(owner, id: 'p-2', name: 'Cooking Oil');
        await _seedProduct(owner, id: 'p-3', name: 'Green Tea');
        final mutatedCount = await owner.use(
          (db) async => (await db
                  .customSelect('SELECT count(*) AS n FROM products')
                  .getSingle())
              .read<int>('n'),
        );
        expect(mutatedCount, 3);

        // Restore earlier snapshot.
        final outcome = await repo.restoreFromBackup(
          backupFilePath: snapshot.filePath,
          actorId: 'owner-restore-admin',
        );
        expect(sessionsRevokedCalls, 1);

        expect(File(outcome.safetySnapshotPath).existsSync(), isTrue);
        expect(outcome.safetySnapshotFilename, startsWith('pre_restore_'));
        expect(outcome.postRestoreReport.passed, isTrue);
        expect(outcome.postRestoreReport.totalReconciliationMismatches, 0);

        // Live DB now reflects the restored state (only p-1).
        final restoredProducts = await owner.use(
          (db) => db
              .customSelect('SELECT id, name FROM products ORDER BY id')
              .get(),
        );
        expect(restoredProducts, hasLength(1));
        expect(restoredProducts.single.read<String>('id'), 'p-1');

        // Audit event records backup_restored stamped with active Owner.
        final restoreAudits = await owner.use(
          (db) => db
              .customSelect(
                "SELECT actor_id, action, reason FROM audit_events WHERE action = 'backup_restored'",
              )
              .get(),
        );
        expect(restoreAudits, hasLength(1));
        expect(
          restoreAudits.single.read<String>('actor_id'),
          'owner-restore-admin',
        );
        expect(
          restoreAudits.single.read<String>('reason'),
          contains(outcome.safetySnapshotFilename),
        );
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  testWidgets(
    'DesktopShell shows Backup & restore nav-backup in Owner Mode and requires confirmation before restore',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'owner-1',
          'Owner',
          'admin',
          shop: ShopProfile('Test Kiryana', '', 'Main', 'cash'),
        );
      final backupRepo = _FakeBackupRepository();
      final access = AccessCubit(repo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, backupRepository: backupRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      expect(kEnableMultiUserUi, isFalse);
      final navBackup = find.byKey(const ValueKey('nav-backup'));
      expect(navBackup, findsOneWidget);

      await tester.tap(navBackup);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('backup-view')), findsOneWidget);
      expect(find.text(S.backupRestoreTitle), findsWidgets);
      expect(find.text(S.backupSafetyChecklistHeading), findsOneWidget);

      // Run standalone live database integrity check.
      await tester.ensureVisible(
        find.byKey(const ValueKey('backup-verify-live-button')),
      );
      await tester.tap(find.byKey(const ValueKey('backup-verify-live-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('backup-live-report')), findsOneWidget);
      expect(find.text('PASS'), findsOneWidget);

      // Enter a restore path and verify confirmation dialog appears and cancels.
      final pathInput = find.byKey(const ValueKey('backup-restore-path-input'));
      await tester.ensureVisible(pathInput);
      await tester.enterText(
        pathInput,
        r'C:\MunshiBackups\munshi_backup_2026-12-31_090000.db',
      );
      await tester.pumpAndSettle();

      final restoreBtn = find.byKey(const ValueKey('backup-restore-button'));
      await tester.ensureVisible(restoreBtn);
      await tester.tap(restoreBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('backup-restore-confirm-dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('backup-restore-cancel')));
      await tester.pumpAndSettle();

      expect(
        backupRepo.calls.where((c) => c.startsWith('restoreFromBackup')),
        isEmpty,
      );
    },
  );

  test(
    'T20 rejects unauthorized actorId, cashier, inactive admin, and bad PIN',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_auth_t20_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      final owner = await _openOwner(home);
      try {
        await _seedUser(owner, id: 'admin-1', name: 'Owner', role: 'admin');
        await _seedUser(
          owner,
          id: 'inactive-1',
          name: 'Old Owner',
          role: 'admin',
          active: 0,
        );
        await _seedUser(
          owner,
          id: 'cashier-1',
          name: 'Cashier',
          role: 'cashier',
        );
        final repo = SqliteBackupRepository(
          owner,
          overrideDefaultBackupDir: dest,
          adminPinVerifier: (actorId, pin) async =>
              actorId == 'admin-1' && pin == '1234',
        );

        for (final badActor in ['', 'ghost-user', 'cashier-1', 'inactive-1']) {
          await expectLater(
            () => repo.createBackup(
              destinationDirectory: dest.path,
              actorId: badActor,
            ),
            throwsA(isA<BackupValidationException>()),
          );
        }

        final manifest = await repo.createBackup(
          destinationDirectory: dest.path,
          actorId: 'admin-1',
        );

        // Wrong PIN rejected.
        await expectLater(
          () => repo.restoreFromBackup(
            backupFilePath: manifest.filePath,
            actorId: 'admin-1',
            adminPin: '9999',
          ),
          throwsA(isA<BackupValidationException>()),
        );
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'T20 rejects tampered manifest metadata (bytes/filename/schema_version) and symlinked backup',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_meta_t20_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      final owner = await _openOwner(home);
      try {
        await _seedUser(owner, id: 'admin-1', name: 'Owner');
        final repo = SqliteBackupRepository(
          owner,
          overrideDefaultBackupDir: dest,
        );
        final manifest = await repo.createBackup(
          destinationDirectory: dest.path,
          actorId: 'admin-1',
        );
        final sidecar = File(manifest.sidecarPath);
        final original = await sidecar.readAsString();

        for (final tamper in <String, Object?>{
          'bytes': 123,
          'filename': 'wrong_name.db',
          'schema_version': 999,
          'actor_id': '',
        }.entries) {
          final json = jsonDecode(original) as Map<String, Object?>;
          json[tamper.key] = tamper.value;
          await sidecar.writeAsString(jsonEncode(json));
          final report = await repo.verifyBackupFile(
            filePath: manifest.filePath,
            actorId: 'admin-1',
          );
          expect(report.passed, isFalse, reason: 'tampered ${tamper.key}');
          expect(report.checksumStatus, ChecksumStatus.mismatch);
        }
        await sidecar.writeAsString(original);

        final link = Link('${dest.path}/linked_backup.db');
        link.createSync(manifest.filePath);
        final linkReport = await repo.verifyBackupFile(
          filePath: link.path,
          actorId: 'admin-1',
        );
        expect(linkReport.passed, isFalse);
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'T20 swapDatabaseFile rolls back cleanly on swap failure and keeps DB open',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_swap_t20_');
      final home = Directory('${root.path}/home');
      final owner = await _openOwner(home);
      try {
        await _seedProduct(owner, id: 'p-safe', name: 'Safe Product');
        await expectLater(
          () => owner.swapDatabaseFile(
            swap: (_) async {
              throw const FileSystemException('Simulated rename lock failure');
            },
            rollback: (_) async {
              // Live file was never deleted.
            },
            lockRetryAttempts: 2,
            lockRetryDelay: const Duration(milliseconds: 5),
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(File('${home.path}/restore_swap.pending').existsSync(), isFalse);
        final rows = await owner.use(
          (db) => db.customSelect('SELECT id FROM products').get(),
        );
        expect(rows.single.read<String>('id'), 'p-safe');
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );

  test(
    'T24 (P1-5) SqliteBackupRepository read endpoints fail closed on empty auth_users, blank, unknown, inactive, and cashier actors',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_bkp_read_t24_');
      final home = Directory('${root.path}/home');
      final dest = Directory('${root.path}/dest');
      dest.createSync(recursive: true);
      final owner = await _openOwner(home);
      try {
        final repo = SqliteBackupRepository(
          owner,
          overrideDefaultBackupDir: dest,
        );
        await expectLater(
          () => repo.loadOverview(actorId: 'admin-1'),
          throwsA(isA<AuthenticationFailure>()),
        );
        await expectLater(
          () => repo.verifyLiveDatabase(actorId: 'admin-1'),
          throwsA(isA<AuthenticationFailure>()),
        );
        await expectLater(
          () => repo.verifyBackupFile(
            filePath: '${dest.path}/x.db',
            actorId: 'admin-1',
          ),
          throwsA(isA<AuthenticationFailure>()),
        );

        await _seedUser(owner, id: 'admin-1', name: 'Owner', role: 'admin');
        await _seedUser(
          owner,
          id: 'inactive-1',
          name: 'Old',
          role: 'admin',
          active: 0,
        );
        await _seedUser(
          owner,
          id: 'cashier-1',
          name: 'Cashier',
          role: 'cashier',
        );

        for (final bad in ['', '  ', 'ghost', 'inactive-1', 'cashier-1']) {
          await expectLater(
            () => repo.loadOverview(actorId: bad),
            throwsA(isA<AuthenticationFailure>()),
          );
          await expectLater(
            () => repo.verifyLiveDatabase(actorId: bad),
            throwsA(isA<AuthenticationFailure>()),
          );
          await expectLater(
            () => repo.verifyBackupFile(
              filePath: '${dest.path}/x.db',
              actorId: bad,
            ),
            throwsA(isA<AuthenticationFailure>()),
          );
        }
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );
}
