import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'access_cubit.dart';
import 'strings.dart';

class RetentionView extends StatefulWidget {
  final AccessState state;
  const RetentionView({super.key, required this.state});
  @override
  State<RetentionView> createState() => _RetentionViewState();
}

class _RetentionViewState extends State<RetentionView> {
  int latest = 7, days = 30;
  bool dirty = false;
  @override
  void didUpdateWidget(covariant RetentionView old) {
    super.didUpdateWidget(old);
    if (widget.state.retention != old.state.retention &&
        widget.state.retention != null)
      dirty = false;
  }

  @override
  Widget build(BuildContext context) {
    final access = context.read<AccessCubit>(),
        state = widget.state,
        report = dirty ? null : widget.state.retention;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(S.retention, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(S.retentionHelp),
        const SizedBox(height: 20),
        if (state.error != null) ...[
          Text(
            S.message(state.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 16),
        ],
        DropdownButtonFormField<int>(
          initialValue: latest,
          decoration: const InputDecoration(labelText: S.retentionLatest),
          items: [
            for (final value in [2, 3, 7, 14, 30])
              DropdownMenuItem(value: value, child: Text('$value')),
          ],
          onChanged: state.busy
              ? null
              : (value) => setState(() {
                  latest = value!;
                  dirty = true;
                }),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: days,
          decoration: const InputDecoration(labelText: S.retentionDays),
          items: [
            for (final value in [7, 14, 30, 90, 365])
              DropdownMenuItem(value: value, child: Text('$value')),
          ],
          onChanged: state.busy
              ? null
              : (value) => setState(() {
                  days = value!;
                  dirty = true;
                }),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: state.busy
              ? null
              : () => access.previewRetention(latest, days),
          child: Text(state.busy ? S.working : S.retentionGenerate),
        ),
        if (report != null) ...[
          const SizedBox(height: 20),
          Text(
            S.retentionSummary(
              report.candidates,
              report.keepLatest,
              report.keepDays,
            ),
          ),
          for (final notice in report.notices)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                S.retentionReasonText(notice),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 20,
              dataRowMinHeight: 56,
              dataRowMaxHeight: 80,
              columns: const [
                DataColumn(label: Text(S.retentionSource)),
                DataColumn(label: Text(S.retentionBackup)),
                DataColumn(label: Text(S.retentionTime)),
                DataColumn(label: Text(S.retentionResult)),
                DataColumn(label: Text(S.retentionReason)),
              ],
              rows: [
                for (final item in report.items)
                  DataRow(
                    cells: [
                      DataCell(
                        Text(switch (item.source) {
                          'local' => S.retentionLocal,
                          'external' => S.retentionExternal,
                          _ => S.retentionOperational,
                        }),
                      ),
                      DataCell(
                        Tooltip(
                          message: item.id,
                          child: SizedBox(
                            width: 110,
                            child: Text(
                              item.id.length == 64
                                  ? item.id.substring(0, 12)
                                  : item.id,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          item.verifiedUtc == null
                              ? S.retentionNotVerified
                              : item.verifiedUtc!
                                    .replaceFirst('T', ' ')
                                    .substring(0, 19),
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: 90,
                          child: Text(
                            item.candidate
                                ? S.retentionCandidate
                                : S.retentionKeep,
                          ),
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: 260,
                          child: Text(S.retentionReasonText(item.reason)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
        if (report != null &&
            report.items.any((e) => e.source == 'local' && e.candidate)) ...[
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: state.busy
                ? null
                : () =>
                      access.reviewCleanup(report.keepLatest, report.keepDays),
            child: const Text(S.cleanupReview),
          ),
        ],
        const SizedBox(height: 16),
        TextButton(
          onPressed: state.busy ? null : access.openBackups,
          child: const Text(S.retentionBack),
        ),
      ],
    );
  }
}
