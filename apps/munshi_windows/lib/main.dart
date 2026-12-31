import 'dart:io';
import 'package:pos_data/appearance.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pos_data/application_database.dart';
import 'access_cubit.dart';
import 'access_repository.dart';
import 'app.dart';
import 'features/backup/backup_repository.dart';
import 'features/customers/customers_repository.dart';
import 'features/dashboard/dashboard_repository.dart';
import 'features/receiving/receiving_repository.dart';
import 'features/reports/reports_repository.dart';
import 'features/returns/returns_repository.dart';
import 'features/sales/sales_repository.dart';
import 'features/shifts/shifts_repository.dart';
import 'features/stock_adjustments/stock_adjustments_repository.dart';
import 'features/supplier_payments/supplier_payments_repository.dart';
import 'strings.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    Directory home = windowsDataHome(Platform.environment);
    if (arguments.isNotEmpty) {
      // Synthetic development/qualification homes only. Production has no CLI
      // escape hatch for silent data-location replacement.
      if (kReleaseMode ||
          arguments.length != 1 ||
          !arguments.single.startsWith('--data-home=')) {
        throw ArgumentError('Unsupported startup arguments');
      }
      final value = arguments.single.substring('--data-home='.length);
      if (value.isEmpty || !Directory(value).isAbsolute) {
        throw ArgumentError('Absolute development data home required');
      }
      home = Directory(value);
    }
    final owner = ApplicationDatabase(
      home,
      await bundledMigrations(),
      // Ordinary unreviewed restore is denied; the reviewed service owns E-10.
      restoreAuthority: (_) async =>
          throw StateError('Protected restore required'),
    );
    final appearance = AppearanceStore(owner.home),
        choice = await AppearanceStore(owner.home).load();
    runApp(
      MunshiApp(
        access: AccessCubit(SqliteAccessRepository(owner)),
        appearance: appearance,
        initialAppearance: choice,
        salesRepository: SqliteSalesRepository(owner),
        returnsRepository: SqliteReturnsRepository(owner),
        customersRepository: SqliteCustomersRepository(owner),
        receivingRepository: SqliteReceivingRepository(owner),
        supplierPaymentsRepository: SqliteSupplierPaymentsRepository(owner),
        shiftsRepository: SqliteShiftsRepository(owner),
        reportsRepository: SqliteReportsRepository(owner),
        backupRepository: SqliteBackupRepository(owner),
        stockAdjustmentsRepository: SqliteStockAdjustmentsRepository(owner),
        dashboardRepository: SqliteDashboardRepository(owner),
      ),
    );
  } catch (_) {
    // Do not leak paths, credentials, exception payloads or stack traces to UI.
    runApp(
      MaterialApp(
        title: S.app,
        theme: munshiTheme(Brightness.light),
        home: const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(28),
              child: Text(S.unavailableHelp),
            ),
          ),
        ),
      ),
    );
  }
}
