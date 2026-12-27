import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/accepted_receiving.dart';
import '../../strings.dart';
import 'receiving_cubit.dart';
import 'receiving_repository.dart';

/// Feature-scoped Slice 42 Protected Accepted Receiving screen.
class ReceivingView extends StatefulWidget {
  final ReceivingRepository repository;
  final String actorId;

  const ReceivingView({
    super.key,
    required this.repository,
    required this.actorId,
  });

  @override
  State<ReceivingView> createState() => _ReceivingViewState();
}

class _ReceivingViewState extends State<ReceivingView> {
  late final ReceivingCubit _cubit;
  final _qtyController = TextEditingController();
  final _dateController = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 10),
  );
  final _noteController = TextEditingController();
  final _freightController = TextEditingController();
  final _freightDescController = TextEditingController();
  String _unit = 'pc';
  String? _freightAccountId;

  @override
  void initState() {
    super.initState();
    _cubit = ReceivingCubit(widget.repository, actorId: widget.actorId)..load();
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _dateController.dispose();
    _noteController.dispose();
    _freightController.dispose();
    _freightDescController.dispose();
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
          : '${(baseQty / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} kg ($baseQty g)',
    'ml' =>
      baseQty % 1000 == 0
          ? '${baseQty ~/ 1000} L'
          : '${(baseQty / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} L ($baseQty ml)',
    _ => '$baseQty pc',
  };

  void _startReceiving(OpenPurchaseSource source, ReceivingState state) {
    final units = _unitsForBase(source.baseUnit);
    setState(() {
      _unit = units.contains(source.displayUnit)
          ? source.displayUnit
          : units.first;
      _qtyController.clear();
      _noteController.clear();
      _freightController.clear();
      _freightDescController.clear();
      _freightAccountId = state.accounts.isNotEmpty
          ? state.accounts.first.id
          : null;
    });
    _cubit.selectSource(source);
  }

  String _message(String key) => switch (key) {
    'receivingLoadFailed' => S.receivingLoadFailed,
    'receivingInvalid' => S.receivingInvalid,
    'receivingSaved' => S.receivingSaved,
    _ => S.receivingFailed,
  };

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<ReceivingCubit, ReceivingState>(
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
                        S.receivingTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      const Text(S.receivingHelp),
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
            const SizedBox(height: 20),
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  _message(state.error!),
                  style: TextStyle(color: scheme.error),
                ),
              ),
            if (state.notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  _message(state.notice!),
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            if (state.lastResult != null) _buildResultBanner(context, state.lastResult!),
            if (state.review != null)
              _buildReviewPanel(context, state, state.review!)
            else if (state.selected != null)
              _buildFormPanel(context, state, state.selected!)
            else
              _buildSourcesList(context, state),
          ],
        );
      },
    ),
  );

  Widget _buildResultBanner(
    BuildContext context,
    AcceptedReceiptResult result,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${S.receivingDoc}: ${result.receiptDocumentId}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '${S.receivingGoodsCost}: Rs ${formatMoney(result.acceptedCostPaisa)} · '
            '${S.receivingPayableAfter}: Rs ${formatMoney(result.supplierBalanceAfterPaisa)}',
          ),
          if (result.freightPaisa > 0 &&
              result.freightExpenseDocumentId != null)
            Text(
              '${S.receivingFreightRecorded}: Rs ${formatMoney(result.freightPaisa)} '
              '(${result.freightExpenseDocumentId})',
            ),
        ],
      ),
    );
  }

  Widget _buildSourcesList(BuildContext context, ReceivingState state) {
    if (state.busy && state.sources.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.sources.isEmpty) {
      return const Text(S.receivingEmpty);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final source in state.sources)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surface,
              border: Border.all(color: scheme.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${source.productName} · ${source.supplierName}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${S.receivingRemaining}: ${_formatQty(source.remainingBase, source.baseUnit)} '
                        'of ${_formatQty(source.orderedBase, source.baseUnit)} · '
                        'Rs ${formatMoney(source.remainingCostPaisa)} '
                        '${source.reference.isEmpty ? '' : '· ${source.reference}'}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: ValueKey('receive-${source.sourceId}'),
                  onPressed: state.busy
                      ? null
                      : () => _startReceiving(source, state),
                  child: const Text(S.receiveAction),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFormPanel(
    BuildContext context,
    ReceivingState state,
    OpenPurchaseSource source,
  ) {
    final units = _unitsForBase(source.baseUnit);
    final selectedUnit = units.contains(_unit) ? _unit : units.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${source.productName} · ${source.supplierName}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${S.receivingRemaining}: ${_formatQty(source.remainingBase, source.baseUnit)} · '
          '${S.supplierSourceCost}: Rs ${formatMoney(source.totalCostPaisa)}',
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                key: const ValueKey('receiving-qty'),
                controller: _qtyController,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.receivingQuantity,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const ValueKey('receiving-unit'),
                initialValue: selectedUnit,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.receivingUnit),
                items: [
                  for (final u in units)
                    DropdownMenuItem(value: u, child: Text(u)),
                ],
                onChanged: state.busy
                    ? null
                    : (v) {
                        if (v != null) setState(() => _unit = v);
                      },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('receiving-date'),
          controller: _dateController,
          enabled: !state.busy,
          decoration: const InputDecoration(labelText: S.receivingDate),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('receiving-note'),
          controller: _noteController,
          enabled: !state.busy,
          decoration: const InputDecoration(labelText: S.receivingNote),
        ),
        const SizedBox(height: 20),
        Text(
          S.receivingFreightHeading,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        const Text(S.receivingFreightHelp),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('receiving-freight-amount'),
                controller: _freightController,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.receivingFreightAmount,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const ValueKey('receiving-freight-account'),
                initialValue: _freightAccountId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: S.receivingFreightAccount,
                ),
                items: [
                  for (final account in state.accounts)
                    DropdownMenuItem(
                      value: account.id,
                      child: Text(
                        '${account.name} (Rs ${formatMoney(account.balancePaisa)})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (v) => setState(() => _freightAccountId = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('receiving-freight-desc'),
          controller: _freightDescController,
          enabled: !state.busy,
          decoration: const InputDecoration(labelText: S.receivingFreightDesc),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            OutlinedButton(
              onPressed: state.busy ? null : _cubit.clearSelection,
              child: const Text(S.back),
            ),
            FilledButton(
              key: const ValueKey('receiving-stage-review'),
              onPressed: state.busy
                  ? null
                  : () => _cubit.stageReview(
                      quantityText: _qtyController.text,
                      unit: selectedUnit,
                      date: _dateController.text,
                      note: _noteController.text,
                      freightText: _freightController.text,
                      freightAccountId: _freightAccountId,
                      freightDescription: _freightDescController.text,
                    ),
              child: Text(state.busy ? S.working : S.receivingReviewAction),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReviewPanel(
    BuildContext context,
    ReceivingState state,
    AcceptedReceiptReview review,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('receiving-review-panel'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            S.receivingReviewTitle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Text('${S.supplierName}: ${review.supplierName}'),
          Text('${S.supplierProduct}: ${review.productName}'),
          Text(
            '${S.receivingAccepting}: ${_formatQty(review.acceptingBase, review.baseUnit)}',
          ),
          Text(
            '${S.receivingRemainingAfter}: ${_formatQty(review.remainingAfterBase, review.baseUnit)}',
          ),
          Text(
            '${S.receivingGoodsCost}: Rs ${formatMoney(review.expectedCostPaisa)}',
          ),
          Text(
            '${S.receivingPayableChange}: Rs ${formatMoney(review.supplierBalanceBeforePaisa)} → Rs ${formatMoney(review.supplierBalanceAfterPaisa)}',
          ),
          if (review.freightPaisa > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${S.receivingFreightSeparate}: Rs ${formatMoney(review.freightPaisa)} (${S.receivingFreightCategory})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                onPressed: state.busy ? null : _cubit.cancelReview,
                child: const Text(S.back),
              ),
              FilledButton(
                key: const ValueKey('receiving-confirm-post'),
                onPressed: state.busy ? null : _cubit.confirmReceipt,
                child: Text(state.busy ? S.working : S.receivingConfirmAction),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
