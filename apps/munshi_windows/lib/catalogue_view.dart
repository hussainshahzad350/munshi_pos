import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'access_cubit.dart';
import 'strings.dart';

class CatalogueView extends StatefulWidget {
  final AccessState state;
  const CatalogueView({super.key, required this.state});
  @override
  State<CatalogueView> createState() => _CatalogueViewState();
}

class _CatalogueViewState extends State<CatalogueView> {
  final _search = TextEditingController();
  String _applied = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({String? afterId}) async {
    if (widget.state.busy) return;
    final query = afterId == null ? _search.text : _applied;
    final access = context.read<AccessCubit>();
    await access.openCatalogue(search: query, afterId: afterId);
    if (mounted &&
        access.state.page == AccessPage.catalogue &&
        access.state.error == null) {
      _applied = query;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state, page = state.catalogue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.products, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(S.productIdentityOnly),
        if (['admin', 'manager'].contains(state.user?.role))
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: state.busy
                  ? null
                  : () => context.read<AccessCubit>().openMetadata(),
              child: const Text(S.catalogueMetadata),
            ),
          ),
        if (['admin', 'manager'].contains(state.user?.role))
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: state.busy
                  ? null
                  : context.read<AccessCubit>().openProduct,
              child: const Text(S.addProduct),
            ),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _search,
          maxLength: 160,
          decoration: const InputDecoration(labelText: S.productSearch),
          onSubmitted: (_) => _load(),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            onPressed: state.busy ? null : () => _load(),
            child: const Text(S.searchProducts),
          ),
        ),
        if (state.error != null)
          Text(
            S.catalogueFailed,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (page != null && page.items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(S.productEmpty),
          ),
        if (page != null && page.items.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text(S.productName)),
                const DataColumn(label: Text(S.baseUnit)),
                const DataColumn(label: Text(S.productId)),
                if (['admin', 'manager'].contains(state.user?.role))
                  const DataColumn(label: Text(S.manageProduct)),
              ],
              rows: [
                for (final item in page.items)
                  DataRow(
                    cells: [
                      DataCell(SizedBox(width: 360, child: Text(item.name))),
                      DataCell(Text(item.baseUnit)),
                      DataCell(Text(item.id)),
                      if (['admin', 'manager'].contains(state.user?.role))
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: state.busy
                                    ? null
                                    : () => context
                                          .read<AccessCubit>()
                                          .openMetadata(item),
                                child: const Text(S.manageProduct),
                              ),
                              TextButton(
                                onPressed: state.busy
                                    ? null
                                    : () => context
                                          .read<AccessCubit>()
                                          .openPrices(item),
                                child: const Text(S.savedPrices),
                              ),
                              TextButton(
                                onPressed: state.busy
                                    ? null
                                    : () => context
                                          .read<AccessCubit>()
                                          .openStock(item.id),
                                child: const Text(S.stockReview),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              onPressed: state.busy ? null : () => _load(),
              child: const Text(S.firstProducts),
            ),
            if (page?.nextId != null)
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => _load(afterId: page!.nextId),
                child: const Text(S.nextProducts),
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
