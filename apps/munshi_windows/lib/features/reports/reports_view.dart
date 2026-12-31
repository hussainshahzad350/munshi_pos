import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import '../../strings.dart';
import 'reports_cubit.dart';
import 'reports_repository.dart';

/// Read-only view for Core Daily Reports & Statements (S80–S87).
/// Reads exclusively from existing SQLite reporting and reconciliation views.
class ReportsView extends StatelessWidget {
  final ReportsRepository repository;
  final String actorId;

  const ReportsView({
    super.key,
    required this.repository,
    required this.actorId,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = ReportsCubit(repository, actorId: actorId);
        unawaited(cubit.load());
        return cubit;
      },
      child: const _ReportsBody(),
    );
  }
}

class _ReportsBody extends StatefulWidget {
  const _ReportsBody();

  @override
  State<_ReportsBody> createState() => _ReportsBodyState();
}

class _ReportsBodyState extends State<_ReportsBody> {
  late final _dateController = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 10),
  );

  @override
  void dispose() {
    _dateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BlocBuilder<ReportsCubit, ReportsState>(
      builder: (context, state) {
        final cubit = context.read<ReportsCubit>();
        final snap = state.snapshot;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        S.reportsTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        S.reportsHelp,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: TextField(
                    key: const ValueKey('reports-date-input'),
                    controller: _dateController,
                    enabled: !state.busy,
                    decoration: const InputDecoration(
                      labelText: S.reportsDate,
                      isDense: true,
                    ),
                    onSubmitted: (v) => cubit.load(date: v),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const ValueKey('reports-refresh'),
                  onPressed: state.busy
                      ? null
                      : () => cubit.load(date: _dateController.text),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text(S.reportsLoadAction),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.error != null)
              Container(
                key: const ValueKey('reports-error'),
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  state.error!,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            if (snap != null)
              Container(
                key: const ValueKey('reports-integrity-banner'),
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: snap.totalMismatches == 0
                      ? scheme.primaryContainer
                      : scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  snap.totalMismatches == 0
                      ? '${S.reportsAllViewsOk} (${snap.reconciliation.length} views checked)'
                      : '${S.reportsMismatchAlert}: ${snap.totalMismatches} row(s)',
                  style: TextStyle(
                    color: snap.totalMismatches == 0
                        ? scheme.onPrimaryContainer
                        : scheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('reports-tab-summary'),
                  label: const Text(S.reportsTabSummary),
                  selected: state.tab == ReportsTab.summary,
                  onSelected: (_) => cubit.selectTab(ReportsTab.summary),
                ),
                ChoiceChip(
                  key: const ValueKey('reports-tab-balances'),
                  label: const Text(S.reportsTabBalances),
                  selected: state.tab == ReportsTab.balances,
                  onSelected: (_) => cubit.selectTab(ReportsTab.balances),
                ),
                ChoiceChip(
                  key: const ValueKey('reports-tab-reconciliation'),
                  label: const Text(S.reportsTabReconciliation),
                  selected: state.tab == ReportsTab.reconciliation,
                  onSelected: (_) => cubit.selectTab(ReportsTab.reconciliation),
                ),
                ChoiceChip(
                  key: const ValueKey('reports-tab-audit'),
                  label: const Text(S.reportsTabAudit),
                  selected: state.tab == ReportsTab.audit,
                  onSelected: (_) => cubit.selectTab(ReportsTab.audit),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.busy && snap == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (snap == null)
              const SizedBox.shrink()
            else if (state.tab == ReportsTab.summary)
              _buildSummaryTab(context, snap)
            else if (state.tab == ReportsTab.balances)
              _buildBalancesTab(context, snap)
            else if (state.tab == ReportsTab.reconciliation)
              _buildReconciliationTab(context, snap)
            else
              _buildAuditTab(context, snap),
          ],
        );
      },
    );
  }

  Widget _buildSummaryTab(BuildContext context, DailyReportsSnapshot snap) {
    final e = snap.earnings;
    final d = snap.daily;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReportCard(
          title: '${S.reportsDailyHeading} (${d.date})',
          child: Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _Metric(
                'Sales (${d.salesCount})',
                'Rs ${formatMoney(d.salesTotalPaisa)}',
              ),
              _Metric(
                'Returns (${d.returnsCount})',
                'Rs ${formatMoney(d.returnsCreditPaisa)}',
              ),
              _Metric(
                'Collections (${d.collectionsCount})',
                'Rs ${formatMoney(d.collectionsAppliedPaisa)}',
              ),
              _Metric(
                'Paid expenses (${d.expensesCount})',
                'Rs ${formatMoney(d.expensesTotalPaisa)}',
              ),
              _Metric(
                'Supplier payments',
                'Rs ${formatMoney(d.supplierPaymentsPaisa)}',
              ),
              _Metric(
                'Owner withdrawals',
                'Rs ${formatMoney(d.ownerWithdrawalsPaisa)}',
              ),
              _Metric('Shifts closed', '${d.closedShiftsCount}'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ReportCard(
          title: S.reportsEarningsHeading,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Component')),
                DataColumn(label: Text('Recorded amount'), numeric: true),
              ],
              rows: [
                _earningsRow('Net sales', e.netSalesPaisa),
                _earningsRow('Net cost of goods sold', -e.netCogsPaisa),
                _earningsRow('Gross profit', e.grossProfitPaisa, bold: true),
                _earningsRow('Stock losses', -e.stockLossPaisa),
                _earningsRow('Paid expenses (incl. freight)', -e.paidExpensePaisa),
                _earningsRow('Cash shift variance', e.cashVariancePaisa),
                _earningsRow('Noncash udhaar waivers', -e.waiverLossPaisa),
                _earningsRow(
                  'Net recorded operating earnings',
                  e.netOperatingPaisa,
                  bold: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  DataRow _earningsRow(String label, int paisa, {bool bold = false}) {
    final style = TextStyle(fontWeight: bold ? FontWeight.w700 : null);
    final sign = paisa < 0 ? '-' : '';
    return DataRow(
      cells: [
        DataCell(Text(label, style: style)),
        DataCell(Text('${sign}Rs ${formatMoney(paisa.abs())}', style: style)),
      ],
    );
  }

  Widget _buildBalancesTab(BuildContext context, DailyReportsSnapshot snap) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReportCard(
          title: S.reportsAccountsHeading,
          child: snap.accounts.isEmpty
              ? Text(
                  'No money accounts configured.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Account')),
                      DataColumn(label: Text('Kind')),
                      DataColumn(label: Text('Expected balance'), numeric: true),
                    ],
                    rows: [
                      for (final a in snap.accounts)
                        DataRow(
                          cells: [
                            DataCell(Text(a.name)),
                            DataCell(Text(a.kind)),
                            DataCell(Text('Rs ${formatMoney(a.balancePaisa)}')),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 16),
        _ReportCard(
          title: S.reportsPartiesHeading,
          child: snap.parties.isEmpty
              ? Text(
                  'No customers or suppliers recorded.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Party')),
                      DataColumn(label: Text('Kind')),
                      DataColumn(label: Text('Balance'), numeric: true),
                      DataColumn(label: Text('Open refund'), numeric: true),
                    ],
                    rows: [
                      for (final p in snap.parties)
                        DataRow(
                          cells: [
                            DataCell(Text(p.name)),
                            DataCell(Text(p.kind)),
                            DataCell(
                              Text(
                                '${p.balancePaisa < 0 ? '-' : ''}Rs ${formatMoney(p.balancePaisa.abs())}',
                              ),
                            ),
                            DataCell(
                              Text('Rs ${formatMoney(p.openRefundPaisa)}'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 16),
        _ReportCard(
          title: S.reportsStockHeading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  _Metric(
                    'Total recorded stock value',
                    'Rs ${formatMoney(snap.totalStockValuePaisa)}',
                  ),
                  _Metric('Stock balance rows', '${snap.totalStockRows}'),
                  _Metric(
                    'Open negative-stock deficits (E-02)',
                    '${snap.openDeficits.length}',
                  ),
                ],
              ),
              if (snap.openDeficits.isNotEmpty) ...[
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Product')),
                      DataColumn(
                        label: Text('Open deficit (base)'),
                        numeric: true,
                      ),
                    ],
                    rows: [
                      for (final d in snap.openDeficits)
                        DataRow(
                          cells: [
                            DataCell(Text(d.productName)),
                            DataCell(Text('${d.openDeficitBase}')),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReconciliationTab(
    BuildContext context,
    DailyReportsSnapshot snap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return _ReportCard(
      title: S.reportsReconciliationHeading,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('SQLite view')),
            DataColumn(label: Text('Mismatch rows'), numeric: true),
            DataColumn(label: Text('Status')),
          ],
          rows: [
            for (final r in snap.reconciliation)
              DataRow(
                cells: [
                  DataCell(Text(r.viewName)),
                  DataCell(Text('${r.mismatchRows}')),
                  DataCell(
                    Text(
                      r.ok ? 'OK' : 'MISMATCH',
                      style: TextStyle(
                        color: r.ok ? scheme.primary : scheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuditTab(BuildContext context, DailyReportsSnapshot snap) {
    final scheme = Theme.of(context).colorScheme;
    return _ReportCard(
      title: S.reportsAuditHeading,
      child: snap.auditLog.isEmpty
          ? Text(
              'No audit events recorded yet.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            )
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Date')),
                  DataColumn(label: Text('Actor')),
                  DataColumn(label: Text('Action')),
                  DataColumn(label: Text('Document')),
                  DataColumn(label: Text('Reason')),
                ],
                rows: [
                  for (final a in snap.auditLog)
                    DataRow(
                      cells: [
                        DataCell(Text(a.date)),
                        DataCell(Text(a.actorId)),
                        DataCell(Text(a.action)),
                        DataCell(Text(a.documentId)),
                        DataCell(Text(a.reason)),
                      ],
                    ),
                ],
              ),
            ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _ReportCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outline),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  const _Metric(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
