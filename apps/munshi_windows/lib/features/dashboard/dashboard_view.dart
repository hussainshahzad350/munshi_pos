import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';

import '../../strings.dart';
import 'dashboard_cubit.dart';
import 'dashboard_repository.dart';

/// Read-only Shop Dashboard (S05) landing overview.
class DashboardView extends StatefulWidget {
  final DashboardRepository repository;
  final String actorId;
  final String? initialDate;
  final VoidCallback? onOpenSales;
  final VoidCallback? onOpenCustomers;
  final VoidCallback? onOpenShifts;
  final VoidCallback? onOpenBackup;

  const DashboardView({
    super.key,
    required this.repository,
    required this.actorId,
    this.initialDate,
    this.onOpenSales,
    this.onOpenCustomers,
    this.onOpenShifts,
    this.onOpenBackup,
  });

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  late final DashboardCubit _cubit;

  @override
  void initState() {
    super.initState();
    _cubit = DashboardCubit(
      widget.repository,
      actorId: widget.actorId,
      todayIso: widget.initialDate != null
          ? () => widget.initialDate!
          : null,
    );
    _cubit.load();
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<DashboardCubit, DashboardState>(
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final snap = state.snapshot;

        return Column(
          key: const ValueKey('dashboard-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        S.dashboardTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        S.dashboardHelp,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('dashboard-refresh'),
                  onPressed: state.busy ? null : () => _cubit.load(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text(S.dashboardRefresh),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (state.error != null) ...[
              Text(state.error!, style: TextStyle(color: scheme.error)),
              const SizedBox(height: 12),
            ],

            if (snap == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _KpiCard(
                    cardKey: const ValueKey('dash-sales-card'),
                    label: S.dashboardTodaySales,
                    value: 'Rs ${formatMoney(snap.todaySalesTotalPaisa)}',
                    sublabel: '${snap.todaySalesCount} sale(s) · ${snap.date}',
                    icon: Icons.point_of_sale_outlined,
                  ),
                  _KpiCard(
                    cardKey: const ValueKey('dash-money-card'),
                    label: S.dashboardDrawerStatus,
                    value: 'Rs ${formatMoney(snap.totalCashAndBankPaisa)}',
                    sublabel: snap.openShiftsCount > 0
                        ? '${snap.openShiftsCount} open shift(s)'
                        : 'No open shift',
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                  _KpiCard(
                    cardKey: const ValueKey('dash-udhaar-card'),
                    label: S.dashboardOpenUdhaar,
                    value: 'Rs ${formatMoney(snap.openUdhaarTotalPaisa)}',
                    sublabel: '${snap.udhaarCustomerCount} customer(s)',
                    icon: Icons.people_outline,
                  ),
                  _KpiCard(
                    cardKey: const ValueKey('dash-stock-card'),
                    label: S.dashboardLowStock,
                    value: '${snap.lowStockCount}',
                    sublabel: snap.stockReconciliationMismatches == 0
                        ? 'Reconciliation OK (0)'
                        : '${snap.stockReconciliationMismatches} mismatch(es)',
                    icon: Icons.inventory_2_outlined,
                    alert:
                        snap.lowStockCount > 0 ||
                        snap.stockReconciliationMismatches > 0,
                  ),
                  _KpiCard(
                    cardKey: const ValueKey('dash-backup-card'),
                    label: S.dashboardLastBackup,
                    value: snap.lastBackupAtUtc == null
                        ? 'None yet'
                        : snap.lastBackupAtUtc!.substring(0, 10),
                    sublabel: snap.lastBackupAtUtc ?? 'Create a backup (F9)',
                    icon: Icons.health_and_safety_outlined,
                    alert: snap.lastBackupAtUtc == null,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (widget.onOpenSales != null)
                    FilledButton.icon(
                      key: const ValueKey('dash-quick-sales'),
                      onPressed: widget.onOpenSales,
                      icon: const Icon(Icons.point_of_sale, size: 18),
                      label: const Text('New sale (F2)'),
                    ),
                  if (widget.onOpenCustomers != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenCustomers,
                      icon: const Icon(Icons.people_outline, size: 18),
                      label: const Text('Udhaar (F4)'),
                    ),
                  if (widget.onOpenShifts != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenShifts,
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Shifts (F7)'),
                    ),
                  if (widget.onOpenBackup != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenBackup,
                      icon: const Icon(Icons.backup_outlined, size: 18),
                      label: const Text('Backup (F9)'),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _KpiCard extends StatelessWidget {
  final Key cardKey;
  final String label;
  final String value;
  final String sublabel;
  final IconData icon;
  final bool alert;

  const _KpiCard({
    required this.cardKey,
    required this.label,
    required this.value,
    required this.sublabel,
    required this.icon,
    this.alert = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = alert ? scheme.error : scheme.primary;
    return Container(
      key: cardKey,
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: alert ? scheme.error.withValues(alpha: 0.5) : scheme.outline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: alert ? scheme.error : scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sublabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
