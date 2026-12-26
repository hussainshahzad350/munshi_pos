import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/catalogue.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/purchase_source_command.dart';
import 'access_cubit.dart';
import 'strings.dart';

class PurchaseSourceView extends StatefulWidget {
  final AccessState state;
  const PurchaseSourceView({super.key, required this.state});

  @override
  State<PurchaseSourceView> createState() => _PurchaseSourceViewState();
}

class _PurchaseSourceViewState extends State<PurchaseSourceView> {
  final _form = GlobalKey<FormState>();
  final _search = TextEditingController();
  final _quantity = TextEditingController();
  final _total = TextEditingController();
  final _date = TextEditingController();
  final _reference = TextEditingController();
  CatalogueItem? _product;
  String? _unit;
  String _submittedSearch = '';
  String _requestId = 'purchase-${secureHex(16)}';
  bool _invalid = false;

  @override
  void didUpdateWidget(covariant PurchaseSourceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.purchaseSource?.pending != null &&
        widget.state.purchaseSource?.pending == null &&
        widget.state.error == null) {
      _requestId = 'purchase-${secureHex(16)}';
      _product = null;
      _unit = null;
      _submittedSearch = '';
      _invalid = false;
      for (final field in [_search, _quantity, _total, _date, _reference]) {
        field.clear();
      }
    }
  }

  @override
  void dispose() {
    for (final field in [_search, _quantity, _total, _date, _reference]) {
      field.dispose();
    }
    super.dispose();
  }

  void _load({String? afterId}) {
    if (widget.state.busy) return;
    setState(() {
      if (afterId == null) _submittedSearch = _search.text;
      _product = null;
      _unit = null;
    });
    context.read<AccessCubit>().openPurchaseSource(
      widget.state.purchaseSource!.supplier.id,
      search: _submittedSearch,
      afterId: afterId,
    );
  }

  Future<void> _review() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    if (_product == null || _unit == null) {
      setState(() => _invalid = true);
      return;
    }
    final supplier = widget.state.purchaseSource!.supplier;
    final product = _product!;
    final PurchaseSourceCommand command;
    try {
      command = PurchaseSourceCommand(
        requestId: _requestId,
        supplierId: supplier.id,
        supplierName: supplier.name,
        productId: product.id,
        productName: product.name,
        baseUnit: product.baseUnit,
        unit: _unit!,
        quantityText: _quantity.text.trim(),
        totalCostPaisa: money(_total.text.trim()),
        date: _date.text.trim(),
        reference: _reference.text,
      );
    } on ArgumentError {
      setState(() => _invalid = true);
      return;
    } on FormatException {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _invalid = false);
    await context.read<AccessCubit>().stagePurchaseSource(command);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final flow = state.purchaseSource!;
    final pending = flow.pending;
    final command = pending?.command;
    final access = context.read<AccessCubit>();
    final units = switch (_product?.baseUnit) {
      'g' => ['g', 'kg'],
      'ml' => ['ml', 'L'],
      'pc' => ['pc'],
      _ => <String>[],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          pending?.saved == true
              ? S.purchaseSourceSaved
              : pending == null
              ? S.purchaseSourceAdd
              : S.purchaseSourceReview,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        const Text(S.purchaseSourceHelp),
        const SizedBox(height: 12),
        Text(command?.supplierName ?? flow.supplier.name),
        if (state.error != null)
          Text(
            S.purchaseSourceFailed,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (pending == null) ...[
          TextField(
            controller: _search,
            maxLength: 160,
            decoration: const InputDecoration(labelText: S.productSearch),
            onSubmitted: (_) => _load(),
          ),
          Wrap(
            spacing: 12,
            children: [
              OutlinedButton(
                onPressed: state.busy ? null : _load,
                child: const Text(S.searchProducts),
              ),
              if (flow.products.nextId != null)
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => _load(afterId: flow.products.nextId),
                  child: const Text(S.nextProducts),
                ),
            ],
          ),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<CatalogueItem>(
                  key: ObjectKey(flow.products),
                  isExpanded: true,
                  initialValue: _product,
                  decoration: const InputDecoration(
                    labelText: S.supplierProduct,
                  ),
                  items: [
                    for (final item in flow.products.items)
                      DropdownMenuItem(
                        value: item,
                        child: Text(item.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: state.busy
                      ? null
                      : (item) => setState(() {
                          _product = item;
                          _unit = null;
                        }),
                  validator: (item) =>
                      item == null ? S.purchaseSourceInvalid : null,
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey(_product?.id),
                  initialValue: _unit,
                  decoration: const InputDecoration(
                    labelText: S.stockOpeningUnit,
                  ),
                  items: [
                    for (final unit in units)
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                  onChanged: state.busy || units.isEmpty
                      ? null
                      : (unit) => setState(() => _unit = unit),
                  validator: (unit) =>
                      unit == null ? S.purchaseSourceInvalid : null,
                ),
                _field(_quantity, S.supplierQuantity, 24),
                _field(_total, S.purchaseSourceTotal, 24),
                _field(_date, S.purchaseSourceDate, 10),
                _field(_reference, S.purchaseSourceReference, 160),
                if (_invalid)
                  Text(
                    S.purchaseSourceInvalid,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: state.busy ? null : _review,
                  child: const Text(S.purchaseSourceReview),
                ),
              ],
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          Text(command!.productName),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.supplierQuantity), numeric: true),
                DataColumn(label: Text(S.stockOpeningUnit)),
                DataColumn(label: Text(S.purchaseSourceTotal), numeric: true),
              ],
              rows: [
                DataRow(
                  cells: [
                    DataCell(Text(command.quantityText)),
                    DataCell(Text(command.unit)),
                    DataCell(Text(formatMoney(command.totalCostPaisa))),
                  ],
                ),
              ],
            ),
          ),
          Text(command.date),
          Text(command.reference),
          const SizedBox(height: 12),
          if (!pending.saved)
            FilledButton(
              onPressed: state.busy ? null : access.savePurchaseSource,
              child: const Text(S.purchaseSourceSave),
            ),
          TextButton(
            onPressed: state.busy ? null : access.dismissPurchaseSource,
            child: Text(
              pending.saved ? S.supplierCreateDone : S.supplierCreateCancel,
            ),
          ),
        ],
        TextButton(
          onPressed: state.busy
              ? null
              : () => access.openSupplier(flow.supplier.id),
          child: const Text(S.supplierBackAccount),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int maxLength,
  ) => TextFormField(
    controller: controller,
    maxLength: maxLength,
    decoration: InputDecoration(labelText: label),
    validator: (value) =>
        value == null || value.trim().isEmpty ? S.purchaseSourceInvalid : null,
  );
}
