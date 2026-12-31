import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_devices/pos_devices.dart';
import '../../strings.dart';
import '../printing/print_preview_dialog.dart';
import 'customers_cubit.dart';
import 'customers_repository.dart';

/// Feature-scoped Customers & Udhaar Ledger view (S50–S53).
class CustomersView extends StatefulWidget {
  final CustomersRepository repository;
  final String actorId;
  final bool canWaive;
  final String? initialDate;

  const CustomersView({
    super.key,
    required this.repository,
    required this.actorId,
    this.canWaive = true,
    this.initialDate,
  });

  @override
  State<CustomersView> createState() => _CustomersViewState();
}

class _CustomersViewState extends State<CustomersView> {
  late final CustomersCubit _cubit;
  final _searchController = TextEditingController();
  final _tenderController = TextEditingController();
  final _changeController = TextEditingController();
  final _referenceController = TextEditingController();
  final _waiverAmountController = TextEditingController();
  final _waiverReasonController = TextEditingController();
  late final TextEditingController _dateController;

  @override
  void initState() {
    super.initState();
    final date =
        widget.initialDate ?? DateTime.now().toIso8601String().substring(0, 10);
    _dateController = TextEditingController(text: date);
    _cubit = CustomersCubit(widget.repository, actorId: widget.actorId)..load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _tenderController.dispose();
    _changeController.dispose();
    _referenceController.dispose();
    _waiverAmountController.dispose();
    _waiverReasonController.dispose();
    _dateController.dispose();
    _cubit.close();
    super.dispose();
  }

  String _message(String key) => switch (key) {
    'customersLoadFailed' => S.customersLoadFailed,
    'customersCollectionInvalid' => S.customersCollectionInvalid,
    'customersCollectionSaved' => S.customersCollectionSaved,
    'customersCollectionFailed' => S.customersCollectionFailed,
    'customersWaiverInvalid' => S.customersWaiverInvalid,
    'customersWaiverSaved' => S.customersWaiverSaved,
    'customersWaiverFailed' => S.customersWaiverFailed,
    _ => S.customersLoadFailed,
  };

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<CustomersCubit, CustomersState>(
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final selected = state.selectedCustomer;
        final account = state.selectedAccount;
        final isCash = account?.kind == 'cash';

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        S.customersTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      const Text(S.customersHelp),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: state.busy ? null : () => _cubit.load(),
                  child: const Text(S.refresh),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _message(state.error!),
                  style: TextStyle(color: scheme.error),
                ),
              ),
            if (state.notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _message(state.notice!),
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (state.lastCollection != null)
              _buildBanner(
                context,
                key: const ValueKey('customers-collection-banner'),
                title:
                    '${S.customersCollectionDoc}: ${state.lastCollection!.documentId}',
                subtitle:
                    'Retained Rs ${formatMoney(state.lastCollection!.retainedPaisa)} · '
                    'Applied to dues Rs ${formatMoney(state.lastCollection!.appliedPaisa)} · '
                    'Refund created Rs ${formatMoney(state.lastCollection!.refundCreatedPaisa)} · '
                    'Dues after Rs ${formatMoney(state.lastCollection!.duesAfterPaisa)}',
              ),
            if (state.lastWaiver != null)
              _buildBanner(
                context,
                key: const ValueKey('customers-waiver-banner'),
                title:
                    '${S.customersWaiverDoc}: ${state.lastWaiver!.documentId}',
                subtitle:
                    'Noncash waiver Rs ${formatMoney(state.lastWaiver!.amountPaisa)} · '
                    'Dues after Rs ${formatMoney(state.lastWaiver!.duesAfterPaisa)}',
              ),

            // Search bar
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('customers-search-input'),
                    controller: _searchController,
                    enabled: !state.busy,
                    decoration: const InputDecoration(
                      labelText: S.customersSearch,
                    ),
                    onSubmitted: (v) => _cubit.load(search: v),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: state.busy
                      ? null
                      : () => _cubit.load(search: _searchController.text),
                  child: const Text(S.salesFind),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Customer list
            if (state.customers.isEmpty)
              const Text(S.customersEmpty)
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final c in state.customers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: c.id == selected?.id
                            ? scheme.primary.withValues(alpha: 0.08)
                            : scheme.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(
                            color: c.id == selected?.id
                                ? scheme.primary
                                : scheme.outline,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      'Udhaar dues: Rs ${formatMoney(c.duesPaisa)}'
                                      '${c.openRefundPaisa > 0 ? ' · Open refund: Rs ${formatMoney(c.openRefundPaisa)}' : ''}',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              OutlinedButton(
                                key: ValueKey('customer-select-${c.id}'),
                                onPressed: state.busy
                                    ? null
                                    : () => _cubit.selectCustomer(c.id),
                                child: const Text(S.customersOpenLedger),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),

            if (selected != null) ...[
              const SizedBox(height: 20),
              // Collection panel
              _panelCard(
                context,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${S.customersCollectHeading}: ${selected.name}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('customers-export-statement-button'),
                        onPressed: () => PrintPreviewDialog.showUdhaarStatement(
                          context,
                          UdhaarStatementData(
                            shopName: S.app,
                            customerName: selected.name,
                            asOfLabel: DateTime.now()
                                .toIso8601String()
                                .substring(0, 10),
                            currentBalancePaisa: selected.duesPaisa,
                            openRefundPaisa: selected.openRefundPaisa,
                            entries: [
                              for (final e in state.ledger)
                                UdhaarStatementEntry(
                                  dateLabel: e.date,
                                  reference: e.documentId,
                                  description: e.reason,
                                  amountPaisa: e.amountPaisa,
                                ),
                            ],
                          ),
                        ),
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                        label: const Text(S.printStatementAction),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('customers-account-select'),
                    initialValue: state.selectedAccountId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: S.customersAccount,
                    ),
                    items: [
                      for (final a in state.accounts)
                        DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            '${a.name} (${a.kind}) · Bal Rs ${formatMoney(a.balancePaisa)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: state.busy ? null : _cubit.selectAccount,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('customers-tender-input'),
                          controller: _tenderController,
                          enabled: !state.busy,
                          decoration: const InputDecoration(
                            labelText: S.customersTender,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (isCash)
                        Expanded(
                          child: TextField(
                            key: const ValueKey('customers-change-input'),
                            controller: _changeController,
                            enabled: !state.busy,
                            decoration: const InputDecoration(
                              labelText: S.customersChange,
                            ),
                          ),
                        ),
                      if (isCash) const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('customers-date-input'),
                          controller: _dateController,
                          enabled: !state.busy,
                          decoration: const InputDecoration(
                            labelText: S.customersDate,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('customers-reference-input'),
                    controller: _referenceController,
                    enabled: !state.busy,
                    decoration: const InputDecoration(
                      labelText: S.customersReference,
                    ),
                  ),
                  if (!isCash && account != null)
                    CheckboxListTile(
                      key: const ValueKey('customers-electronic-confirm'),
                      contentPadding: EdgeInsets.zero,
                      value: state.electronicConfirmed,
                      onChanged: state.busy
                          ? null
                          : (v) => _cubit.setElectronicConfirmed(v ?? false),
                      title: Text(
                        '${S.salesElectronicConfirm} (${account.name})',
                      ),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton(
                        key: const ValueKey('customers-post-collection'),
                        onPressed: state.busy
                            ? null
                            : () => _cubit.postCollection(
                                tenderText: _tenderController.text,
                                changeText: _changeController.text,
                                reference: _referenceController.text,
                                date: _dateController.text,
                              ),
                        child: Text(
                          state.busy ? S.working : S.customersCollectAction,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              if (widget.canWaive) ...[
                const SizedBox(height: 16),
                // Noncash waiver panel
                _panelCard(
                  context,
                  children: [
                    Text(
                      '${S.customersWaiverHeading}: ${selected.name}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(S.customersWaiverHelp),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('customers-waiver-amount'),
                            controller: _waiverAmountController,
                            enabled: !state.busy,
                            decoration: const InputDecoration(
                              labelText: S.customersWaiverAmount,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: const ValueKey('customers-waiver-reason'),
                            controller: _waiverReasonController,
                            enabled: !state.busy,
                            decoration: const InputDecoration(
                              labelText: S.customersWaiverReason,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        OutlinedButton(
                          key: const ValueKey('customers-post-waiver'),
                          onPressed: state.busy || selected.duesPaisa <= 0
                              ? null
                              : () => _cubit.postWaiver(
                                  amountText: _waiverAmountController.text,
                                  reason: _waiverReasonController.text,
                                  date: _dateController.text,
                                ),
                          child: Text(
                            state.busy ? S.working : S.customersWaiverAction,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 16),
              // Udhaar ledger history
              _panelCard(
                context,
                children: [
                  Text(
                    '${S.customersLedgerHeading}: ${selected.name}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (state.ledger.isEmpty)
                    const Text(S.customersLedgerEmpty)
                  else
                    for (final entry in state.ledger)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${entry.date} · ${entry.role} · '
                          '${entry.amountPaisa >= 0 ? '+' : '-'}Rs ${formatMoney(entry.amountPaisa.abs())}'
                          '${entry.reason.isEmpty ? '' : ' · ${entry.reason}'} (${entry.documentId})',
                        ),
                      ),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _buildBanner(
    BuildContext context, {
    required Key key,
    required String title,
    required String subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: key,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: scheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(subtitle),
          ],
        ),
      ),
    );
  }

  Widget _panelCard(BuildContext context, {required List<Widget> children}) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: scheme.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
