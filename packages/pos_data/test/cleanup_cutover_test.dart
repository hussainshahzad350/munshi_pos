import 'dart:io';
import 'dart:convert';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/recovery.dart';
import 'retention_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<String> failure(Future<Object?> Function() work) async {
  try {
    await work();
  } catch (error) {
    return error.toString();
  }
  throw StateError('Expected refusal');
}

Future<void> main() async {
  final root = Directory.current.createTempSync('synthetic_recovery_cutover_');
  try {
    final base = await cleanupBase(root);
    for (final boundary in [
      CleanupBoundary.intentSaved,
      CleanupBoundary.committed,
      CleanupBoundary.moved,
    ]) {
      final h = CleanupHarness(cloneCleanup(root, base, boundary.name));
      await h.start();
      try {
        final candidate = Directory('${root.path}/candidate-${boundary.name}');
        final before = await h.owner.backup(candidate);
        Future<String> financialState() => h.owner.use(
          (db) async => jsonEncode({
            for (final table in [
              'documents',
              'party_entries',
              'money_events',
              'stock_movements',
              'stock_balances',
              'recorded_earnings',
            ])
              table: (await db.customSelect('SELECT * FROM $table').get())
                  .map((row) => row.data)
                  .toList(),
          }),
        );
        final financialBefore = await financialState();
        final documentCount = await h.owner.use(
          (db) async =>
              (await db
                      .customSelect('SELECT count(*) n FROM documents')
                      .getSingle())
                  .read<int>('n'),
        );
        final plan = await h.cleanup.freeze(h.session, 2, 30);
        await failure(
          () => RetentionCleanup(
            h.local,
            now: cleanupAge,
            fault: (at) {
              if (at == boundary) throw StateError('Synthetic fault');
            },
          ).apply(h.session, plan, '468135'),
        );
        final pending = boundary != CleanupBoundary.moved;
        final restoreError = await failure(
          () => h.owner.restore(
            candidate,
            RestoreRequest(
              'restore-${boundary.name.toLowerCase()}',
              'admin',
              'Synthetic cutover test',
              before.databaseSha256,
            ),
          ),
        );
        equal(restoreError.contains('No live restore'), !pending);
        if (pending) equal(restoreError.contains('cleanup'), true);
        final repairError = await failure(
          () => h.owner.repair(
            candidate,
            RestoreRequest(
              'repair-${boundary.name.toLowerCase()}',
              'admin',
              'Synthetic cutover test',
              before.databaseSha256,
              repair: true,
            ),
          ),
        );
        equal(repairError.contains('No live restore'), !pending);
        if (pending) equal(repairError.contains('cleanup'), true);
        equal(
          Directory('${h.owner.home.path}/restore-pending').existsSync(),
          false,
        );
        equal(
          File('${h.owner.home.path}/repair-required.json').existsSync(),
          false,
        );
        final after = await h.owner.backup(
          Directory('${root.path}/after-${boundary.name}'),
        );
        // Only authentication/cleanup audit changed; posted financial history stays intact.
        equal(
          await h.owner.use(
            (db) async =>
                (await db
                        .customSelect('SELECT count(*) n FROM documents')
                        .getSingle())
                    .read<int>('n'),
          ),
          documentCount,
        );
        equal(after.values['schemaVersion'], before.values['schemaVersion']);
        equal(await financialState(), financialBefore);
        await h.cleanup.recover();
        final resolved = await failure(
          () => h.owner.restore(
            candidate,
            RestoreRequest(
              'resolved-${boundary.name.toLowerCase()}',
              'admin',
              'Synthetic resolved cutover',
              before.databaseSha256,
            ),
          ),
        );
        // A completed retirement is independently attested before authority.
        equal(resolved.contains('No live restore'), true);
        if (boundary != CleanupBoundary.committed) {
          final result = File(
            '${h.owner.home.path}/local-backups/retention/${plan.id}/result.json',
          );
          final original = result.readAsStringSync();
          result.writeAsStringSync(
            jsonEncode({'fingerprint': 'wrong', 'outcome': 'rolledBack'}),
            flush: true,
          );
          final refused = await failure(
            () => h.owner.restore(
              candidate,
              RestoreRequest(
                'tampered-${boundary.name.toLowerCase()}',
                'admin',
                'Synthetic tampered terminal result',
                before.databaseSha256,
              ),
            ),
          );
          equal(refused.contains('Cleanup must be resolved'), true);
          equal(await financialState(), financialBefore);
          result.writeAsStringSync(original, flush: true);
        }
      } finally {
        await h.owner.dispose();
      }
    }
    print(
      'PASS: $checks actual cleanup/cutover assertions; unfinished and committed retirement block restore/repair before authority or cutover; rolled-back cleanup permits authority checks.',
    );
  } finally {
    final target = root.resolveSymbolicLinksSync();
    final workspace = Directory.current.resolveSymbolicLinksSync();
    if (!target.startsWith(
      '$workspace${Platform.pathSeparator}synthetic_recovery_cutover_',
    )) {
      throw StateError('Unexpected synthetic cleanup path');
    }
    root.deleteSync(recursive: true);
  }
}
