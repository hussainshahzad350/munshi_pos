import 'package:drift/drift.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';

/// Read-only Shop Dashboard (S05) summary snapshot.
class ShopDashboardSnapshot {
  final String date;
  final int todaySalesCount;
  final int todaySalesTotalPaisa;
  final int openShiftsCount;
  final int totalCashAndBankPaisa;
  final int openUdhaarTotalPaisa;
  final int udhaarCustomerCount;
  final int lowStockCount;
  final String? lastBackupAtUtc;
  final int stockReconciliationMismatches;

  const ShopDashboardSnapshot({
    required this.date,
    required this.todaySalesCount,
    required this.todaySalesTotalPaisa,
    required this.openShiftsCount,
    required this.totalCashAndBankPaisa,
    required this.openUdhaarTotalPaisa,
    required this.udhaarCustomerCount,
    required this.lowStockCount,
    required this.lastBackupAtUtc,
    required this.stockReconciliationMismatches,
  });
}

/// Strictly read-only repository contract for the Shop Dashboard (S05).
abstract interface class DashboardRepository {
  Future<ShopDashboardSnapshot> loadSummary({
    required String date,
    required String actorId,
  });
}

class SqliteDashboardRepository implements DashboardRepository {
  final ApplicationDatabase owner;
  final int lowStockThreshold;

  SqliteDashboardRepository(this.owner, {this.lowStockThreshold = 5});

  Future<void> _verifyActor(MunshiDatabase db, String actorId) async {
    final trimmed = actorId.trim();
    if (trimmed.isEmpty) throw AuthenticationFailure();
    final total = (await db
            .customSelect('SELECT count(*) AS n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) throw AuthenticationFailure();
    final rows = await db
        .customSelect(
          'SELECT active FROM auth_users WHERE id=?',
          variables: [Variable<String>(trimmed)],
        )
        .get();
    if (rows.length != 1 || rows.single.read<int>('active') != 1) {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<ShopDashboardSnapshot> loadSummary({
    required String date,
    required String actorId,
  }) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);
        final datePrefix = '$date%';

        final salesRow = await db
            .customSelect(
              'SELECT count(*) AS c, coalesce(sum(s.total_paisa), 0) AS t '
              'FROM sales s '
              'JOIN documents d ON d.id = s.document_id '
              'WHERE d.effective_at LIKE ?',
              variables: [Variable<String>(datePrefix)],
            )
            .getSingle();

        final openShiftsRow = await db
            .customSelect(
              'SELECT count(*) AS c '
              'FROM shifts s '
              'LEFT JOIN shift_closes c ON c.shift_id = s.document_id '
              'WHERE c.shift_id IS NULL',
            )
            .getSingle();

        final moneyRow = await db
            .customSelect(
              'SELECT coalesce(sum(balance_paisa), 0) AS t FROM expected_money',
            )
            .getSingle();

        final udhaarRow = await db
            .customSelect(
              'SELECT count(*) AS c, coalesce(sum(pb.balance_paisa), 0) AS t '
              'FROM party_balances pb '
              'JOIN parties p ON p.id = pb.party_id '
              "WHERE p.kind = 'customer' AND pb.balance_paisa > 0",
            )
            .getSingle();

        final lowStockRow = await db
            .customSelect(
              'SELECT count(*) AS c FROM stock_balances '
              "WHERE bucket = 'saleable' AND quantity_base <= ?",
              variables: [Variable<int>(lowStockThreshold)],
            )
            .getSingle();

        final lastBackupRow = await db
            .customSelect(
              'SELECT d.effective_at '
              'FROM audit_events a '
              'JOIN documents d ON d.id = a.document_id '
              "WHERE a.action = 'backup_created' "
              'ORDER BY d.effective_at DESC, d.entered_at DESC '
              'LIMIT 1',
            )
            .getSingleOrNull();

        final viewExists = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='view' AND name='stock_reconciliation'",
            )
            .getSingleOrNull();
        var stockMismatches = 0;
        if (viewExists != null) {
          stockMismatches = (await db
                  .customSelect('SELECT count(*) AS n FROM stock_reconciliation')
                  .getSingle())
              .read<int>('n');
        }

        return ShopDashboardSnapshot(
          date: date,
          todaySalesCount: salesRow.read<int>('c'),
          todaySalesTotalPaisa: salesRow.read<int>('t'),
          openShiftsCount: openShiftsRow.read<int>('c'),
          totalCashAndBankPaisa: moneyRow.read<int>('t'),
          openUdhaarTotalPaisa: udhaarRow.read<int>('t'),
          udhaarCustomerCount: udhaarRow.read<int>('c'),
          lowStockCount: lowStockRow.read<int>('c'),
          lastBackupAtUtc: lastBackupRow?.read<String>('effective_at'),
          stockReconciliationMismatches: stockMismatches,
        );
      });
}
