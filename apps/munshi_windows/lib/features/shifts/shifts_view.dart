import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import '../../strings.dart';
import 'shifts_cubit.dart';
import 'shifts_repository.dart';

/// Feature-scoped view for Cash Shifts, Close, Paid Expenses (including E-03
/// separate freight entry), Owner Withdrawals, and Account Transfers (S70–S79).
class ShiftsView extends StatelessWidget {
  final ShiftsRepository repository;
  final String actorId;
  final bool canManageMoney;

  const ShiftsView({
    super.key,
    required this.repository,
    required this.actorId,
    this.canManageMoney = true,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = ShiftsCubit(repository, actorId: actorId);
        unawaited(cubit.load());
        return cubit;
      },
      child: _ShiftsBody(canManageMoney: canManageMoney),
    );
  }
}

class _ShiftsBody extends StatefulWidget {
  final bool canManageMoney;
  const _ShiftsBody({required this.canManageMoney});

  @override
  State<_ShiftsBody> createState() => _ShiftsBodyState();
}

class _ShiftsBodyState extends State<_ShiftsBody> {
  late final String _today = DateTime.now().toIso8601String().substring(0, 10);
  late final _openDate = TextEditingController(text: _today);
  final _openCount = TextEditingController(text: '0');
  late final _closeDate = TextEditingController(text: _today);
  final _closeCount = TextEditingController();
  final _closeReason = TextEditingController();
  late final _expDate = TextEditingController(text: _today);
  final _expAmount = TextEditingController();
  final _expDesc = TextEditingController();
  late final _wdDate = TextEditingController(text: _today);
  final _wdAmount = TextEditingController();
  final _wdReason = TextEditingController();
  late final _trDate = TextEditingController(text: _today);
  final _trAmount = TextEditingController();
  final _trFee = TextEditingController();
  final _trRef = TextEditingController();

  @override
  void dispose() {
    _openDate.dispose();
    _openCount.dispose();
    _closeDate.dispose();
    _closeCount.dispose();
    _closeReason.dispose();
    _expDate.dispose();
    _expAmount.dispose();
    _expDesc.dispose();
    _wdDate.dispose();
    _wdAmount.dispose();
    _wdReason.dispose();
    _trDate.dispose();
    _trAmount.dispose();
    _trFee.dispose();
    _trRef.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BlocBuilder<ShiftsCubit, ShiftsState>(
      builder: (context, state) {
        final cubit = context.read<ShiftsCubit>();
        final ov = state.overview;
        final reconciliationOk =
            ov == null ||
            (ov.closeMismatchCount == 0 && ov.operationMismatchCount == 0);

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
                        S.shiftsTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        S.shiftsHelp,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh shifts & expenses',
                  onPressed: state.busy ? null : cubit.load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.error != null)
              Container(
                key: const ValueKey('shifts-error'),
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
            if (state.notice != null)
              Container(
                key: const ValueKey('shifts-notice'),
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.notice!,
                      style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (state.lastClose != null)
                      Text(
                        'Expected Rs ${formatMoney(state.lastClose!.expectedPaisa)} · '
                        'Counted Rs ${formatMoney(state.lastClose!.countedPaisa)} · '
                        'Variance ${state.lastClose!.differencePaisa >= 0 ? '+' : '-'}Rs ${formatMoney(state.lastClose!.differencePaisa.abs())}',
                        style: TextStyle(color: scheme.onPrimaryContainer),
                      ),
                  ],
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('shifts-tab-shift'),
                  label: const Text(S.shiftsTabShift),
                  selected: state.tab == ShiftsTab.shift,
                  onSelected: (_) => cubit.selectTab(ShiftsTab.shift),
                ),
                ChoiceChip(
                  key: const ValueKey('shifts-tab-expenses'),
                  label: const Text(S.shiftsTabExpenses),
                  selected: state.tab == ShiftsTab.expenses,
                  onSelected: (_) => cubit.selectTab(ShiftsTab.expenses),
                ),
                if (widget.canManageMoney)
                  ChoiceChip(
                    key: const ValueKey('shifts-tab-movements'),
                    label: const Text(S.shiftsTabMovements),
                    selected: state.tab == ShiftsTab.movements,
                    onSelected: (_) => cubit.selectTab(ShiftsTab.movements),
                  ),
                ChoiceChip(
                  key: const ValueKey('shifts-tab-accounts'),
                  label: const Text(S.shiftsTabAccounts),
                  selected: state.tab == ShiftsTab.accounts,
                  onSelected: (_) => cubit.selectTab(ShiftsTab.accounts),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (state.busy && ov == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.tab == ShiftsTab.shift)
              _buildShiftTab(context, state, cubit)
            else if (state.tab == ShiftsTab.expenses)
              _buildExpensesTab(context, state, cubit)
            else if (state.tab == ShiftsTab.movements)
              _buildMovementsTab(context, state, cubit)
            else
              _buildAccountsTab(context, state, reconciliationOk),
          ],
        );
      },
    );
  }

  Widget _buildShiftTab(
    BuildContext context,
    ShiftsState state,
    ShiftsCubit cubit,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final active = state.activeShift;
    final cashAccounts = state.cashAccounts;
    final movements = state.overview?.recentMovements ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active == null) ...[
          _SectionCard(
            title: S.shiftsOpenHeading,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (cashAccounts.isEmpty)
                  const Text('No cash drawer accounts configured yet.')
                else ...[
                  DropdownButtonFormField<String>(
                    key: const ValueKey('shifts-open-account'),
                    initialValue: state.selectedCashAccountId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: S.shiftsCashAccount,
                    ),
                    items: [
                      for (final a in cashAccounts)
                        DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            '${a.name} · Bal Rs ${formatMoney(a.balancePaisa)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: state.busy ? null : cubit.selectCashAccount,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('shifts-open-count'),
                          controller: _openCount,
                          enabled: !state.busy,
                          decoration: const InputDecoration(
                            labelText: S.shiftsOpeningCount,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('shifts-open-date'),
                          controller: _openDate,
                          enabled: !state.busy,
                          decoration: const InputDecoration(
                            labelText: S.shiftsDate,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      key: const ValueKey('shifts-open-submit'),
                      onPressed: state.busy
                          ? null
                          : () => cubit.openShift(
                              date: _openDate.text,
                              openingCountInput: _openCount.text,
                            ),
                      icon: const Icon(Icons.lock_open_outlined),
                      label: const Text(S.shiftsOpenAction),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ] else ...[
          _SectionCard(
            title: '${S.shiftsActiveHeading} · ${active.cashAccountName}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    _StatPair('Register', active.registerId),
                    _StatPair('Opened', active.openedDate),
                    _StatPair(
                      'Opening count',
                      'Rs ${formatMoney(active.openingCountPaisa)}',
                    ),
                    _StatPair(
                      'Shift inflows',
                      '+Rs ${formatMoney(active.inflowsPaisa)}',
                    ),
                    _StatPair(
                      'Shift outflows',
                      '-Rs ${formatMoney(active.outflowsPaisa)}',
                    ),
                    _StatPair(
                      S.shiftsExpectedCash,
                      'Rs ${formatMoney(active.expectedPaisa)}',
                      emphasize: true,
                    ),
                  ],
                ),
                const Divider(height: 28),
                Text(
                  S.shiftsCloseHeading,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('shifts-close-count'),
                        controller: _closeCount,
                        enabled: !state.busy,
                        decoration: InputDecoration(
                          labelText: S.shiftsCountedCash,
                          helperText:
                              'Expected: Rs ${formatMoney(active.expectedPaisa)}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('shifts-close-date'),
                        controller: _closeDate,
                        enabled: !state.busy,
                        decoration: const InputDecoration(
                          labelText: S.shiftsDate,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('shifts-close-reason'),
                  controller: _closeReason,
                  enabled: !state.busy,
                  decoration: const InputDecoration(
                    labelText: S.shiftsCloseReason,
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    key: const ValueKey('shifts-close-submit'),
                    onPressed: state.busy
                        ? null
                        : () async {
                            final ok = await cubit.closeShift(
                              date: _closeDate.text,
                              countedInput: _closeCount.text,
                              reason: _closeReason.text,
                            );
                            if (ok) {
                              _closeCount.clear();
                              _closeReason.clear();
                            }
                          },
                    icon: const Icon(Icons.lock_outline),
                    label: const Text(S.shiftsCloseAction),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        _SectionCard(
          title: S.shiftsMovementsHeading,
          child: movements.isEmpty
              ? Text(
                  S.shiftsMovementsEmpty,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Date')),
                      DataColumn(label: Text('Account')),
                      DataColumn(label: Text('Role')),
                      DataColumn(label: Text('Amount'), numeric: true),
                      DataColumn(label: Text('Reason')),
                    ],
                    rows: [
                      for (final m in movements)
                        DataRow(
                          cells: [
                            DataCell(Text(m.date)),
                            DataCell(Text(m.accountName)),
                            DataCell(Text(m.role)),
                            DataCell(
                              Text(
                                '${m.amountPaisa >= 0 ? '+' : '-'}Rs ${formatMoney(m.amountPaisa.abs())}',
                              ),
                            ),
                            DataCell(Text(m.reason)),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildExpensesTab(
    BuildContext context,
    ShiftsState state,
    ShiftsCubit cubit,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final expenses = state.overview?.recentExpenses ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionCard(
          title: S.shiftsExpensesHeading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const ValueKey('shifts-e03-banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outline),
                ),
                child: Text(
                  S.shiftsFreightNote,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                key: const ValueKey('shifts-freight-preset'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: state.freightPreset,
                onChanged: state.busy
                    ? null
                    : (v) => cubit.setFreightPreset(v ?? false),
                title: const Text(S.shiftsFreightPreset),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('shifts-expense-account'),
                      initialValue: state.selectedExpenseAccountId,
                      isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: S.shiftsExpenseAccount,
                      ),
                      items: [
                        for (final a in state.accounts)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} (${a.kind}) · Rs ${formatMoney(a.balancePaisa)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: state.busy ? null : cubit.selectExpenseAccount,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('shifts-expense-category'),
                      initialValue: state.selectedExpenseCategory,
                      isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: S.shiftsExpenseCategory,
                      ),
                      items: [
                        for (final cat in kExpenseCategories)
                          DropdownMenuItem(value: cat, child: Text(cat)),
                      ],
                      onChanged: state.busy
                          ? null
                          : (v) {
                              if (v != null) cubit.selectExpenseCategory(v);
                            },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-expense-amount'),
                      controller: _expAmount,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsExpenseAmount,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-expense-date'),
                      controller: _expDate,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsDate,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('shifts-expense-description'),
                controller: _expDesc,
                enabled: !state.busy,
                decoration: InputDecoration(
                  labelText: S.shiftsExpenseDescription,
                  hintText: state.freightPreset
                      ? 'e.g. Delivery van freight for supplier receipt #42'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  key: const ValueKey('shifts-expense-submit'),
                  onPressed: state.busy
                      ? null
                      : () async {
                          final ok = await cubit.recordExpense(
                            date: _expDate.text,
                            amountInput: _expAmount.text,
                            description: _expDesc.text,
                          );
                          if (ok) {
                            _expAmount.clear();
                            _expDesc.clear();
                          }
                        },
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text(S.shiftsExpenseAction),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: S.shiftsRecentExpenses,
          child: expenses.isEmpty
              ? Text(
                  S.shiftsExpensesEmpty,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Date')),
                      DataColumn(label: Text('Category')),
                      DataColumn(label: Text('Account')),
                      DataColumn(label: Text('Amount'), numeric: true),
                      DataColumn(label: Text('Description')),
                    ],
                    rows: [
                      for (final e in expenses)
                        DataRow(
                          cells: [
                            DataCell(Text(e.date)),
                            DataCell(Text(e.category)),
                            DataCell(Text(e.accountName)),
                            DataCell(Text('Rs ${formatMoney(e.amountPaisa)}')),
                            DataCell(Text(e.description)),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildMovementsTab(
    BuildContext context,
    ShiftsState state,
    ShiftsCubit cubit,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionCard(
          title: S.shiftsWithdrawalHeading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                key: const ValueKey('shifts-withdrawal-account'),
                initialValue: state.selectedWithdrawalAccountId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: S.shiftsExpenseAccount,
                ),
                items: [
                  for (final a in state.accounts)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        '${a.name} (${a.kind}) · Rs ${formatMoney(a.balancePaisa)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: state.busy ? null : cubit.selectWithdrawalAccount,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-withdrawal-amount'),
                      controller: _wdAmount,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsExpenseAmount,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-withdrawal-date'),
                      controller: _wdDate,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsDate,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('shifts-withdrawal-reason'),
                controller: _wdReason,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.shiftsWithdrawalReason,
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const ValueKey('shifts-withdrawal-submit'),
                  onPressed: state.busy
                      ? null
                      : () async {
                          final ok = await cubit.recordWithdrawal(
                            date: _wdDate.text,
                            amountInput: _wdAmount.text,
                            reason: _wdReason.text,
                          );
                          if (ok) {
                            _wdAmount.clear();
                            _wdReason.clear();
                          }
                        },
                  child: const Text(S.shiftsWithdrawalAction),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: S.shiftsTransferHeading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('shifts-transfer-source'),
                      initialValue: state.selectedTransferSourceId,
                      isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: S.shiftsTransferSource,
                      ),
                      items: [
                        for (final a in state.accounts)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} · Rs ${formatMoney(a.balancePaisa)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: state.busy ? null : cubit.selectTransferSource,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: const ValueKey('shifts-transfer-dest'),
                      initialValue: state.selectedTransferDestId,
                      isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: S.shiftsTransferDest,
                      ),
                      items: [
                        for (final a in state.accounts)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} · Rs ${formatMoney(a.balancePaisa)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: state.busy
                          ? null
                          : cubit.selectTransferDestination,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-transfer-amount'),
                      controller: _trAmount,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsExpenseAmount,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-transfer-fee'),
                      controller: _trFee,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsTransferFee,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('shifts-transfer-date'),
                      controller: _trDate,
                      enabled: !state.busy,
                      decoration: const InputDecoration(
                        labelText: S.shiftsDate,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('shifts-transfer-ref'),
                controller: _trRef,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.shiftsTransferRef,
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('shifts-transfer-confirm'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: state.transferConfirmed,
                onChanged: state.busy
                    ? null
                    : (v) => cubit.setTransferConfirmed(v ?? false),
                title: const Text(S.shiftsTransferConfirm),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const ValueKey('shifts-transfer-submit'),
                  onPressed: state.busy
                      ? null
                      : () async {
                          final ok = await cubit.recordTransfer(
                            date: _trDate.text,
                            amountInput: _trAmount.text,
                            feeInput: _trFee.text,
                            reference: _trRef.text,
                          );
                          if (ok) {
                            _trAmount.clear();
                            _trFee.clear();
                            _trRef.clear();
                          }
                        },
                  child: const Text(S.shiftsTransferAction),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountsTab(
    BuildContext context,
    ShiftsState state,
    bool reconciliationOk,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final ov = state.overview;
    final accounts = state.accounts;
    final history = ov?.closedShifts ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('shifts-reconciliation-status'),
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: reconciliationOk
                ? scheme.primaryContainer
                : scheme.errorContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            reconciliationOk
                ? S.shiftsReconciliationOk
                : '${S.shiftsReconciliationAlert}: '
                      'close=${ov?.closeMismatchCount ?? 0}, '
                      'operation=${ov?.operationMismatchCount ?? 0}',
            style: TextStyle(
              color: reconciliationOk
                  ? scheme.onPrimaryContainer
                  : scheme.onErrorContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _SectionCard(
          title: S.shiftsAccountsHeading,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Account')),
                DataColumn(label: Text('Kind')),
                DataColumn(label: Text('Receive enabled')),
                DataColumn(label: Text('Open shift')),
                DataColumn(label: Text('Expected balance'), numeric: true),
              ],
              rows: [
                for (final a in accounts)
                  DataRow(
                    cells: [
                      DataCell(Text(a.name)),
                      DataCell(Text(a.kind)),
                      DataCell(Text(a.receiveEnabled ? 'Yes' : 'No')),
                      DataCell(Text(a.openShiftId == null ? 'Closed' : 'Open')),
                      DataCell(Text('Rs ${formatMoney(a.balancePaisa)}')),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: S.shiftsHistoryHeading,
          child: history.isEmpty
              ? Text(
                  S.shiftsHistoryEmpty,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Drawer')),
                      DataColumn(label: Text('Opened')),
                      DataColumn(label: Text('Closed')),
                      DataColumn(label: Text('Expected'), numeric: true),
                      DataColumn(label: Text('Counted'), numeric: true),
                      DataColumn(label: Text('Variance'), numeric: true),
                      DataColumn(label: Text('Reason')),
                    ],
                    rows: [
                      for (final h in history)
                        DataRow(
                          cells: [
                            DataCell(Text(h.cashAccountName)),
                            DataCell(Text(h.openedDate)),
                            DataCell(Text(h.closedDate)),
                            DataCell(Text('Rs ${formatMoney(h.expectedPaisa)}')),
                            DataCell(Text('Rs ${formatMoney(h.countedPaisa)}')),
                            DataCell(
                              Text(
                                '${h.differencePaisa >= 0 ? '+' : '-'}Rs ${formatMoney(h.differencePaisa.abs())}',
                              ),
                            ),
                            DataCell(Text(h.reason)),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _SectionCard({required this.title, required this.child});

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

class _StatPair extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasize;
  const _StatPair(this.label, this.value, {this.emphasize = false});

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
          style: TextStyle(
            fontSize: emphasize ? 18 : 14,
            fontWeight: emphasize ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
