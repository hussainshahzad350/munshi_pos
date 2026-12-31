import 'package:drift/drift.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';

/// All canonical SQLite reconciliation views audited by Core Daily Reports.
const List<String> kReconciliationViews = [
  'stock_reconciliation',
  'sale_reconciliation',
  'receipt_reconciliation',
  'return_reconciliation',
  'refund_reconciliation',
  'collection_reconciliation',
  'close_reconciliation',
  'operation_reconciliation',
  'exchange_reconciliation',
  'collection_correction_reconciliation',
  'waiver_reconciliation',
  'auth_reconciliation',
  'shop_setup_reconciliation',
  'account_setup_reconciliation',
  'catalogue_reconciliation',
  'saved_price_reconciliation',
  'negative_stock_reconciliation',
];

class RecordedEarningsReport {
  final int netSalesPaisa;
  final int netCogsPaisa;
  final int stockLossPaisa;
  final int paidExpensePaisa;
  final int cashVariancePaisa;
  final int waiverLossPaisa;
  final int deficitSettlementAdjustmentPaisa;

  const RecordedEarningsReport({
    required this.netSalesPaisa,
    required this.netCogsPaisa,
    required this.stockLossPaisa,
    required this.paidExpensePaisa,
    required this.cashVariancePaisa,
    required this.waiverLossPaisa,
    this.deficitSettlementAdjustmentPaisa = 0,
  });

  int get grossProfitPaisa => netSalesPaisa - netCogsPaisa;

  int get netOperatingPaisa =>
      grossProfitPaisa -
      stockLossPaisa -
      paidExpensePaisa +
      cashVariancePaisa -
      waiverLossPaisa -
      deficitSettlementAdjustmentPaisa;
}

class DailyActivityReport {
  final String date;
  final int salesCount;
  final int salesTotalPaisa;
  final int returnsCount;
  final int returnsCreditPaisa;
  final int collectionsCount;
  final int collectionsAppliedPaisa;
  final int expensesCount;
  final int expensesTotalPaisa;
  final int supplierPaymentsPaisa;
  final int ownerWithdrawalsPaisa;
  final int closedShiftsCount;

  const DailyActivityReport({
    required this.date,
    required this.salesCount,
    required this.salesTotalPaisa,
    required this.returnsCount,
    required this.returnsCreditPaisa,
    required this.collectionsCount,
    required this.collectionsAppliedPaisa,
    required this.expensesCount,
    required this.expensesTotalPaisa,
    required this.supplierPaymentsPaisa,
    required this.ownerWithdrawalsPaisa,
    required this.closedShiftsCount,
  });
}

class AccountBalanceRow {
  final String accountId;
  final String name;
  final String kind;
  final int balancePaisa;

  const AccountBalanceRow({
    required this.accountId,
    required this.name,
    required this.kind,
    required this.balancePaisa,
  });
}

class PartyBalanceRow {
  final String partyId;
  final String name;
  final String kind;
  final int balancePaisa;
  final int openRefundPaisa;

  const PartyBalanceRow({
    required this.partyId,
    required this.name,
    required this.kind,
    required this.balancePaisa,
    required this.openRefundPaisa,
  });
}

class StockDeficitRow {
  final String productId;
  final String productName;
  final int openDeficitBase;

  const StockDeficitRow({
    required this.productId,
    required this.productName,
    required this.openDeficitBase,
  });
}

class ReconciliationCheckRow {
  final String viewName;
  final int mismatchRows;

  const ReconciliationCheckRow({
    required this.viewName,
    required this.mismatchRows,
  });

  bool get ok => mismatchRows == 0;
}

class AuditLogRow {
  final String id;
  final String documentId;
  final String date;
  final String actorId;
  final String action;
  final String reason;

  const AuditLogRow({
    required this.id,
    required this.documentId,
    required this.date,
    required this.actorId,
    required this.action,
    required this.reason,
  });
}

class DailyReportsSnapshot {
  final RecordedEarningsReport earnings;
  final DailyActivityReport daily;
  final List<AccountBalanceRow> accounts;
  final List<PartyBalanceRow> parties;
  final int totalStockValuePaisa;
  final int totalStockRows;
  final List<StockDeficitRow> openDeficits;
  final List<ReconciliationCheckRow> reconciliation;
  final List<AuditLogRow> auditLog;

  const DailyReportsSnapshot({
    required this.earnings,
    required this.daily,
    required this.accounts,
    required this.parties,
    required this.totalStockValuePaisa,
    required this.totalStockRows,
    required this.openDeficits,
    required this.reconciliation,
    required this.auditLog,
  });

  int get totalMismatches =>
      reconciliation.fold<int>(0, (sum, r) => sum + r.mismatchRows);
}

/// Read-only repository boundary for Core Daily Reports & Statements (S80–S87).
abstract interface class ReportsRepository {
  Future<DailyReportsSnapshot> loadReport({
    required String actorId,
    required String date,
  });
}

/// Strictly read-only SQLite adapter reading from canonical reconciliation and
/// reporting views (`recorded_earnings`, `expected_money`, `party_balances`,
/// `refund_balances`, `open_stock_deficits`, and all `*_reconciliation` views).
class SqliteReportsRepository implements ReportsRepository {
  final ApplicationDatabase owner;

  SqliteReportsRepository(this.owner);

  Future<void> _verifyActor(MunshiDatabase db, String actorId) async {
    if (actorId.trim().isEmpty) throw AuthenticationFailure();
    final total = (await db
            .customSelect('SELECT count(*) n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) throw AuthenticationFailure();
    final rows = await db
        .customSelect(
          'SELECT active FROM auth_users WHERE id=?',
          variables: [Variable<String>(actorId)],
        )
        .get();
    if (rows.length != 1 || rows.single.read<int>('active') != 1) {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<DailyReportsSnapshot> loadReport({
    required String actorId,
    required String date,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final dVar = [Variable<String>(date)];

    final hasSettlements = await db
        .customSelect(
          "SELECT 1 FROM sqlite_master WHERE type='table' AND name='stock_deficit_settlements'",
        )
        .getSingleOrNull();
    var deficitSettlementAdjPaisa = 0;
    if (hasSettlements != null) {
      final sRow = await db
          .customSelect(
            'SELECT coalesce(sum(settlement_adjustment_paisa), 0) AS adj '
            'FROM stock_deficit_settlements',
          )
          .getSingle();
      deficitSettlementAdjPaisa = sRow.read<int>('adj');
    }

    final eRow = await db
        .customSelect(
          'SELECT net_sales_paisa, net_cogs_paisa, stock_loss_paisa, '
          'paid_expense_paisa, cash_variance_paisa, waiver_loss_paisa '
          'FROM recorded_earnings',
        )
        .getSingle();
    final earnings = RecordedEarningsReport(
      netSalesPaisa: eRow.read<int>('net_sales_paisa'),
      netCogsPaisa: eRow.read<int>('net_cogs_paisa'),
      stockLossPaisa: eRow.read<int>('stock_loss_paisa'),
      paidExpensePaisa: eRow.read<int>('paid_expense_paisa'),
      cashVariancePaisa: eRow.read<int>('cash_variance_paisa'),
      waiverLossPaisa: eRow.read<int>('waiver_loss_paisa'),
      deficitSettlementAdjustmentPaisa: deficitSettlementAdjPaisa,
    );

    final salesRow = await db
        .customSelect(
          'SELECT count(*) c, coalesce(sum(s.total_paisa), 0) t '
          'FROM sales s JOIN documents d ON d.id=s.document_id '
          'WHERE d.effective_at=?',
          variables: dVar,
        )
        .getSingle();
    final returnsRow = await db
        .customSelect(
          'SELECT count(*) c, coalesce(sum(r.credit_paisa), 0) t '
          'FROM sale_returns r JOIN documents d ON d.id=r.document_id '
          'WHERE d.effective_at=?',
          variables: dVar,
        )
        .getSingle();
    final colRow = await db
        .customSelect(
          'SELECT count(*) c, coalesce(sum(cc.applied_paisa), 0) t '
          'FROM customer_collections cc JOIN documents d ON d.id=cc.document_id '
          'WHERE d.effective_at=?',
          variables: dVar,
        )
        .getSingle();
    final expRow = await db
        .customSelect(
          'SELECT count(*) c, coalesce(sum(pe.amount_paisa), 0) t '
          'FROM paid_expenses pe JOIN documents d ON d.id=pe.document_id '
          'WHERE d.effective_at=?',
          variables: dVar,
        )
        .getSingle();
    final supPayRow = await db
        .customSelect(
          "SELECT coalesce(sum(mo.amount_paisa), 0) t "
          "FROM money_operations mo JOIN documents d ON d.id=mo.document_id "
          "WHERE mo.kind='supplier_payment' AND d.effective_at=?",
          variables: dVar,
        )
        .getSingle();
    final wdRow = await db
        .customSelect(
          "SELECT coalesce(sum(mo.amount_paisa), 0) t "
          "FROM money_operations mo JOIN documents d ON d.id=mo.document_id "
          "WHERE mo.kind='owner_withdrawal' AND d.effective_at=?",
          variables: dVar,
        )
        .getSingle();
    final closeRow = await db
        .customSelect(
          'SELECT count(*) c FROM shift_closes sc '
          'JOIN documents d ON d.id=sc.document_id WHERE d.effective_at=?',
          variables: dVar,
        )
        .getSingle();

    final daily = DailyActivityReport(
      date: date,
      salesCount: salesRow.read<int>('c'),
      salesTotalPaisa: salesRow.read<int>('t'),
      returnsCount: returnsRow.read<int>('c'),
      returnsCreditPaisa: returnsRow.read<int>('t'),
      collectionsCount: colRow.read<int>('c'),
      collectionsAppliedPaisa: colRow.read<int>('t'),
      expensesCount: expRow.read<int>('c'),
      expensesTotalPaisa: expRow.read<int>('t'),
      supplierPaymentsPaisa: supPayRow.read<int>('t'),
      ownerWithdrawalsPaisa: wdRow.read<int>('t'),
      closedShiftsCount: closeRow.read<int>('c'),
    );

    final acctRows = await db
        .customSelect(
          'SELECT m.id, m.name, m.kind, coalesce(e.balance_paisa, 0) AS balance_paisa '
          'FROM money_accounts m '
          'LEFT JOIN expected_money e ON e.account_id=m.id '
          'ORDER BY m.kind, m.name, m.id',
        )
        .get();
    final accounts = [
      for (final r in acctRows)
        AccountBalanceRow(
          accountId: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: r.read<String>('kind'),
          balancePaisa: r.read<int>('balance_paisa'),
        ),
    ];

    final partyRows = await db
        .customSelect(
          'SELECT p.id, p.name, p.kind, coalesce(b.balance_paisa, 0) AS balance_paisa, '
          'coalesce((SELECT sum(rb.remaining_paisa) FROM refund_balances rb '
          'WHERE rb.customer_id=p.id AND rb.remaining_paisa > 0), 0) AS open_refund_paisa '
          'FROM parties p '
          'LEFT JOIN party_balances b ON b.party_id=p.id '
          'ORDER BY p.kind, balance_paisa DESC, p.name ASC',
        )
        .get();
    final parties = [
      for (final r in partyRows)
        PartyBalanceRow(
          partyId: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: r.read<String>('kind'),
          balancePaisa: r.read<int>('balance_paisa'),
          openRefundPaisa: r.read<int>('open_refund_paisa'),
        ),
    ];

    final stockSummary = await db
        .customSelect(
          'SELECT count(*) c, coalesce(sum(value_paisa), 0) v FROM stock_balances',
        )
        .getSingle();

    final existingViewRows = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type='view'")
        .get();
    final existingViews = {
      for (final r in existingViewRows) r.read<String>('name'),
    };

    final openDeficits = <StockDeficitRow>[];
    if (existingViews.contains('open_stock_deficits')) {
      final deficitRows = await db
          .customSelect(
            'SELECT o.product_id, coalesce(p.name, o.product_id) AS product_name, '
            'o.remaining_quantity_base '
            'FROM open_stock_deficits o '
            'LEFT JOIN products p ON p.id=o.product_id '
            'ORDER BY o.remaining_quantity_base DESC, o.product_id ASC',
          )
          .get();
      for (final r in deficitRows) {
        openDeficits.add(
          StockDeficitRow(
            productId: r.read<String>('product_id'),
            productName: r.read<String>('product_name'),
            openDeficitBase: r.read<int>('remaining_quantity_base'),
          ),
        );
      }
    }

    final checks = <ReconciliationCheckRow>[];
    for (final view in kReconciliationViews) {
      if (!existingViews.contains(view)) continue;
      final cnt = (await db
              .customSelect('SELECT count(*) n FROM $view')
              .getSingle())
          .read<int>('n');
      checks.add(ReconciliationCheckRow(viewName: view, mismatchRows: cnt));
    }

    final auditRows = await db
        .customSelect(
          'SELECT a.id, a.document_id, d.effective_at, a.actor_id, a.action, a.reason '
          'FROM audit_events a '
          'JOIN documents d ON d.id=a.document_id '
          'ORDER BY d.effective_at DESC, d.entered_at DESC, a.id DESC '
          'LIMIT 40',
        )
        .get();
    final auditLog = [
      for (final r in auditRows)
        AuditLogRow(
          id: r.read<String>('id'),
          documentId: r.read<String>('document_id'),
          date: r.read<String>('effective_at'),
          actorId: r.read<String>('actor_id'),
          action: r.read<String>('action'),
          reason: r.read<String>('reason'),
        ),
    ];

    return DailyReportsSnapshot(
      earnings: earnings,
      daily: daily,
      accounts: accounts,
      parties: parties,
      totalStockValuePaisa: stockSummary.read<int>('v'),
      totalStockRows: stockSummary.read<int>('c'),
      openDeficits: openDeficits,
      reconciliation: checks,
      auditLog: auditLog,
    );
  });
}
