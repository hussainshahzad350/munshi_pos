import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import '../../strings.dart';
import 'returns_cubit.dart';
import 'returns_repository.dart';

/// Feature-scoped Returns, Equal Exchanges, and Customer Refund Payouts view (S15–S16).
class ReturnsView extends StatefulWidget {
  final ReturnsRepository repository;
  final String actorId;
  final String? initialDate;

  const ReturnsView({
    super.key,
    required this.repository,
    required this.actorId,
    this.initialDate,
  });

  @override
  State<ReturnsView> createState() => _ReturnsViewState();
}

class _ReturnsViewState extends State<ReturnsView> {
  late final ReturnsCubit _cubit;
  final _returnQtyController = TextEditingController(text: '1');
  final _reasonController = TextEditingController();
  final _replacementQtyController = TextEditingController(text: '1');
  final _replacementRateController = TextEditingController();
  final _refundAmountController = TextEditingController();
  late final TextEditingController _dateController;

  String? _selectedLineKey;
  String _returnUnit = 'pc';
  String _bucket = 'saleable';
  String? _replacementProductId;
  String _replacementUnit = 'pc';
  String? _selectedObligationId;
  String? _selectedRefundAccountId;
  bool _refundConfirmed = false;

  @override
  void initState() {
    super.initState();
    final date =
        widget.initialDate ?? DateTime.now().toIso8601String().substring(0, 10);
    _dateController = TextEditingController(text: date);
    _cubit = ReturnsCubit(widget.repository, actorId: widget.actorId)..load();
  }

  @override
  void dispose() {
    _returnQtyController.dispose();
    _reasonController.dispose();
    _replacementQtyController.dispose();
    _replacementRateController.dispose();
    _refundAmountController.dispose();
    _dateController.dispose();
    _cubit.close();
    super.dispose();
  }

  List<String> _unitsForBase(String baseUnit) => switch (baseUnit) {
    'g' => const ['kg', 'g'],
    'ml' => const ['L', 'ml'],
    _ => const ['pc'],
  };

  String _formatQty(int baseQty, String baseUnit) => switch (baseUnit) {
    'g' =>
      baseQty % 1000 == 0
          ? '${baseQty ~/ 1000} kg'
          : '${(baseQty / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} kg',
    'ml' =>
      baseQty % 1000 == 0
          ? '${baseQty ~/ 1000} L'
          : '${(baseQty / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} L',
    _ => '$baseQty pc',
  };

  ReturnableSaleLine? _selectedLine(ReturnsState state) {
    if (state.lines.isEmpty) return null;
    for (final l in state.lines) {
      if (l.selectionKey == _selectedLineKey) return l;
    }
    return state.lines.first;
  }

  List<ExchangeProductOption> _eligibleReplacements(
    ReturnsState state,
    ReturnableSaleLine? line,
  ) => [
    for (final p in state.exchangeProducts)
      if (line == null || p.id != line.productId) p,
  ];

  ExchangeProductOption? _selectedReplacement(
    List<ExchangeProductOption> options,
  ) {
    if (options.isEmpty) return null;
    for (final p in options) {
      if (p.id == _replacementProductId) return p;
    }
    return options.first;
  }

  OpenRefundObligation? _selectedObligation(ReturnsState state) {
    if (state.openRefunds.isEmpty) return null;
    for (final o in state.openRefunds) {
      if (o.obligationId == _selectedObligationId) return o;
    }
    return state.openRefunds.first;
  }

  RefundAccountOption? _selectedAccount(ReturnsState state) {
    if (state.refundAccounts.isEmpty) return null;
    for (final a in state.refundAccounts) {
      if (a.id == _selectedRefundAccountId) return a;
    }
    return state.refundAccounts.first;
  }

  String _message(String key) => switch (key) {
    'returnsLoadFailed' => S.returnsLoadFailed,
    'returnsInvalid' => S.returnsInvalid,
    'returnsSaved' => S.returnsSaved,
    'returnsFailed' => S.returnsFailed,
    'returnsExchangeMismatch' => S.returnsExchangeMismatch,
    'returnsExchangeInvalid' => S.returnsExchangeInvalid,
    'returnsExchangeSaved' => S.returnsExchangeSaved,
    'returnsExchangeFailed' => S.returnsExchangeFailed,
    'returnsRefundInvalid' => S.returnsRefundInvalid,
    'returnsRefundSaved' => S.returnsRefundSaved,
    'returnsRefundFailed' => S.returnsRefundFailed,
    _ => S.returnsFailed,
  };

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<ReturnsCubit, ReturnsState>(
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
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
                        S.returnsTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      const Text(S.returnsHelp),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: state.busy ? null : _cubit.load,
                  child: const Text(S.refresh),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _modeButton(
                  state,
                  ReturnsMode.itemReturn,
                  S.returnsTabReturn,
                  const ValueKey('returns-tab-return'),
                ),
                _modeButton(
                  state,
                  ReturnsMode.equalExchange,
                  S.returnsTabExchange,
                  const ValueKey('returns-tab-exchange'),
                ),
                _modeButton(
                  state,
                  ReturnsMode.settleRefund,
                  '${S.returnsTabRefunds} (${state.openRefunds.length})',
                  const ValueKey('returns-tab-refunds'),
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
            if (state.lastReturn != null)
              _buildBanner(
                context,
                key: const ValueKey('returns-result-banner'),
                title: '${S.returnsPostedDoc}: ${state.lastReturn!.documentId}',
                subtitle:
                    'Credit Rs ${formatMoney(state.lastReturn!.creditPaisa)} · '
                    'Dues offset Rs ${formatMoney(state.lastReturn!.appliedToDuesPaisa)} · '
                    'Refund obligation Rs ${formatMoney(state.lastReturn!.refundCreatedPaisa)}',
              ),
            if (state.lastExchange != null)
              _buildBanner(
                context,
                key: const ValueKey('returns-exchange-banner'),
                title:
                    '${S.returnsExchangeDoc}: ${state.lastExchange!.documentId}',
                subtitle:
                    'Return ${state.lastExchange!.returnDocumentId} · '
                    'Replacement ${state.lastExchange!.replacementDocumentId} · Net Rs 0',
              ),
            if (state.lastRefund != null)
              _buildBanner(
                context,
                key: const ValueKey('returns-refund-banner'),
                title:
                    '${S.returnsRefundDoc}: ${state.lastRefund!.documentId}',
                subtitle:
                    'Paid Rs ${formatMoney(state.lastRefund!.amountPaisa)} · '
                    'Remaining obligation Rs ${formatMoney(state.lastRefund!.remainingAfterPaisa)}',
              ),
            switch (state.mode) {
              ReturnsMode.itemReturn => _buildReturnPanel(context, state),
              ReturnsMode.equalExchange => _buildExchangePanel(context, state),
              ReturnsMode.settleRefund => _buildRefundPanel(context, state),
            },
          ],
        );
      },
    ),
  );

  Widget _modeButton(
    ReturnsState state,
    ReturnsMode mode,
    String label,
    Key key,
  ) {
    final selected = state.mode == mode;
    if (selected) {
      return FilledButton(
        key: key,
        onPressed: state.busy ? null : () => _cubit.selectMode(mode),
        child: Text(label),
      );
    }
    return OutlinedButton(
      key: key,
      onPressed: state.busy ? null : () => _cubit.selectMode(mode),
      child: Text(label),
    );
  }

  Widget _buildBanner(
    BuildContext context, {
    required Key key,
    required String title,
    required String subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(subtitle),
        ],
      ),
    );
  }

  Widget _buildReturnPanel(BuildContext context, ReturnsState state) {
    final line = _selectedLine(state);
    if (line == null) return const Text(S.returnsNoLines);
    final units = _unitsForBase(line.baseUnit);
    final unitValue = units.contains(_returnUnit)
        ? _returnUnit
        : (units.contains(line.unit) ? line.unit : units.first);

    return _panelCard(
      context,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey('returns-line-select'),
          initialValue: line.selectionKey,
          isExpanded: true,
          decoration: const InputDecoration(labelText: S.returnsSaleLine),
          items: [
            for (final l in state.lines)
              DropdownMenuItem(
                value: l.selectionKey,
                child: Text(
                  '${l.saleDate} · ${l.customerName} · ${l.productName} '
                  '(Rem ${_formatQty(l.remainingQuantityBase, l.baseUnit)} · Rs ${formatMoney(l.amountPaisa)})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: state.busy
              ? null
              : (v) {
                  if (v == null) return;
                  final picked = state.lines.firstWhere(
                    (l) => l.selectionKey == v,
                  );
                  final u = _unitsForBase(picked.baseUnit);
                  setState(() {
                    _selectedLineKey = v;
                    _returnUnit = u.contains(picked.unit)
                        ? picked.unit
                        : u.first;
                  });
                },
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('returns-qty-input'),
                controller: _returnQtyController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsQty),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const ValueKey('returns-unit-select'),
                initialValue: unitValue,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.receivingUnit),
                items: [
                  for (final u in units)
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: state.busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _returnUnit = v);
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const ValueKey('returns-bucket-select'),
                initialValue: _bucket,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.returnsBucket),
                items: const [
                  DropdownMenuItem(
                    value: 'saleable',
                    child: Text(S.returnsBucketSaleable),
                  ),
                  DropdownMenuItem(
                    value: 'quarantine',
                    child: Text(S.returnsBucketQuarantine),
                  ),
                ],
                onChanged: state.busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _bucket = v);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('returns-date-input'),
                controller: _dateController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsDate),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                key: const ValueKey('returns-reason-input'),
                controller: _reasonController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsReason),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(
              key: const ValueKey('returns-post-return'),
              onPressed: state.busy
                  ? null
                  : () => _cubit.postReturn(
                      line: line,
                      quantityText: _returnQtyController.text,
                      unit: unitValue,
                      bucket: _bucket,
                      date: _dateController.text,
                      reason: _reasonController.text,
                    ),
              child: Text(state.busy ? S.working : S.returnsPostAction),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExchangePanel(BuildContext context, ReturnsState state) {
    final line = _selectedLine(state);
    if (line == null) return const Text(S.returnsNoLines);
    final replacements = _eligibleReplacements(state, line);
    if (replacements.isEmpty) return const Text(S.returnsNoReplacements);
    final replacement = _selectedReplacement(replacements)!;

    final retUnits = _unitsForBase(line.baseUnit);
    final retUnitValue = retUnits.contains(_returnUnit)
        ? _returnUnit
        : (retUnits.contains(line.unit) ? line.unit : retUnits.first);
    final repUnits = _unitsForBase(replacement.baseUnit);
    final repUnitValue = repUnits.contains(_replacementUnit)
        ? _replacementUnit
        : (repUnits.contains(replacement.defaultUnit)
              ? replacement.defaultUnit
              : repUnits.first);

    return _panelCard(
      context,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey('exchange-line-select'),
          initialValue: line.selectionKey,
          isExpanded: true,
          decoration: const InputDecoration(labelText: S.returnsSaleLine),
          items: [
            for (final l in state.lines)
              DropdownMenuItem(
                value: l.selectionKey,
                child: Text(
                  '${l.saleDate} · ${l.customerName} · ${l.productName} '
                  '(Rem ${_formatQty(l.remainingQuantityBase, l.baseUnit)} · Rs ${formatMoney(l.amountPaisa)})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: state.busy
              ? null
              : (v) {
                  if (v == null) return;
                  final picked = state.lines.firstWhere(
                    (l) => l.selectionKey == v,
                  );
                  final u = _unitsForBase(picked.baseUnit);
                  setState(() {
                    _selectedLineKey = v;
                    _returnUnit = u.contains(picked.unit)
                        ? picked.unit
                        : u.first;
                  });
                },
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('exchange-return-qty'),
                controller: _returnQtyController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsQty),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: retUnitValue,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.receivingUnit),
                items: [
                  for (final u in retUnits)
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: state.busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _returnUnit = v);
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _bucket,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.returnsBucket),
                items: const [
                  DropdownMenuItem(
                    value: 'saleable',
                    child: Text(S.returnsBucketSaleable),
                  ),
                  DropdownMenuItem(
                    value: 'quarantine',
                    child: Text(S.returnsBucketQuarantine),
                  ),
                ],
                onChanged: state.busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _bucket = v);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('exchange-replacement-product'),
          initialValue: replacement.id,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: S.returnsReplacementProduct,
          ),
          items: [
            for (final p in replacements)
              DropdownMenuItem(
                value: p.id,
                child: Text(
                  '${p.name} (Stock ${_formatQty(p.availableBase, p.baseUnit)}'
                  '${p.savedRatePaisa != null ? ' · Rs ${formatMoney(p.savedRatePaisa!)}/${p.savedUnit}' : ''})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: state.busy
              ? null
              : (v) {
                  if (v == null) return;
                  final picked = replacements.firstWhere((p) => p.id == v);
                  final u = _unitsForBase(picked.baseUnit);
                  setState(() {
                    _replacementProductId = v;
                    _replacementUnit = u.contains(picked.defaultUnit)
                        ? picked.defaultUnit
                        : u.first;
                    if (picked.savedRatePaisa != null) {
                      _replacementRateController.text = formatMoney(
                        picked.savedRatePaisa!,
                      ).replaceAll(',', '');
                    }
                  });
                },
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('exchange-replacement-qty'),
                controller: _replacementQtyController,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.returnsReplacementQty,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: repUnitValue,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.receivingUnit),
                items: [
                  for (final u in repUnits)
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: state.busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _replacementUnit = v);
                      },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const ValueKey('exchange-replacement-rate'),
                controller: _replacementRateController,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.returnsReplacementRate,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('exchange-date-input'),
                controller: _dateController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsDate),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                key: const ValueKey('exchange-reason-input'),
                controller: _reasonController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsReason),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(
              key: const ValueKey('exchange-post-action'),
              onPressed: state.busy
                  ? null
                  : () => _cubit.postEqualExchange(
                      line: line,
                      returnQuantityText: _returnQtyController.text,
                      returnUnit: retUnitValue,
                      bucket: _bucket,
                      replacementProduct: replacement,
                      replacementQuantityText: _replacementQtyController.text,
                      replacementUnit: repUnitValue,
                      replacementRateText: _replacementRateController.text,
                      date: _dateController.text,
                      reason: _reasonController.text,
                    ),
              child: Text(
                state.busy ? S.working : S.returnsPostExchangeAction,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRefundPanel(BuildContext context, ReturnsState state) {
    final obligation = _selectedObligation(state);
    if (obligation == null) return const Text(S.returnsNoRefunds);
    final account = _selectedAccount(state);
    if (account == null) return const Text(S.returnsNoRefundAccounts);

    return _panelCard(
      context,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey('refund-obligation-select'),
          initialValue: obligation.obligationId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: S.returnsObligation),
          items: [
            for (final o in state.openRefunds)
              DropdownMenuItem(
                value: o.obligationId,
                child: Text(
                  '${o.date} · ${o.customerName} · Remaining Rs ${formatMoney(o.remainingPaisa)} (${o.obligationId})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: state.busy
              ? null
              : (v) => setState(() => _selectedObligationId = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('refund-account-select'),
          initialValue: account.id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: S.returnsRefundAccount),
          items: [
            for (final a in state.refundAccounts)
              DropdownMenuItem(
                value: a.id,
                child: Text(
                  '${a.name} (${a.kind}) · Bal Rs ${formatMoney(a.balancePaisa)}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: state.busy
              ? null
              : (v) => setState(() => _selectedRefundAccountId = v),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('refund-amount-input'),
                controller: _refundAmountController,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.returnsRefundAmount,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: const ValueKey('refund-date-input'),
                controller: _dateController,
                enabled: !state.busy,
                decoration: const InputDecoration(labelText: S.returnsDate),
              ),
            ),
          ],
        ),
        CheckboxListTile(
          key: const ValueKey('refund-confirmed-checkbox'),
          contentPadding: EdgeInsets.zero,
          value: _refundConfirmed,
          onChanged: state.busy
              ? null
              : (v) => setState(() => _refundConfirmed = v ?? false),
          title: const Text(S.returnsRefundConfirm),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(
              key: const ValueKey('refund-post-action'),
              onPressed: state.busy
                  ? null
                  : () => _cubit.settleRefund(
                      obligation: obligation,
                      accountId: account.id,
                      amountText: _refundAmountController.text,
                      date: _dateController.text,
                      confirmed: _refundConfirmed,
                    ),
              child: Text(state.busy ? S.working : S.returnsPostRefundAction),
            ),
          ],
        ),
      ],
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
