import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pos_data/credentials.dart';
import 'package:pos_data/supplier_creation.dart';
import 'access_cubit.dart';
import 'strings.dart';

class SupplierFormView extends StatefulWidget {
  final AccessState state;
  const SupplierFormView({super.key, required this.state});
  @override
  State<SupplierFormView> createState() => _SupplierFormViewState();
}

class _SupplierFormViewState extends State<SupplierFormView> {
  final _form = GlobalKey<FormState>(), _name = TextEditingController();
  String _request = 'supplier-${secureHex(16)}';
  String? _previous;
  @override
  void didUpdateWidget(covariant SupplierFormView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pending = widget.state.supplierDraft;
    if (_previous != null &&
        pending == null &&
        !widget.state.busy &&
        widget.state.error == null) {
      _name.clear();
      _request = 'supplier-${secureHex(16)}';
    }
    _previous = pending?.command.requestId;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _review() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    await context.read<AccessCubit>().stageSupplier(
      SupplierCommand(_request, _name.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state,
        pending = state.supplierDraft,
        access = context.read<AccessCubit>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          pending?.saved == true
              ? S.supplierSaved
              : pending == null
              ? S.addSupplier
              : S.supplierReviewName,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text(
          pending?.saved == true ? S.supplierSavedHelp : S.supplierIdentityOnly,
        ),
        const SizedBox(height: 16),
        if (state.error != null)
          Text(
            S.supplierCreateFailed,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (pending == null)
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  maxLength: 160,
                  decoration: const InputDecoration(
                    labelText: S.supplierCreateName,
                  ),
                  onFieldSubmitted: (_) => _review(),
                  validator: (v) {
                    try {
                      SupplierCommand(_request, v ?? '');
                      return null;
                    } catch (_) {
                      return S.supplierNameRequired;
                    }
                  },
                ),
                FilledButton(
                  onPressed: state.busy ? null : _review,
                  child: const Text(S.supplierReviewName),
                ),
              ],
            ),
          )
        else ...[
          Text(
            pending.command.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          SelectableText(pending.command.supplierId),
          const SizedBox(height: 20),
          if (!pending.saved)
            FilledButton(
              onPressed: state.busy ? null : access.saveSupplier,
              child: const Text(S.supplierConfirmCreate),
            ),
          TextButton(
            onPressed: state.busy ? null : access.dismissSupplier,
            child: Text(
              pending.saved ? S.supplierCreateDone : S.supplierCreateCancel,
            ),
          ),
        ],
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
    );
  }
}
