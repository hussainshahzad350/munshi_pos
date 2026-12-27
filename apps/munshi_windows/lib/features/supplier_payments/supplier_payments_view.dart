import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import '../../strings.dart';
import 'supplier_payments_cubit.dart';
import 'supplier_payments_repository.dart';

/// Feature-scoped Supplier Payments UI over `PositiveStockWriter.paySupplier`.
class SupplierPaymentsView extends StatefulWidget {
  final SupplierPaymentsRepository repository;
  final String actorId;

  const SupplierPaymentsView({
    super.key,
    required this.repository,
    required this.actorId,
  });

  @override
  State<SupplierPaymentsView> createState() => _SupplierPaymentsViewState();
}

class _SupplierPaymentsViewState extends State<SupplierPaymentsView> {
  late final SupplierPaymentsCubit _cubit;
  final _amountController = TextEditingController();
  final _dateController = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 10),
  );
  final _reasonController = TextEditingController();
  String? _accountId;

  @override
  void initState() {
    super.initState();
    _cubit = SupplierPaymentsCubit(widget.repository, actorId: widget.actorId)
      ..load();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _dateController.dispose();
    _reasonController.dispose();
    _cubit.close();
    super.dispose();
  }

  String _formatSigned(int signedPaisa) {
    if (signedPaisa > 0) return '${S.supplierPayable}: Rs ${formatMoney(signedPaisa)}';
    if (signedPaisa < 0) return '${S.supplierAdvance}: Rs ${formatMoney(signedPaisa.abs())}';
    return S.supplierBalanced;
  }

  String _message(String key) => switch (key) {
    'supplierPaymentLoadFailed' => S.supplierPaymentLoadFailed,
    'supplierPaymentInvalid' => S.supplierPaymentInvalid,
    'supplierPaymentSaved' => S.supplierPaymentSaved,
    _ => S.supplierPaymentFailed,
  };

  void _startPayment(
    PayableSupplierOption supplier,
    SupplierPaymentsState state,
  ) {
    setState(() {
      _amountController.clear();
      _reasonController.clear();
      _accountId = state.accounts.isNotEmpty ? state.accounts.first.id : null;
    });
    _cubit.selectSupplier(supplier);
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<SupplierPaymentsCubit, SupplierPaymentsState>(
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
                        S.supplierPaymentsTitle,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      const Text(S.supplierPaymentsHelp),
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
            if (state.lastResult != null)
              _buildResultBanner(context, state.lastResult!),
            if (state.draft != null)
              _buildReviewPanel(context, state, state.draft!)
            else if (state.selectedSupplier != null)
              _buildFormPanel(context, state, state.selectedSupplier!)
            else
              _buildSuppliersList(context, state),
          ],
        );
      },
    ),
  );

  Widget _buildResultBanner(
    BuildContext context,
    SupplierPaymentResult result,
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
            '${S.supplierPaymentDoc}: ${result.documentId}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            '${S.supplierPaymentAmount}: Rs ${formatMoney(result.amountPaisa)} · '
            '${_formatSigned(result.supplierBalanceAfterPaisa)} · '
            '${S.supplierPaymentAccountAfter}: Rs ${formatMoney(result.accountBalanceAfterPaisa)}',
          ),
        ],
      ),
    );
  }

  Widget _buildSuppliersList(
    BuildContext context,
    SupplierPaymentsState state,
  ) {
    if (state.busy && state.suppliers.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.suppliers.isEmpty) {
      return const Text(S.supplierPaymentsEmpty);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final supplier in state.suppliers)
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
                        supplier.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(_formatSigned(supplier.signedBalancePaisa)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: ValueKey('pay-supplier-${supplier.id}'),
                  onPressed: state.busy
                      ? null
                      : () => _startPayment(supplier, state),
                  child: const Text(S.supplierPayAction),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFormPanel(
    BuildContext context,
    SupplierPaymentsState state,
    PayableSupplierOption supplier,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        supplier.name,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      Text(_formatSigned(supplier.signedBalancePaisa)),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: const ValueKey('supplier-payment-account'),
        initialValue: _accountId,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: S.supplierPaymentAccount,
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
        onChanged: state.busy ? null : (v) => setState(() => _accountId = v),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const ValueKey('supplier-payment-amount'),
        controller: _amountController,
        enabled: !state.busy,
        decoration: const InputDecoration(labelText: S.supplierPaymentAmount),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const ValueKey('supplier-payment-date'),
        controller: _dateController,
        enabled: !state.busy,
        decoration: const InputDecoration(labelText: S.supplierPaymentDate),
      ),
      const SizedBox(height: 14),
      TextField(
        key: const ValueKey('supplier-payment-reason'),
        controller: _reasonController,
        enabled: !state.busy,
        decoration: const InputDecoration(labelText: S.supplierPaymentReason),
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
            key: const ValueKey('supplier-payment-stage-review'),
            onPressed: state.busy
                ? null
                : () => _cubit.stageReview(
                    accountId: _accountId,
                    amountText: _amountController.text,
                    date: _dateController.text,
                    reason: _reasonController.text,
                  ),
            child: const Text(S.supplierPaymentReviewAction),
          ),
        ],
      ),
    ],
  );

  Widget _buildReviewPanel(
    BuildContext context,
    SupplierPaymentsState state,
    SupplierPaymentDraft draft,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('supplier-payment-review-panel'),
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
            S.supplierPaymentReviewTitle,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Text('${S.supplierName}: ${draft.supplierName}'),
          Text('${S.supplierPaymentAccount}: ${draft.accountName}'),
          Text(
            '${S.supplierPaymentAmount}: Rs ${formatMoney(draft.amountPaisa)}',
          ),
          Text(
            '${S.supplierBalance}: ${_formatSigned(draft.supplierBalanceBeforePaisa)} → ${_formatSigned(draft.supplierBalanceAfterPaisa)}',
          ),
          Text(
            '${S.supplierPaymentAccountAfter}: Rs ${formatMoney(draft.accountBalanceBeforePaisa)} → Rs ${formatMoney(draft.accountBalanceAfterPaisa)}',
          ),
          Text('${S.supplierPaymentReason}: ${draft.reason}'),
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
                key: const ValueKey('supplier-payment-confirm'),
                onPressed: state.busy ? null : _cubit.confirmPayment,
                child: Text(
                  state.busy ? S.working : S.supplierPaymentConfirmAction,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
