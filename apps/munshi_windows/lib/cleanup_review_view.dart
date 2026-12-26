import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'access_cubit.dart';
import 'strings.dart';

class CleanupReviewView extends StatefulWidget {
  final AccessState state;
  const CleanupReviewView({super.key, required this.state});
  @override
  State<CleanupReviewView> createState() => _CleanupReviewViewState();
}

class _CleanupReviewViewState extends State<CleanupReviewView> {
  final _form = GlobalKey<FormState>(), _pin = TextEditingController();
  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.state.busy || !_form.currentState!.validate()) return;
    final pin = _pin.text;
    _pin.clear();
    await context.read<AccessCubit>().applyCleanup(pin);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state,
        access = context.read<AccessCubit>(),
        plan = widget.state.cleanupPlan!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(S.cleanupReview, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (state.cleanupResult != null) ...[
          const Text(S.cleanupDone),
          const SizedBox(height: 12),
          Text(S.cleanupCount(state.cleanupResult!.count)),
        ] else ...[
          const Text(S.cleanupIntro),
          const SizedBox(height: 16),
          Text(
            S.cleanupCount(plan.count),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            S.cleanupPolicy(
              plan.data['latest'] as int,
              plan.data['days'] as int,
            ),
          ),
          const SizedBox(height: 16),
          if (state.error != null) ...[
            Text(
              S.message(state.error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text(S.retentionBackup)),
                DataColumn(label: Text(S.retentionTime)),
              ],
              rows: [
                for (final row in plan.targets)
                  DataRow(
                    cells: [
                      DataCell(
                        Tooltip(
                          message: row['id'] as String,
                          child: Text((row['id'] as String).substring(0, 12)),
                        ),
                      ),
                      DataCell(
                        Text(
                          (row['verifiedUtc'] as String)
                              .replaceFirst('T', ' ')
                              .substring(0, 19),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Form(
            key: _form,
            child: TextFormField(
              key: const ValueKey('cleanup-pin'),
              controller: _pin,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enabled: !state.busy,
              decoration: const InputDecoration(labelText: S.pin),
              validator: (value) => RegExp(r'^\d{6,12}$').hasMatch(value ?? '')
                  ? null
                  : S.pinHelp,
              onFieldSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: state.busy ? null : _submit,
            child: Text(state.busy ? S.working : S.cleanupConfirm),
          ),
        ],
        const SizedBox(height: 16),
        TextButton(
          onPressed: state.busy ? null : access.openRetention,
          child: const Text(S.retention),
        ),
        TextButton(
          onPressed: state.busy ? null : access.openBackups,
          child: const Text(S.retentionBack),
        ),
      ],
    );
  }
}
