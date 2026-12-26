import 'dart:io';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/authentication.dart';
import 'retention_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_cleanup_crash_',
  );
  var cases = 0, exits = 0;
  try {
    final base = await cleanupBase(root),
        worker = await prepareCrashWorker(
          root,
          workerFile: 'test/retention_cleanup_worker.dart',
          extraFiles: [
            'test/retention_fixture.dart',
            'test/account_fixture.dart',
            'test/shop_fixture.dart',
            'test/auth_fixture.dart',
            'test/recovery_fixture.dart',
          ],
        );
    Future<void> crash(Directory home, String point) async {
      final child = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/retention_cleanup_worker.dart',
        home.path,
        point,
      ], workingDirectory: worker.path);
      if (child.exitCode != 70)
        throw StateError(
          'Wrong cleanup crash $point: ${child.exitCode} ${child.stdout} ${child.stderr}',
        );
      exits++;
    }

    for (final phase in CleanupBoundary.values) {
      final home = cloneCleanup(root, base, phase.name);
      await crash(home, phase.name);
      if (phase == CleanupBoundary.moved) await crash(home, 'rollback');
      final h = CleanupHarness(home);
      try {
        await h.start();
        final committed = phase.index >= CleanupBoundary.committed.index;
        if (h.snapshots != (committed ? 2 : 4))
          throw StateError('Unsafe cleanup recovery ${phase.name}');
        final status = await h.local.status(h.session);
        if (status.verifiedCount != (committed ? 2 : 4) ||
            status.failedCount != 0)
          throw StateError('False backup status');
        await h.cleanup.recover();
        if (h.snapshots != (committed ? 2 : 4))
          throw StateError('Recovery replay changed files');
        await h.owner.use((db) async {
          if ((await db.customSelect('SELECT * FROM auth_reconciliation').get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty)
            throw StateError('Cleanup damaged integrity');
          if ((await db
                      .customSelect(
                        "SELECT count(*) AS n FROM auth_events WHERE action='retention_completed'",
                      )
                      .getSingle())
                  .read<int>('n') !=
              (committed ? 1 : 0))
            throw StateError('Cleanup outcome duplication');
          final current = Authentication(db, h.runtime);
          if ((await current.current(h.session)).role != 'admin')
            throw StateError('Recovery changed access');
        });
      } finally {
        await h.owner.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual local-cleanup crash scenarios / $exits real process exits, including interrupted rollback; before-commit restores all copies, committed partial purges finish once, backup status and immutable outcomes reconcile.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
