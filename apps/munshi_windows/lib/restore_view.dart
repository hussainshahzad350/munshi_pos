import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'access_cubit.dart';
import 'strings.dart';

class RestoreView extends StatefulWidget {
  final AccessState state;
  const RestoreView({super.key, required this.state});
  @override
  State<RestoreView> createState() => _RestoreViewState();
}

class _RestoreViewState extends State<RestoreView> {
  final _form = GlobalKey<FormState>(), _pinForm = GlobalKey<FormState>();
  final _path = TextEditingController(),
      _reason = TextEditingController(),
      _pin = TextEditingController();
  @override
  void dispose() {
    _path.dispose();
    _reason.dispose();
    _pin.dispose();
    super.dispose();
  }

  void _review() {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    context.read<AccessCubit>().reviewRestore(_path.text, _reason.text);
  }

  void _apply() {
    if (widget.state.busy || !_pinForm.currentState!.validate()) return;
    final pin = _pin.text;
    _pin.clear();
    context.read<AccessCubit>().applyRestore(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state,
        flow = state.restoreFlow!,
        review = flow.review,
        access = context.read<AccessCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(S.restore, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(S.restoreConsequences),
        const SizedBox(height: 16),
        if (state.error != null) ...[
          Text(
            S.message(state.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        if (review == null)
          Form(
            key: _form,
            child: Column(
              children: [
                TextFormField(
                  key: const ValueKey('restore-path'),
                  controller: _path,
                  enabled: !state.busy,
                  decoration: const InputDecoration(labelText: S.restoreFolder),
                  validator: (v) => v == null || !Directory(v.trim()).isAbsolute
                      ? S.restoreFolder
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('restore-reason'),
                  controller: _reason,
                  enabled: !state.busy,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: S.restoreReason),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? S.restoreReason : null,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: state.busy ? null : _review,
                  child: Text(state.busy ? S.working : S.restoreReview),
                ),
              ],
            ),
          )
        else ...[
          const Text(S.restoreFolder),
          SelectableText(review.candidatePath),
          const SizedBox(height: 12),
          const Text(S.restoreCreated),
          Text('${review.data['backupCreatedUtc'] ?? S.externalNever}'),
          const SizedBox(height: 12),
          const Text(S.restoreHash),
          SelectableText(review.databaseHash),
          const SizedBox(height: 12),
          const Text(S.restoreReason),
          Text(review.reason),
          const SizedBox(height: 20),
          Form(
            key: _pinForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const ValueKey('restore-pin'),
                  controller: _pin,
                  enabled: !state.busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                  decoration: const InputDecoration(labelText: S.restorePin),
                  validator: (v) =>
                      v == null || v.length < 6 ? S.invalidPin : null,
                  onFieldSubmitted: (_) => _apply(),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: state.busy ? null : _apply,
                  child: Text(state.busy ? S.working : S.restoreConfirm),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: state.busy ? null : access.openRestore,
            child: const Text(S.restoreReview),
          ),
        ],
        if (flow.history.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            S.restoreHistory,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final entry in flow.history) ...[
            const Divider(),
            Text(entry.review.reason),
            SelectableText(entry.review.candidatePath),
            Text(
              entry.result == null
                  ? S.restoreUnposted
                  : entry.result!.outcome.name == 'installed'
                  ? S.restoreInstalled
                  : S.restoreRolledBack,
            ),
          ],
        ],
        const SizedBox(height: 16),
        const Text(S.restoreRepairOff),
        TextButton(
          onPressed: state.busy ? null : access.openBackups,
          child: const Text(S.backups),
        ),
      ],
    );
  }
}
