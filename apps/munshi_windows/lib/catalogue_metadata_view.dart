import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'access_cubit.dart';
import 'strings.dart';

class CatalogueMetadataView extends StatefulWidget {
  final AccessState state;
  const CatalogueMetadataView({super.key, required this.state});
  @override
  State<CatalogueMetadataView> createState() => _CatalogueMetadataViewState();
}

class _CatalogueMetadataViewState extends State<CatalogueMetadataView> {
  final _form = GlobalKey<FormState>();
  final _value = TextEditingController();
  String _kind = 'category', _request = 'catalogue-${secureHex(16)}';
  String? _category, _previous;
  @override
  void didUpdateWidget(covariant CatalogueMetadataView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final flow = widget.state.metadata;
    if (_previous != null &&
        flow?.review == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _value.clear();
      _category = null;
      _kind = 'category';
      _request = 'catalogue-${secureHex(16)}';
    }
    _previous = flow?.review?.command.requestId;
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final product = widget.state.metadata!.product;
    await context.read<AccessCubit>().stageMetadata(
      CatalogueCommand(
        _request,
        _kind,
        _kind == 'group'
            ? _category!
            : _kind == 'category'
            ? _value.text.trim()
            : _value.text,
        productId: _kind == 'category' ? null : product!.id,
      ),
    );
  }

  String _action(String kind) => switch (kind) {
    'category' => S.createCategory,
    'group' => S.assignCategory,
    _ => S.linkBarcode,
  };
  @override
  Widget build(BuildContext context) {
    final state = widget.state, flow = state.metadata!, review = flow.review;
    final access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          review?.saved == true
              ? S.metadataSaved
              : review == null
              ? S.catalogueMetadata
              : S.metadataReview,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        if (review == null) const Text(S.metadataHelp),
        if (flow.product != null) ...[
          Text(flow.product!.name),
          Text('${S.baseUnit}: ${flow.product!.baseUnit}'),
          if (review == null) ...[
            Text(flow.details?.category ?? S.noCategory),
            Text(
              flow.details?.barcodes.isNotEmpty == true
                  ? flow.details!.barcodes.join(', ')
                  : S.noBarcodes,
            ),
          ],
        ],
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              S.metadataFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        if (review == null)
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  decoration: const InputDecoration(
                    labelText: S.metadataAction,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'category',
                      child: Text(S.createCategory),
                    ),
                    if (flow.product != null && flow.details?.category == null)
                      const DropdownMenuItem(
                        value: 'group',
                        child: Text(S.assignCategory),
                      ),
                    if (flow.product != null)
                      const DropdownMenuItem(
                        value: 'barcode',
                        child: Text(S.linkBarcode),
                      ),
                  ],
                  onChanged: state.busy
                      ? null
                      : (value) => setState(() {
                          _kind = value!;
                          _value.clear();
                          _category = null;
                        }),
                ),
                const SizedBox(height: 12),
                if (_kind == 'group')
                  DropdownButtonFormField<String>(
                    key: ValueKey('metadata-category-$_request'),
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: S.category),
                    items: [
                      for (final category in flow.categories)
                        DropdownMenuItem(
                          value: category.id,
                          child: Text(category.name),
                        ),
                    ],
                    onChanged: state.busy
                        ? null
                        : (value) => setState(() => _category = value),
                    validator: (value) =>
                        value == null ? S.categoryRequired : null,
                  )
                else
                  TextFormField(
                    key: const ValueKey('metadata-value'),
                    controller: _value,
                    maxLength: _kind == 'barcode' ? 128 : 160,
                    decoration: InputDecoration(
                      labelText: _kind == 'barcode'
                          ? S.barcode
                          : S.categoryName,
                    ),
                    validator: (value) {
                      final text = value ?? '';
                      if (_kind == 'barcode')
                        return RegExp(r'^[!-~]{1,128}$').hasMatch(text)
                            ? null
                            : S.barcodeInvalid;
                      return text.trim().isEmpty ||
                              text.trim().length > 160 ||
                              text.contains(RegExp(r'[\x00-\x1f\x7f]'))
                          ? S.productNameInvalid
                          : null;
                    },
                  ),
                if (_kind == 'barcode') const Text(S.barcodeHelp),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: state.busy ? null : _review,
                  child: const Text(S.metadataReview),
                ),
              ],
            ),
          ),
        if (review != null) ...[
          Text(_action(review.command.kind)),
          const SizedBox(height: 12),
          SelectableText(review.displayValue),
          const SizedBox(height: 20),
          if (!review.saved)
            FilledButton(
              onPressed: state.busy ? null : access.applyMetadata,
              child: const Text(S.metadataConfirm),
            ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: state.busy ? null : access.dismissMetadata,
            child: Text(review.saved ? S.metadataDone : S.metadataCancel),
          ),
        ],
        const SizedBox(height: 12),
        TextButton(
          onPressed: state.busy ? null : () => access.openCatalogue(),
          child: const Text(S.products),
        ),
      ],
    );
  }
}
