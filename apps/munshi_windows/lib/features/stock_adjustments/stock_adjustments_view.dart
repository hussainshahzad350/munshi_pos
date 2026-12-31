import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';

import '../../strings.dart';
import 'stock_adjustments_cubit.dart';
import 'stock_adjustments_repository.dart';

/// Owner-mode UI for Physical Stock-Count Adjustments & Supplier Claims (T18).
class StockAdjustmentsView extends StatefulWidget {
  final StockAdjustmentsRepository repository;
  final String actorId;

  const StockAdjustmentsView({
    super.key,
    required this.repository,
    required this.actorId,
  });

  @override
  State<StockAdjustmentsView> createState() => _StockAdjustmentsViewState();
}

class _StockAdjustmentsViewState extends State<StockAdjustmentsView> {
  late final StockAdjustmentsCubit _cubit;
  final _countedController = TextEditingController();
  final _noteController = TextEditingController();
  final _claimQtyController = TextEditingController();
  final _claimRefController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cubit = StockAdjustmentsCubit(widget.repository, actorId: widget.actorId);
    _cubit.load();
  }

  @override
  void dispose() {
    _countedController.dispose();
    _noteController.dispose();
    _claimQtyController.dispose();
    _claimRefController.dispose();
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _cubit,
    child: BlocBuilder<StockAdjustmentsCubit, StockAdjustmentsState>(
      builder: (context, state) {
        final scheme = Theme.of(context).colorScheme;
        final products = state.snapshot?.products ?? const [];
        final suppliers = state.snapshot?.suppliers ?? const [];
        final records = state.snapshot?.recentRecords ?? const [];
        final selectedProduct = state.selectedProduct;

        return Column(
          key: const ValueKey('stock-adjustments-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              S.stockAdjustmentsTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              S.stockAdjustmentsHelp,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),

            if (state.notice != null) ...[
              Container(
                key: const ValueKey('stock-adj-notice'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F5C4D).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFF0F5C4D).withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  state.notice!,
                  style: const TextStyle(color: Color(0xFF0F5C4D)),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (state.error != null) ...[
              Container(
                key: const ValueKey('stock-adj-error'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.error.withValues(alpha: 0.4)),
                ),
                child: Text(
                  state.error!,
                  style: TextStyle(color: scheme.error),
                ),
              ),
              const SizedBox(height: 12),
            ],

            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  key: const ValueKey('stock-adj-tab-count'),
                  label: const Text(S.stockAdjTabCount),
                  selected: state.tab == StockAdjustmentsTab.stockCount,
                  onSelected: (_) =>
                      _cubit.selectTab(StockAdjustmentsTab.stockCount),
                ),
                ChoiceChip(
                  key: const ValueKey('stock-adj-tab-claim'),
                  label: const Text(S.stockAdjTabClaim),
                  selected: state.tab == StockAdjustmentsTab.supplierClaim,
                  onSelected: (_) =>
                      _cubit.selectTab(StockAdjustmentsTab.supplierClaim),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (products.isEmpty)
              const Text(S.stockAdjNoProducts)
            else ...[
              DropdownButtonFormField<String>(
                key: const ValueKey('stock-adj-product'),
                initialValue: selectedProduct?.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.stockAdjProduct),
                items: [
                  for (final p in products)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(
                        '${p.name} (${p.quantityBase} ${p.baseUnit} · Rs ${formatMoney(p.valuePaisa)})',
                      ),
                    ),
                ],
                onChanged: state.busy ? null : _cubit.selectProduct,
              ),
              const SizedBox(height: 12),

              if (state.tab == StockAdjustmentsTab.stockCount) ...[
                TextField(
                  key: const ValueKey('stock-adj-counted-input'),
                  controller: _countedController,
                  enabled: !state.busy,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: S.stockAdjCountedQty,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('stock-adj-note-input'),
                  controller: _noteController,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.stockAdjNote),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const ValueKey('stock-adj-post-count'),
                    onPressed: state.busy
                        ? null
                        : () async {
                            await _cubit.postCountShortage(
                              countedText: _countedController.text,
                              note: _noteController.text,
                            );
                            _countedController.clear();
                            _noteController.clear();
                          },
                    child: const Text(S.stockAdjPostCount),
                  ),
                ),
              ] else ...[
                if (suppliers.isEmpty)
                  const Text(S.stockAdjNoSuppliers)
                else ...[
                  DropdownButtonFormField<String>(
                    key: const ValueKey('stock-adj-supplier'),
                    initialValue: state.selectedSupplierId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: S.stockAdjSupplier,
                    ),
                    items: [
                      for (final s in suppliers)
                        DropdownMenuItem(
                          value: s.id,
                          child: Text(
                            '${s.name} (Rs ${formatMoney(s.balancePaisa)})',
                          ),
                        ),
                    ],
                    onChanged: state.busy ? null : _cubit.selectSupplier,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: const ValueKey('stock-adj-reason'),
                    initialValue: state.claimReason,
                    decoration: const InputDecoration(
                      labelText: S.stockAdjReason,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'damaged',
                        child: Text('Damaged'),
                      ),
                      DropdownMenuItem(
                        value: 'expired',
                        child: Text('Expired'),
                      ),
                      DropdownMenuItem(
                        value: 'spoiled',
                        child: Text('Spoiled'),
                      ),
                    ],
                    onChanged: state.busy
                        ? null
                        : (v) {
                            if (v != null) _cubit.selectClaimReason(v);
                          },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('stock-adj-claim-qty-input'),
                    controller: _claimQtyController,
                    enabled: !state.busy,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: S.stockAdjClaimQty,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('stock-adj-claim-ref-input'),
                    controller: _claimRefController,
                    enabled: !state.busy,
                    decoration: const InputDecoration(
                      labelText: S.stockAdjClaimRef,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      key: const ValueKey('stock-adj-post-claim'),
                      onPressed: state.busy
                          ? null
                          : () async {
                              await _cubit.postSupplierClaim(
                                quantityText: _claimQtyController.text,
                                claimReference: _claimRefController.text,
                              );
                              _claimQtyController.clear();
                              _claimRefController.clear();
                            },
                      child: const Text(S.stockAdjPostClaim),
                    ),
                  ),
                ],
              ],
            ],

            const SizedBox(height: 20),
            Text(
              S.stockAdjHistoryHeading,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (records.isEmpty)
              Text(
                S.stockAdjHistoryEmpty,
                style: TextStyle(color: scheme.onSurfaceVariant),
              )
            else
              for (final r in records)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    '${r.date} · ${r.productName} · -${r.quantityBase} ${r.baseUnit} '
                    '(Rs ${formatMoney(r.costPaisa)}) · ${r.reason}',
                  ),
                ),
          ],
        );
      },
    ),
  );
}
