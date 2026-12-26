import 'dart:io';
import 'dart:convert';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'retention_fixture.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';
import 'crash_support.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_protected_crash_',
  );
  try {
    final base = await cleanupBase(root), h = CleanupHarness(base);
    await h.start();
    final candidate = Directory('${root.path}/selected');
    await h.owner.backup(candidate);
    final expected = await h.owner.use(
      (db) async => jsonEncode(
        (await db.customSelect('SELECT * FROM documents').get())
            .map((r) => r.data)
            .toList(),
      ),
    );
    await h.owner.use(
      (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
        requestId: 'after-selection',
        actor: 'admin',
        date: '2026-10-29',
        customerId: 'a',
        accountId: 'bank',
        tenderPaisa: 100,
        confirmed: true,
      ),
    );
    final original = await h.owner.use(
      (db) async => jsonEncode(
        (await db.customSelect('SELECT * FROM documents').get())
            .map((r) => r.data)
            .toList(),
      ),
    );
    await h.owner.dispose();
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/protected_restore_worker.dart',
      extraFiles: [
        'test/account_fixture.dart',
        'test/shop_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    var cases = 0;
    for (final point in [
      'candidateValidated',
      'intentSaved',
      'previousMoved',
      'candidateInstalled',
      'committed',
    ]) {
      final home = cloneCleanup(root, base, point);
      final child = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/protected_restore_worker.dart',
        home.path,
        candidate.path,
        point,
      ], workingDirectory: worker.path);
      equal(child.exitCode, 70);
      final owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async =>
            throw StateError('Unprotected restore denied'),
      );
      final runtime = AuthRuntime();
      await owner.start();
      try {
        final session = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        final service = ProtectedRestore(owner, runtime),
            reviews = await service.reviews(session);
        equal(reviews.length, 1);
        final review = reviews.single,
            completed = await service.outcome(session, review);
        if (point == 'candidateValidated') {
          equal(completed, null);
          var refused = false;
          try {
            await service.apply(session, review, '468135');
          } catch (_) {
            refused = true;
          }
          equal(refused, true);
        } else {
          equal(
            completed!.outcome,
            point == 'committed'
                ? RestoreOutcome.installed
                : RestoreOutcome.rolledBack,
          );
          equal(
            (await service.apply(session, review, '000000')).outcome,
            completed.outcome,
          );
        }
        equal(
          await owner.use(
            (db) async => jsonEncode(
              (await db.customSelect('SELECT * FROM documents').get())
                  .map((r) => r.data)
                  .toList(),
            ),
          ),
          point == 'committed' ? expected : original,
        );
        if (point != 'committed') {
          final fresh = await service.freeze(
            session,
            candidate,
            'Synthetic explicit new review after interruption',
          );
          equal(
            (await service.apply(session, fresh, '468135')).outcome,
            RestoreOutcome.installed,
          );
        }
        final current = await owner.use(
          (db) => Authentication(db, runtime).login('owner', '468135'),
        );
        final active = (await service.reviews(current)).last;
        // Find the installed review independently of directory enumeration order.
        RestoreReview installed = active;
        for (final item in await service.reviews(current)) {
          if ((await service.outcome(current, item))?.outcome ==
              RestoreOutcome.installed)
            installed = item;
        }
        await owner.use(
          (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
            requestId: 'after-restart',
            actor: 'admin',
            date: '2026-10-29',
            customerId: 'a',
            accountId: 'bank',
            tenderPaisa: 100,
            confirmed: true,
          ),
        );
        equal(
          (await service.apply(current, installed, '000000')).outcome,
          RestoreOutcome.installed,
        );
        equal(
          await owner.use(
            (db) async =>
                (await db
                        .customSelect(
                          "SELECT count(*) n FROM requests WHERE id='after-restart'",
                        )
                        .getSingle())
                    .read<int>('n'),
          ),
          1,
        );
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
      cases++;
    }
    print(
      'PASS: $checks actual protected restore restart assertions / $cases real process exits; consumed pre-intent reviews cannot resume, cutover rollback/commit resolves once, fresh reviews restore and retries retain later payments.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
