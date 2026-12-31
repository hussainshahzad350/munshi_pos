import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../strings.dart';
import 'backup_cubit.dart';
import 'backup_repository.dart';

/// Offline SQLite Backup, Restore & Integrity Verification view (T15).
class BackupView extends StatefulWidget {
  final BackupRepository repository;
  final String actorId;

  const BackupView({
    super.key,
    required this.repository,
    required this.actorId,
  });

  @override
  State<BackupView> createState() => _BackupViewState();
}

class _BackupViewState extends State<BackupView> {
  late final BackupCubit _cubit;
  final _destinationController = TextEditingController();
  final _restorePathController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cubit = BackupCubit(widget.repository, actorId: widget.actorId);
    _cubit.load();
  }

  @override
  void dispose() {
    _destinationController.dispose();
    _restorePathController.dispose();
    _cubit.close();
    super.dispose();
  }

  Future<void> _confirmAndRestore(BuildContext context) async {
    final path = _restorePathController.text.trim();
    if (path.isEmpty) {
      await _cubit.restoreFromBackup(filePath: '');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          key: const ValueKey('backup-restore-confirm-dialog'),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: scheme.error),
              const SizedBox(width: 8),
              const Expanded(child: Text(S.backupRestoreConfirmTitle)),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(S.backupRestoreConfirmBody),
                const SizedBox(height: 12),
                Text(
                  'Selected file:',
                  style: Theme.of(dialogContext).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  path,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('backup-restore-cancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(S.backupRestoreCancel),
            ),
            FilledButton(
              key: const ValueKey('backup-restore-confirm'),
              style: FilledButton.styleFrom(backgroundColor: scheme.error),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(S.backupRestoreConfirmProceed),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      await _cubit.restoreFromBackup(filePath: path);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: BlocConsumer<BackupCubit, BackupState>(
        listener: (context, state) {
          if (_destinationController.text.isEmpty &&
              state.destinationPath.isNotEmpty) {
            _destinationController.text = state.destinationPath;
          }
          if (_restorePathController.text.isEmpty &&
              state.restorePath.isNotEmpty) {
            _restorePathController.text = state.restorePath;
          }
        },
        builder: (context, state) {
          final scheme = Theme.of(context).colorScheme;
          final lastBackup = state.displayLastBackup;
          final auditEntries = state.overview?.recentAuditEntries ?? const [];

          return Column(
            key: const ValueKey('backup-view'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                S.backupRestoreTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                S.backupRestoreHelp,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),

              if (state.notice != null) ...[
                _BannerCard(
                  key: const ValueKey('backup-notice-banner'),
                  icon: Icons.check_circle_outline,
                  color: const Color(0xFF0F5C4D),
                  message: state.notice!,
                ),
                const SizedBox(height: 12),
              ],
              if (state.error != null) ...[
                _BannerCard(
                  key: const ValueKey('backup-error-banner'),
                  icon: Icons.error_outline,
                  color: scheme.error,
                  message: state.error!,
                ),
                const SizedBox(height: 12),
              ],

              // Section 1: Last backup status & Create backup now
              _SectionCard(
                title: S.backupLastHeading,
                trailing: state.overview != null
                    ? Chip(
                        label: Text('Schema v${state.overview!.schemaVersion}'),
                        visualDensity: VisualDensity.compact,
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (lastBackup == null)
                      Text(
                        S.backupNoneYet,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      )
                    else
                      _LastBackupSummary(
                        record: lastBackup,
                        formattedSize: _formatBytes(lastBackup.bytes),
                      ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('backup-destination-input'),
                      controller: _destinationController,
                      enabled: !state.busy,
                      onChanged: _cubit.setDestinationPath,
                      decoration: const InputDecoration(
                        labelText: S.backupDestinationLabel,
                        hintText: r'e.g. D:\MunshiBackups',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('backup-create-button'),
                          onPressed: state.busy
                              ? null
                              : () => _cubit.createBackup(
                                  destinationDirectory:
                                      _destinationController.text,
                                ),
                          icon: state.busyAction == 'backup'
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.backup_outlined),
                          label: const Text(S.backupCreateAction),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Section 2: Standalone Integrity Verification
              _SectionCard(
                title: S.backupIntegrityHeading,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('backup-verify-live-button'),
                          onPressed: state.busy
                              ? null
                              : () => _cubit.verifyLiveDatabase(),
                          icon: state.busyAction == 'verify_live'
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.verified_user_outlined),
                          label: const Text(S.backupVerifyLiveAction),
                        ),
                      ],
                    ),
                    if (state.liveReport != null) ...[
                      const SizedBox(height: 12),
                      _IntegrityReportPanel(
                        key: const ValueKey('backup-live-report'),
                        report: state.liveReport!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Section 3: Restore from Backup
              _SectionCard(
                title: S.backupRestoreHeading,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('backup-restore-path-input'),
                      controller: _restorePathController,
                      enabled: !state.busy,
                      onChanged: _cubit.setRestorePath,
                      decoration: const InputDecoration(
                        labelText: S.backupRestorePathLabel,
                        hintText: r'e.g. D:\MunshiBackups\munshi_backup_2026-12-31_090000.db',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('backup-verify-file-button'),
                          onPressed: state.busy
                              ? null
                              : () => _cubit.verifyCandidateBackup(
                                  filePath: _restorePathController.text,
                                ),
                          icon: state.busyAction == 'verify_file'
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.fact_check_outlined),
                          label: const Text(S.backupVerifyFileAction),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('backup-restore-button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: scheme.error,
                          ),
                          onPressed: state.busy
                              ? null
                              : () => _confirmAndRestore(context),
                          icon: state.busyAction == 'restore'
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.restore),
                          label: const Text(S.backupRestoreAction),
                        ),
                      ],
                    ),
                    if (state.candidateReport != null) ...[
                      const SizedBox(height: 12),
                      _IntegrityReportPanel(
                        key: const ValueKey('backup-candidate-report'),
                        report: state.candidateReport!,
                      ),
                    ],
                    if (state.lastRestore != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Last restore completed (${state.lastRestore!.restoredAtUtc})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text('Source: ${state.lastRestore!.sourceFilename}'),
                            Text(
                              'Pre-restore safety snapshot: ${state.lastRestore!.safetySnapshotFilename}',
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      S.backupSafetyChecklistHeading,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const _ChecklistLine(S.backupSafetyCheckIntegrity),
                    const _ChecklistLine(S.backupSafetyCheckSchema),
                    const _ChecklistLine(S.backupSafetyCheckSha256),
                    const _ChecklistLine(S.backupSafetyCheckSnapshot),
                    const _ChecklistLine(S.backupSafetyCheckRollback),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Section 4: Recent backup/restore audit log entries
              _SectionCard(
                title: S.backupAuditHeading,
                child: auditEntries.isEmpty
                    ? Text(
                        S.backupAuditEmpty,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      )
                    : Column(
                        children: [
                          for (final entry in auditEntries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    entry.action == 'backup_restored'
                                        ? Icons.restore
                                        : Icons.backup_outlined,
                                    size: 18,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${entry.action} · ${entry.timestampUtc}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          entry.reason,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                        Text(
                                          'Actor: ${entry.actorId}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String message;

  const _BannerCard({
    super.key,
    required this.icon,
    required this.color,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _LastBackupSummary extends StatelessWidget {
  final BackupManifestRecord record;
  final String formattedSize;

  const _LastBackupSummary({
    required this.record,
    required this.formattedSize,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shortSha = record.sha256Hex.length >= 16
        ? '${record.sha256Hex.substring(0, 16)}…'
        : record.sha256Hex;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          record.filename,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          'Created: ${record.createdAtUtc} · Size: $formattedSize · Schema v${record.schemaVersion}',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
        Text(
          'SHA-256: $shortSha · Actor: ${record.actorId}',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _IntegrityReportPanel extends StatelessWidget {
  final IntegrityReport report;

  const _IntegrityReportPanel({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = report.passed
        ? const Color(0xFF0F5C4D)
        : scheme.error;
    final badgeText = report.passed ? 'PASS' : 'FAIL';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: statusColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${report.targetLabel} · Schema v${report.schemaVersion} '
                  '(max v${report.maxSupportedSchemaVersion})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'PRAGMA integrity_check: ${report.integrityOk ? 'ok' : 'FAILED (${report.integrityErrors.join('; ')})'}',
            style: const TextStyle(fontSize: 13),
          ),
          Text(
            'PRAGMA foreign_key_check: ${report.foreignKeysOk ? '0 violations' : 'FAILED (${report.foreignKeyErrors.join('; ')})'}',
            style: const TextStyle(fontSize: 13),
          ),
          Text(
            'Reconciliation views (${report.checkedViews.length} checked): '
            '${report.totalReconciliationMismatches} mismatches',
            style: const TextStyle(fontSize: 13),
          ),
          if (report.checksumStatus != null) ...[
            const SizedBox(height: 4),
            Text(
              switch (report.checksumStatus!) {
                ChecksumStatus.valid => 'SHA-256 sidecar: VALID',
                ChecksumStatus.missing =>
                  'SHA-256 sidecar: MISSING (warning — cannot verify tamper resistance)',
                ChecksumStatus.mismatch =>
                  'SHA-256 sidecar: MISMATCH (expected ${report.expectedSha256}, actual ${report.actualSha256})',
              },
              style: TextStyle(
                fontSize: 13,
                fontWeight: report.checksumStatus == ChecksumStatus.valid
                    ? FontWeight.normal
                    : FontWeight.w600,
                color: switch (report.checksumStatus!) {
                  ChecksumStatus.valid => scheme.onSurface,
                  ChecksumStatus.missing => const Color(0xFF9A6700),
                  ChecksumStatus.mismatch => scheme.error,
                },
              ),
            ),
          ],
          if (report.openError != null) ...[
            const SizedBox(height: 4),
            Text(
              'Error: ${report.openError}',
              style: TextStyle(color: scheme.error, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _ChecklistLine extends StatelessWidget {
  final String text;

  const _ChecklistLine(this.text);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
