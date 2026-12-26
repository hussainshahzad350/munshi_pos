import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/suppliers.dart';
import 'access_cubit.dart';
import 'strings.dart';

String _position(SupplierItem item) => item.signedPaisa == 0
    ? S.supplierBalanced
    : item.isAdvance
    ? S.supplierAdvance
    : S.supplierPayable;
Widget _scrollTable(List<DataColumn> columns, List<DataRow> rows) =>
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(columnSpacing: 24, columns: columns, rows: rows),
    );
DataCell _reference(String value) => DataCell(
  Tooltip(
    message: value,
    child: SizedBox(width: 180, child: SelectableText(value, maxLines: 2)),
  ),
);
Widget _balance(SupplierItem item) => _scrollTable(
  const [
    DataColumn(label: Text(S.supplierBalance)),
    DataColumn(label: Text(S.supplierAmount), numeric: true),
  ],
  [
    DataRow(
      cells: [
        DataCell(Text(_position(item))),
        DataCell(Text(formatMoney(item.amountPaisa))),
      ],
    ),
  ],
);
Widget _error(BuildContext context, AccessState state) => state.error == null
    ? const SizedBox.shrink()
    : Text(
        S.supplierFailed,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );

class SuppliersView extends StatefulWidget {
  final AccessState state;
  const SuppliersView({super.key, required this.state});
  @override
  State<SuppliersView> createState() => _SuppliersViewState();
}

class _SuppliersViewState extends State<SuppliersView> {
  late final TextEditingController _search = TextEditingController(
    text: widget.state.supplierSearch,
  );
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load({String? afterId}) => context.read<AccessCubit>().openSuppliers(
    search: _search.text,
    afterId: afterId,
  );
  @override
  Widget build(BuildContext context) {
    final state = widget.state, page = state.suppliers!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(S.suppliers, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        if (['admin', 'manager'].contains(state.user?.role))
          FilledButton(
            onPressed: state.busy
                ? null
                : context.read<AccessCubit>().openSupplierForm,
            child: const Text(S.addSupplier),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          maxLength: 160,
          decoration: const InputDecoration(labelText: S.supplierSearch),
          onSubmitted: (_) => _load(),
        ),
        OutlinedButton(
          onPressed: state.busy ? null : _load,
          child: const Text(S.supplierFind),
        ),
        _error(context, state),
        if (page.items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.supplierEmpty),
          )
        else
          _scrollTable(
            const [
              DataColumn(label: Text(S.supplierName)),
              DataColumn(label: Text(S.supplierStatus)),
              DataColumn(label: Text(S.supplierAmount), numeric: true),
              DataColumn(label: Text(S.supplierId)),
              DataColumn(label: Text('')),
            ],
            [
              for (final item in page.items)
                DataRow(
                  cells: [
                    DataCell(SizedBox(width: 220, child: Text(item.name))),
                    DataCell(Text(_position(item))),
                    DataCell(Text(formatMoney(item.amountPaisa))),
                    _reference(item.id),
                    DataCell(
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => context.read<AccessCubit>().openSupplier(
                                item.id,
                              ),
                        child: const Text(S.supplierView),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              onPressed: state.busy ? null : _load,
              child: const Text(S.supplierFirst),
            ),
            if (page.nextId != null)
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => _load(afterId: page.nextId),
                child: const Text(S.supplierNext),
              ),
            TextButton(
              onPressed: state.busy
                  ? null
                  : context.read<AccessCubit>().showWorkspace,
              child: const Text(S.backWorkspace),
            ),
          ],
        ),
      ],
    );
  }
}

class SupplierReviewView extends StatelessWidget {
  final AccessState state;
  const SupplierReviewView({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    final r = state.supplierReview!, access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(r.supplier.name, style: Theme.of(context).textTheme.headlineSmall),
        SelectableText(r.supplier.id),
        Text('${S.supplierChecked}: ${r.checkedAt}'),
        _error(context, state),
        _balance(r.supplier),
        OutlinedButton(
          onPressed: state.busy
              ? null
              : () => access.openPurchaseSource(r.supplier.id),
          child: const Text(S.purchaseSourceAdd),
        ),
        OutlinedButton(
          onPressed: state.busy
              ? null
              : () => access.openSupplierOpening(r.supplier.id),
          child: const Text(S.supplierOpening),
        ),
        const Text(S.supplierBalanceHelp),
        const SizedBox(height: 20),
        Text(S.supplierLedger, style: Theme.of(context).textTheme.titleMedium),
        if (r.entries.isEmpty)
          const Text(S.supplierNoEntries)
        else
          _scrollTable(
            const [
              DataColumn(label: Text(S.supplierDate)),
              DataColumn(label: Text(S.supplierRole)),
              DataColumn(label: Text(S.supplierChanges), numeric: true),
              DataColumn(label: Text(S.supplierReference)),
              DataColumn(label: Text(S.supplierActor)),
            ],
            [
              for (final e in r.entries)
                DataRow(
                  cells: [
                    DataCell(Text(e.date)),
                    DataCell(Text(S.supplierEntryRole(e.role))),
                    DataCell(Text(formatMoney(e.amountPaisa))),
                    _reference(e.documentId),
                    DataCell(Text(e.actor)),
                  ],
                ),
            ],
          ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              onPressed: state.busy
                  ? null
                  : () => access.openSupplier(r.supplier.id),
              child: const Text(S.supplierLatest),
            ),
            if (r.nextEntryId != null)
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => access.openSupplier(
                        r.supplier.id,
                        entryAfterId: r.nextEntryId,
                        sourceAfterId: r.sourceAfterId,
                      ),
                child: const Text(S.supplierOlder),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(S.supplierSources, style: Theme.of(context).textTheme.titleMedium),
        const Text(S.supplierSourceHelp),
        if (r.purchases.isEmpty)
          const Text(S.supplierNoSources)
        else
          _scrollTable(
            const [
              DataColumn(label: Text(S.supplierDate)),
              DataColumn(label: Text(S.supplierProduct)),
              DataColumn(label: Text(S.supplierOrdered), numeric: true),
              DataColumn(label: Text(S.supplierAccepted), numeric: true),
              DataColumn(label: Text(S.supplierNotAccepted), numeric: true),
              DataColumn(label: Text(S.purchaseSourceBaseUnit)),
              DataColumn(label: Text(S.supplierAcceptedCost), numeric: true),
              DataColumn(label: Text('')),
            ],
            [
              for (final p in r.purchases)
                DataRow(
                  cells: [
                    DataCell(Text(p.date)),
                    DataCell(SizedBox(width: 160, child: Text(p.productName))),
                    DataCell(Text('${p.orderedBase}')),
                    DataCell(Text('${p.acceptedBase}')),
                    DataCell(Text('${p.notAcceptedBase}')),
                    DataCell(Text(p.baseUnit)),
                    DataCell(Text(formatMoney(p.acceptedCostPaisa))),
                    DataCell(
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => access.openSupplierPurchase(
                                r.supplier.id,
                                p.id,
                              ),
                        child: const Text(S.supplierViewReceipts),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        Wrap(
          spacing: 16,
          children: [
            if (r.nextSourceId != null)
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => access.openSupplier(
                        r.supplier.id,
                        entryAfterId: r.entryAfterId,
                        sourceAfterId: r.nextSourceId,
                      ),
                child: const Text(S.supplierOlderSources),
              ),
            TextButton(
              onPressed: state.busy
                  ? null
                  : () => access.openSuppliers(
                      search: state.supplierSearch,
                      afterId: state.supplierAfterId,
                    ),
              child: const Text(S.supplierBack),
            ),
          ],
        ),
      ],
    );
  }
}

class SupplierPurchaseView extends StatelessWidget {
  final AccessState state;
  const SupplierPurchaseView({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    final r = state.supplierPurchase!,
        p = r.purchase,
        access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          S.supplierReceipts,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(p.snapshot?.supplierName ?? r.supplier.name),
        Text(p.productName),
        if (p.snapshot == null) const Text(S.purchaseSourceLegacyUnit),
        if (p.snapshot case final snapshot?) ...[
          Text('${S.purchaseSourceReference}: ${snapshot.reference}'),
          _scrollTable(
            const [
              DataColumn(label: Text(S.supplierQuantity), numeric: true),
              DataColumn(label: Text(S.stockOpeningUnit)),
            ],
            [
              DataRow(
                cells: [
                  DataCell(Text(snapshot.quantityText)),
                  DataCell(Text(snapshot.unit)),
                ],
              ),
            ],
          ),
        ],
        SelectableText(p.id),
        Text('${S.supplierChecked}: ${r.checkedAt}'),
        _error(context, state),
        const SizedBox(height: 16),
        const Text(S.supplierSourceHelp),
        _scrollTable(
          const [
            DataColumn(label: Text(S.supplierOrdered), numeric: true),
            DataColumn(label: Text(S.supplierAccepted), numeric: true),
            DataColumn(label: Text(S.supplierNotAccepted), numeric: true),
            DataColumn(label: Text(S.purchaseSourceBaseUnit)),
          ],
          [
            DataRow(
              cells: [
                DataCell(Text('${p.orderedBase}')),
                DataCell(Text('${p.acceptedBase}')),
                DataCell(Text('${p.notAcceptedBase}')),
                DataCell(Text(p.baseUnit)),
              ],
            ),
          ],
        ),
        _scrollTable(
          const [
            DataColumn(label: Text(S.supplierSourceCost), numeric: true),
            DataColumn(label: Text(S.supplierAcceptedCost), numeric: true),
          ],
          [
            DataRow(
              cells: [
                DataCell(Text(formatMoney(p.totalCostPaisa))),
                DataCell(Text(formatMoney(p.acceptedCostPaisa))),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (r.receipts.isEmpty)
          const Text(S.supplierNoReceipts)
        else
          _scrollTable(
            const [
              DataColumn(label: Text(S.supplierDate)),
              DataColumn(label: Text(S.supplierQuantity), numeric: true),
              DataColumn(label: Text(S.purchaseSourceBaseUnit)),
              DataColumn(label: Text(S.supplierCost), numeric: true),
              DataColumn(label: Text(S.supplierReference)),
              DataColumn(label: Text(S.supplierActor)),
            ],
            [
              for (final receipt in r.receipts)
                DataRow(
                  cells: [
                    DataCell(Text(receipt.date)),
                    DataCell(Text('${receipt.quantityBase}')),
                    DataCell(Text(p.baseUnit)),
                    DataCell(Text(formatMoney(receipt.costPaisa))),
                    _reference(receipt.id),
                    DataCell(Text(receipt.actor)),
                  ],
                ),
            ],
          ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              onPressed: state.busy
                  ? null
                  : () => access.openSupplierPurchase(r.supplier.id, p.id),
              child: const Text(S.supplierLatestReceipts),
            ),
            if (r.nextId != null)
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => access.openSupplierPurchase(
                        r.supplier.id,
                        p.id,
                        afterId: r.nextId,
                      ),
                child: const Text(S.supplierOlderReceipts),
              ),
            TextButton(
              onPressed: state.busy
                  ? null
                  : () => access.openSupplier(
                      r.supplier.id,
                      entryAfterId: state.supplierReview?.entryAfterId,
                      sourceAfterId: state.supplierReview?.sourceAfterId,
                    ),
              child: const Text(S.supplierBackAccount),
            ),
          ],
        ),
      ],
    );
  }
}
