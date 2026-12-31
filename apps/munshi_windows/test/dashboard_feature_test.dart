import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/backup/backup_repository.dart';
import 'package:munshi_pos/features/dashboard/dashboard_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/shop_setup.dart';

import 'access_widget_test.dart' show UiRepository;

Future<List<String>> _loadMigrations() async => [
  for (final name in migrationNames)
    await File('assets/sql/$name').readAsString(),
];

class _FakeDashboardRepository implements DashboardRepository {
  @override
  Future<ShopDashboardSnapshot> loadSummary({
    required String date,
    required String actorId,
  }) async => ShopDashboardSnapshot(
    date: date,
    todaySalesCount: 4,
    todaySalesTotalPaisa: 245000,
    openShiftsCount: 1,
    totalCashAndBankPaisa: 510000,
    openUdhaarTotalPaisa: 85000,
    udhaarCustomerCount: 2,
    lowStockCount: 3,
    lastBackupAtUtc: '2026-12-31T08:30:00.000Z',
    stockReconciliationMismatches: 0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'DashboardView renders as workspace landing screen with KPI cards',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final accessRepo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'owner-1',
          'Owner',
          'admin',
          shop: ShopProfile('Munshi Kiryana', '', 'Main', 'cash'),
        );
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(
          access: access,
          dashboardRepository: _FakeDashboardRepository(),
        ),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('dashboard-view')), findsOneWidget);
      expect(find.text(S.dashboardTitle), findsOneWidget);
      expect(find.text('Rs 2,450'), findsOneWidget);
      expect(find.text('Rs 5,100'), findsOneWidget);
      expect(find.text('Rs 850'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('2026-12-31'), findsOneWidget);
    },
  );

  test(
    'SqliteDashboardRepository summarizes live database metrics and last backup timestamp',
    () async {
      final root = await Directory.systemTemp.createTemp('munshi_dash_t19_');
      final dest = Directory('${root.path}/backups');
      final owner = ApplicationDatabase(
        Directory('${root.path}/home'),
        await _loadMigrations(),
        restoreAuthority: (_) async => throw StateError('denied'),
      );
      await owner.start();
      try {
        final dashRepo = SqliteDashboardRepository(owner);

        // T24 (P1-5): Fails closed when auth_users is empty.
        await expectLater(
          () => dashRepo.loadSummary(date: '2026-12-31', actorId: 'owner-1'),
          throwsA(isA<AuthenticationFailure>()),
        );

        await owner.use(
          (db) => db.customStatement(
            "INSERT INTO auth_users "
            "(id, username, display_name, role, active, credential_revision, algorithm, salt, verifier) "
            "VALUES ('owner-1', 'owner-1', 'Owner', 'admin', 1, 1, 'argon2id-v19-m19456-t2-p1-l32', ?, ?)",
            ['0' * 32, 'a' * 64],
          ),
        );
        await owner.use(
          (db) => db.customStatement(
            "INSERT INTO auth_users "
            "(id, username, display_name, role, active, credential_revision, algorithm, salt, verifier) "
            "VALUES ('inactive-1', 'inactive-1', 'Old', 'admin', 0, 1, 'argon2id-v19-m19456-t2-p1-l32', ?, ?)",
            ['0' * 32, 'b' * 64],
          ),
        );

        for (final bad in ['', '  ', 'ghost', 'inactive-1']) {
          await expectLater(
            () => dashRepo.loadSummary(date: '2026-12-31', actorId: bad),
            throwsA(isA<AuthenticationFailure>()),
          );
        }

        final backupRepo = SqliteBackupRepository(
          owner,
          clock: () => DateTime.utc(2026, 12, 31, 9, 45, 0),
          overrideDefaultBackupDir: dest,
        );
        await backupRepo.createBackup(
          destinationDirectory: dest.path,
          actorId: 'owner-1',
        );

        final snap = await dashRepo.loadSummary(
          date: '2026-12-31',
          actorId: 'owner-1',
        );

        expect(snap.todaySalesCount, 0);
        expect(snap.openShiftsCount, 0);
        expect(snap.openUdhaarTotalPaisa, 0);
        expect(snap.lowStockCount, 0);
        expect(snap.stockReconciliationMismatches, 0);
        expect(snap.lastBackupAtUtc, '2026-12-31T09:45:00.000Z');
      } finally {
        await owner.dispose();
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
    },
  );
}
