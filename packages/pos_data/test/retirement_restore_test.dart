import 'dart:io';
import 'dart:convert';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'account_fixture.dart';
import 'retention_fixture.dart';
import 'recovery_fixture.dart';
import 'crash_support.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(Future<Object?> Function() work, {String? message}) async {
  var rejected = false;
  try {
    await work();
  } catch (error) {
    if (message != null && !error.toString().contains(message)) rethrow;
    rejected = true;
  }
  equal(rejected, true);
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_retirement_',
  );
  try {
    final base = await cleanupBase(root);
    final h = CleanupHarness(base);
    await h.start();
    final candidate = Directory('${root.path}/pre-cleanup');
    final selected = await h.owner.backup(candidate);
    final expectedDocuments = await h.owner.use(
      (db) async => jsonEncode(
        (await db.customSelect('SELECT * FROM documents').get())
            .map((r) => r.data)
            .toList(),
      ),
    );
    await h.owner.use(
      (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
        requestId: 'after-candidate',
        actor: 'admin',
        date: '2026-10-29',
        customerId: 'a',
        accountId: 'bank',
        tenderPaisa: 100,
        confirmed: true,
      ),
    );
    final plan = await h.cleanup.freeze(h.session, 2, 30);
    await h.cleanup.apply(h.session, plan, '468135');
    final oldSession = h.session;
    await h.owner.dispose();
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/retirement_restore_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    var crashes = 0;
    for (final point in [
      'none',
      'staged',
      'published',
      'previousMoved',
      'candidateInstalled',
      'committed',
    ]) {
      final home = cloneCleanup(root, base, point);
      final child = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/retirement_restore_worker.dart',
        home.path,
        candidate.path,
        point,
      ], workingDirectory: worker.path);
      equal(child.exitCode, point == 'none' ? 0 : 70);
      if (point != 'none') crashes++;
      final runtime = AuthRuntime();
      var owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async {},
      );
      await owner.start();
      try {
        var request = RestoreRequest(
          'retirement-restore',
          'admin',
          'Synthetic reviewed pre-cleanup restore',
          selected.databaseSha256,
        );
        // Startup may roll back an interrupted uncommitted cutover. Its original
        // outcome is idempotent; a new review uses a different request identity.
        final result = await owner.restore(candidate, request);
        if (result.outcome != RestoreOutcome.installed) {
          request = RestoreRequest(
            'retirement-new-review',
            'admin',
            'Synthetic fresh review after rollback',
            selected.databaseSha256,
          );
          await owner.restore(candidate, request);
        }
        equal(
          await owner.use(
            (db) async => jsonEncode(
              (await db.customSelect('SELECT * FROM documents').get())
                  .map((r) => r.data)
                  .toList(),
            ),
          ),
          expectedDocuments,
        );
        equal(
          await owner.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT count(*) n FROM auth_requests WHERE action='retention_retired'",
                        )
                        .getSingle())
                    .read<int>('n'),
          ),
          0,
        );
        var token = await owner.use((db) async {
          final auth = Authentication(db, runtime);
          await rejects(() => auth.current(oldSession));
          return auth.login('owner', '468135');
        });
        final local = LocalBackups(owner, runtime);
        final status = await local.status(token);
        equal(status.verifiedCount, 2);
        equal(status.failedCount, 0);
        await rejects(() => local.create(token, 'backup-0'));
        await RetentionCleanup(local).recover();
        equal((await local.status(token)).verifiedCount, 2);
        await owner.use(
          (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
            requestId: 'after-restored',
            actor: 'admin',
            date: '2026-10-29',
            customerId: 'a',
            accountId: 'bank',
            tenderPaisa: 100,
            confirmed: true,
          ),
        );
        equal(
          (await owner.restore(
            Directory('${root.path}/absent'),
            request,
          )).outcome,
          RestoreOutcome.installed,
        );
        equal(
          await owner.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT count(*) n FROM requests WHERE id='after-restored'",
                        )
                        .getSingle())
                    .read<int>('n'),
          ),
          1,
        );
        await owner.use(
          (db) => rejects(() => Authentication(db, runtime).current(token)),
        );
        token = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        final receipt = File(
          '${home.path}/local-backups/retention/${plan.id}/inventory.json',
        );
        final original = receipt.readAsStringSync();
        receipt.writeAsStringSync('{}', flush: true);
        await rejects(() => local.status(token), message:'provenance mismatch');
        await rejects(() => owner.restore(candidate, request), message:'provenance mismatch');
        receipt.writeAsStringSync(original, flush: true);
        equal((await local.status(token)).verifiedCount, 2);
        await owner.use((db) async {
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          equal(
            (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                .length,
            0,
          );
        });
      } finally {
        await owner.dispose();
      }
      // The external provenance also survives a second application restart.
      owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async {},
      );
      await owner.start();
      try {
        final token = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        equal(
          (await LocalBackups(owner, runtime).status(token)).verifiedCount,
          2,
        );
        equal(
          Directory('${home.path}/local-backups/snapshots').listSync().length,
          2,
        );
      } finally {
        await owner.dispose();
      }
    }
    print(
      'PASS: $checks actual retirement/restore assertions; $crashes real process exits, pre-cleanup restore, rollback/new-review/retry, retired inventory and stale-session rejection across restart.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
