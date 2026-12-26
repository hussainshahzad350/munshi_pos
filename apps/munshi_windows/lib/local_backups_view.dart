import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'access_cubit.dart';
import 'strings.dart';

class LocalBackupsView extends StatelessWidget {
  final AccessState state;
  const LocalBackupsView({super.key, required this.state});
  @override
  Widget build(BuildContext context) {
    final access = context.read<AccessCubit>(), status = state.backups!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(S.backups, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(S.backupIntro),
        const SizedBox(height: 20),
        if (state.error != null) ...[
          Text(
            S.message(state.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 16),
        ],
        if (state.notice != null) ...[
          Text(S.message(state.notice!)),
          const SizedBox(height: 16),
        ],
        Text(
          status.lastVerifiedUtc == null ? S.backupNever : S.backupVerified,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (status.lastVerifiedUtc != null)
          SelectableText(status.lastVerifiedUtc!),
        const SizedBox(height: 16),
        if (status.lastAttemptUtc != null) ...[
          const Text(S.backupAttempt),
          Text(status.lastAttemptUtc!),
          if (!status.latestAttemptVerified)
            Text(
              S.backupIncomplete,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
        ],
        const Text(S.backupLocation),
        SelectableText(status.location),
        const SizedBox(height: 20),
        Text(
          state.external?.enabled == true
              ? S.externalUncertified
              : S.backupLocalOnly,
        ),
        const SizedBox(height: 16),
        _ScheduleEditor(state: state),
        _ExternalEditor(key: const ValueKey('external-editor'), state: state),
        TextButton(
          onPressed: state.busy ? null : access.openRetention,
          child: const Text(S.retention),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: state.busy ? null : access.createBackup,
          child: Text(state.busy ? S.working : S.backupCreate),
        ),
        TextButton(
          onPressed: state.busy ? null : access.openBackups,
          child: const Text(S.backupRefresh),
        ),
        if (state.error != null)
          TextButton(
            onPressed: state.busy ? null : access.newBackup,
            child: const Text(S.backupNew),
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: state.busy ? null : access.openRestore,
          child: const Text(S.restore),
        ),
        TextButton(
          onPressed: state.busy ? null : access.showWorkspace,
          child: const Text(S.backWorkspace),
        ),
      ],
    );
  }
}

class _ExternalEditor extends StatefulWidget {
  final AccessState state;
  const _ExternalEditor({super.key, required this.state});
  @override
  State<_ExternalEditor> createState() => _ExternalEditorState();
}

class _ExternalEditorState extends State<_ExternalEditor> {
  final _form = GlobalKey<FormState>(), _path = TextEditingController();
  bool enabled = false;
  void _load() {
    enabled = widget.state.external?.enabled ?? false;
    final destination = widget.state.external?.destination;
    _path.text = destination == null ? '' : Directory(destination).parent.path;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _ExternalEditor old) {
    super.didUpdateWidget(old);
    if (old.state.external?.revision != widget.state.external?.revision)
      _load();
  }

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state,
        access = context.read<AccessCubit>(),
        status = widget.state.external;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text(S.external),
      subtitle: Text(S.externalPhase(status?.phase ?? 'unconfigured')),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(S.externalHelp),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(S.externalEnable),
                value: enabled,
                onChanged: state.busy
                    ? null
                    : (v) => setState(() => enabled = v),
              ),
              TextFormField(
                key: const ValueKey('external-path'),
                controller: _path,
                enabled: !state.busy,
                decoration: const InputDecoration(
                  labelText: S.externalPath,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                validator: (v) =>
                    enabled &&
                        (v == null ||
                            v.trim().isEmpty ||
                            !Directory(v.trim()).isAbsolute)
                    ? S.required
                    : null,
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: state.busy
                    ? null
                    : () {
                        if (_form.currentState!.validate())
                          access.saveExternal(enabled, _path.text.trim());
                      },
                child: const Text(S.externalSave),
              ),
              if (status?.destination != null) ...[
                const SizedBox(height: 12),
                SelectableText(status!.destination!),
              ],
              if (status?.lastSuccessUtc != null) ...[
                const SizedBox(height: 12),
                const Text(S.externalLast),
                Text(status!.lastSuccessUtc!),
              ],
              const SizedBox(height: 12),
              const Text(S.externalQualification),
              const SizedBox(height: 12),
              if (status?.enabled == true)
                OutlinedButton(
                  onPressed: state.busy ? null : access.copyExternal,
                  child: const Text(S.externalCopy),
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScheduleEditor extends StatefulWidget {
  final AccessState state;
  const _ScheduleEditor({required this.state});
  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> {
  late bool enabled;
  late int minutes;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    enabled = widget.state.schedule?.enabled ?? false;
    minutes = widget.state.schedule?.intervalMinutes ?? 30;
  }

  @override
  void didUpdateWidget(covariant _ScheduleEditor old) {
    super.didUpdateWidget(old);
    if (old.state.schedule?.revision != widget.state.schedule?.revision)
      _load();
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.state.schedule, busy = widget.state.busy;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text(S.schedule),
      subtitle: Text(S.schedulePhase(status?.phase ?? 'unconfigured')),
      children: [
        const Text(S.scheduleHelp),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(S.scheduleEnable),
          value: enabled,
          onChanged: busy ? null : (value) => setState(() => enabled = value),
        ),
        DropdownButtonFormField<int>(
          key: ValueKey('schedule-interval-${status?.revision}'),
          initialValue: minutes,
          decoration: const InputDecoration(labelText: S.scheduleInterval),
          items: [
            for (final interval in [15, 30, 60, 240])
              DropdownMenuItem(value: interval, child: Text('$interval min')),
          ],
          onChanged: busy ? null : (value) => setState(() => minutes = value!),
        ),
        if (status?.nextDueUtc != null) ...[
          const SizedBox(height: 12),
          const Text(S.scheduleDue),
          Text(status!.nextDueUtc!),
        ],
        if (status?.lastSuccessUtc != null) ...[
          const SizedBox(height: 12),
          const Text(S.scheduleLast),
          Text(status!.lastSuccessUtc!),
        ],
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: busy
              ? null
              : () =>
                    context.read<AccessCubit>().saveSchedule(enabled, minutes),
          child: const Text(S.scheduleSave),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
