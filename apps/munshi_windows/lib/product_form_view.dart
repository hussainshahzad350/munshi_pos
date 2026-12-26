import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_core/product_templates.dart';
import 'access_cubit.dart';
import 'strings.dart';

class ProductFormView extends StatefulWidget {
  final AccessState state;
  const ProductFormView({super.key, required this.state});
  @override
  State<ProductFormView> createState() => _ProductFormViewState();
}

class _ProductFormViewState extends State<ProductFormView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  String? _unit;
  String? _templateId, _selection, _proposal;
  int _unitRevision = 0;
  String _request = 'product-${secureHex(16)}';
  String? _previousPending;
  @override
  void didUpdateWidget(covariant ProductFormView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_previousPending != null &&
        widget.state.product == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _request = 'product-${secureHex(16)}';
      _name.clear();
      _unit = null;
      _templateId = _selection = _proposal = null;
      _unitRevision++;
    }
    _previousPending = widget.state.product?.command.requestId;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    if (widget.state.busy ||
        _proposal != null ||
        !_form.currentState!.validate())
      return;
    await context.read<AccessCubit>().stageProduct(
      ProductCommand(
        _request,
        _name.text,
        _unit!,
        templateId: _templateId,
        templateRevision: _templateId == null ? null : 1,
      ),
    );
  }

  void _applyTemplate(bool useSuggestion) {
    final template = ProductTemplate.find(_proposal!, 1);
    final draft = template.apply(
      ProductIdentityDraft(_name.text, _unit),
      useSuggestion: useSuggestion,
    );
    setState(() {
      _unit = draft.baseUnit;
      _templateId = template.id;
      _proposal = null;
      _unitRevision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state, pending = state.product;
    final access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          pending?.saved == true
              ? S.productSaved
              : pending == null
              ? S.addProduct
              : S.reviewProduct,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text(
          pending?.saved == true ? S.productSavedHelp : S.productIdentityOnly,
        ),
        const SizedBox(height: 16),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              S.productFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (pending == null)
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExpansionTile(
                  key: ValueKey('template-options-$_request'),
                  title: const Text(S.optionalTemplate),
                  children: [
                    const Text(S.templateHelp),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('template-selection-$_selection-$_request'),
                      initialValue: _selection ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: S.template),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text(S.noTemplate),
                        ),
                        for (final template in ProductTemplate.kiryana)
                          DropdownMenuItem(
                            value: template.id,
                            child: Text(S.templateName(template.id)),
                          ),
                      ],
                      onChanged: widget.state.busy
                          ? null
                          : (value) => setState(() {
                              _selection = value!.isEmpty ? null : value;
                              _proposal = _selection;
                              if (_selection == null) _templateId = null;
                            }),
                    ),
                  ],
                ),
                if (_proposal != null) ...[
                  Text(
                    '${S.baseUnit}: ${ProductTemplate.find(_proposal!, 1).suggestedBaseUnit}',
                  ),
                  const Text(S.templateChoice),
                  Wrap(
                    spacing: 12,
                    children: [
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => _applyTemplate(true),
                        child: const Text(S.useTemplateUnit),
                      ),
                      TextButton(
                        onPressed: state.busy || _unit == null
                            ? null
                            : () => _applyTemplate(false),
                        child: const Text(S.keepTemplateUnit),
                      ),
                      TextButton(
                        onPressed: state.busy
                            ? null
                            : () => setState(() {
                                _selection = _templateId;
                                _proposal = null;
                              }),
                        child: const Text(S.dismissTemplate),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('product-name'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: S.productName),
                  maxLength: 160,
                  validator: (value) {
                    final name = (value ?? '').trim();
                    return name.isEmpty ||
                            name.length > 160 ||
                            name.contains(RegExp(r'[\x00-\x1f\x7f]'))
                        ? S.productNameInvalid
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('product-unit-$_request-$_unitRevision'),
                  initialValue: _unit,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: S.productUnit),
                  items: const [
                    DropdownMenuItem(value: 'pc', child: Text(S.productPieces)),
                    DropdownMenuItem(value: 'g', child: Text(S.productWeight)),
                    DropdownMenuItem(value: 'ml', child: Text(S.productVolume)),
                  ],
                  onChanged: state.busy
                      ? null
                      : (value) => setState(() => _unit = value),
                  validator: (value) =>
                      value == null ? S.productUnitRequired : null,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: state.busy || _proposal != null ? null : _review,
                  child: const Text(S.reviewProduct),
                ),
              ],
            ),
          ),
        if (pending != null) ...[
          SelectableText(pending.command.name),
          const SizedBox(height: 12),
          Text('${S.baseUnit}: ${pending.command.baseUnit}'),
          if (pending.command.templateId != null)
            Text(
              '${S.templateReference}: ${S.templateName(pending.command.templateId!)}',
            ),
          const SizedBox(height: 24),
          if (!pending.saved)
            FilledButton(
              onPressed: state.busy ? null : access.saveProduct,
              child: const Text(S.saveProduct),
            ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: state.busy ? null : access.dismissProduct,
            child: Text(pending.saved ? S.productDone : S.cancelProduct),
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
