import 'dart:io';
import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'retention_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(
  Future<Object?> Function() action, {
  String? message,
}) async {
  var failed = false;
  try {
    await action();
  } catch (error) {
    if (message != null && !error.toString().contains(message)) rethrow;
    failed = true;
  }
  equal(failed, true);
}

Future<String> documents(CleanupHarness h) => h.owner.use(
  (db) async => jsonEncode(
    (await db.customSelect('SELECT * FROM documents').get())
        .map((row) => row.data)
        .toList(),
  ),
);
Future<void> collect(CleanupHarness h, String id) => h.owner.use(
  (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
    requestId: id,
    actor: 'admin',
    date: '2026-10-29',
    customerId: 'a',
    accountId: 'bank',
    tenderPaisa: 100,
    confirmed: true,
  ),
);
Future<String> login(CleanupHarness h) =>
    h.owner.use((db) => Authentication(db, h.runtime).login('owner', '468135'));

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_protected_restore_',
  );
  try {
    final base = await cleanupBase(root);
    for (final scenario in [
      'success',
      'financial',
      'security',
      'session',
      'expiry',
      'manifest',
      'evidence',
      'consumed',
      'deadline',
    ]) {
      final h = CleanupHarness(cloneCleanup(root, base, scenario));
      await h.start();
      try {
        final service = ProtectedRestore(h.owner, h.runtime);
        final historyBefore = Directory(
          '${h.owner.home.path}/restore-history',
        ).listSync().length;
        final candidate = Directory('${root.path}/candidate-$scenario');
        await h.owner.backup(candidate);
        final selected = await documents(h);
        if (scenario == 'success') await collect(h, 'later-before-review');
        final original = await documents(h);
        final review = await service.freeze(
          h.session,
          candidate,
          'Restore synthetic verified selection',
        );
        equal(jsonEncode(review.data).contains('468135'), false);
        equal(jsonEncode(review.data).contains(h.session), false);
        equal(
          (await service.reviews(h.session)).single.fingerprint,
          review.fingerprint,
        );
        var immutable = false;
        try {
          review.data['reason'] = 'changed';
        } catch (_) {
          immutable = true;
        }
        equal(immutable, true);
        if (scenario == 'success') {
          for (final role in ['manager', 'cashier']) {
            final token = await h.owner.use(
              (db) => Authentication(db, h.runtime).login(role, '246802'),
            );
            await rejects(
              () => service.freeze(token, candidate, 'Denied restore'),
            );
            await rejects(() => service.apply(token, review, '246802'));
          }
          await rejects(() => service.apply(h.session, review, '000000'));
          equal(await documents(h), original);
          final attempts = await Future.wait(
            List.generate(4, (_) async {
              try {
                return await service.apply(h.session, review, '468135');
              } catch (_) {
                return null;
              }
            }),
          );
          equal(attempts.whereType<RestoreResult>().length, 1);
          final result = attempts.whereType<RestoreResult>().single;
          equal(result.outcome, RestoreOutcome.installed);
          equal(await documents(h), selected);
          await rejects(
            () => h.owner.use(
              (db) => Authentication(db, h.runtime).current(h.session),
            ),
          );
          final fresh = await login(h);
          final safety = await h.owner.backups.validate(
            Directory('${result.archive.path}/safety'),
          );
          equal(safety.databaseSha256.isNotEmpty, true);
          final safetyCopy = File(
            '${result.archive.path}/safety/shop.sqlite',
          ).copySync('${root.path}/safety-probe.sqlite');
          final safetyDb = sqlite3.open(
            safetyCopy.path,
            mode: OpenMode.readOnly,
          );
          try {
            equal(
              safetyDb
                  .select(
                    "SELECT count(*) n FROM requests WHERE id='later-before-review'",
                  )
                  .single['n'],
              1,
            );
            equal(
              safetyDb
                  .select(
                    "SELECT count(*) n FROM auth_requests WHERE action='restore_authorized'",
                  )
                  .single['n'],
              1,
            );
          } finally {
            safetyDb.close();
          }
          await collect(h, 'later-after-restore');
          final later = await documents(h);
          equal(
            (await service.apply(fresh, review, '000000')).outcome,
            RestoreOutcome.installed,
          );
          equal(await documents(h), later);
          equal(
            (await service.outcome(fresh, review))!.outcome,
            RestoreOutcome.installed,
          );
          equal(
            Directory('${h.owner.home.path}/restore-history').listSync().length,
            historyBefore + 1,
          );
        } else if (scenario == 'financial') {
          await collect(h, 'stale-review-payment');
          await rejects(
            () => service.apply(h.session, review, '468135'),
            message: 'expired or changed',
          );
        } else if (scenario == 'security') {
          await h.owner.use(
            (db) => Authentication(db, h.runtime).createUser(
              adminSession: h.session,
              requestId: 'new-user',
              id: 'other',
              username: 'other',
              name: 'Synthetic other',
              role: 'cashier',
              pin: '135790',
            ),
          );
          await rejects(
            () => service.apply(h.session, review, '468135'),
            message: 'expired or changed',
          );
        } else if (scenario == 'session') {
          await h.owner.use(
            (db) => Authentication(db, h.runtime).logout(h.session),
          );
          final fresh = await login(h);
          await rejects(
            () => service.apply(fresh, review, '468135'),
            message: 'expired or changed',
          );
        } else if (scenario == 'expiry') {
          h.elapsed += 250000;
          await h.owner.use(
            (db) => Authentication(db, h.runtime).current(h.session),
          );
          h.elapsed += 50001;
          await rejects(
            () => service.apply(h.session, review, '468135'),
            message: 'expired or changed',
          );
        } else if (scenario == 'manifest') {
          final file = File('${candidate.path}/manifest.json'),
              old = file.readAsStringSync();
          file.writeAsStringSync('$old\n', flush: true);
          await rejects(
            () => service.apply(h.session, review, '468135'),
            message: 'backup changed',
          );
          file.writeAsStringSync(old, flush: true);
        } else if (scenario == 'evidence') {
          final file = File(
            '${h.owner.home.path}/protected-restores/${review.id}.json',
          );
          file.writeAsStringSync(
            jsonEncode({...review.data, 'reason': 'Tampered review'}),
            flush: true,
          );
          await rejects(
            () => service.apply(h.session, review, '468135'),
            message: 'evidence changed',
          );
          final altered = (await service.reviews(h.session)).single;
          await rejects(
            () => service.apply(h.session, altered, '468135'),
            message: 'expired or changed',
          );
          equal(await documents(h), original);
        } else {
          final failing = ProtectedRestore(
            h.owner,
            h.runtime,
            fault: (at) {
              if (at == RestoreBoundary.candidateValidated &&
                  scenario == 'consumed')
                throw StateError('Synthetic pre-intent fault');
              if (at == RestoreBoundary.candidateStaged &&
                  scenario == 'deadline')
                h.elapsed += 30001;
            },
          );
          await rejects(
            () => failing.apply(h.session, review, '468135'),
            message: scenario == 'consumed'
                ? 'Synthetic pre-intent fault'
                : 'approval expired',
          );
          equal(await documents(h), original);
          final fresh = await login(h);
          if (scenario == 'consumed') {
            await rejects(
              () => service.apply(fresh, review, '468135'),
              message: 'expired or changed',
            );
            // Even the original session binding cannot renew the consumed PIN.
            final newReview = await service.freeze(
              fresh,
              candidate,
              'Fresh review after interruption',
            );
            equal(
              (await service.apply(fresh, newReview, '468135')).outcome,
              RestoreOutcome.installed,
            );
          } else {
            equal(
              (await service.outcome(fresh, review))!.outcome,
              RestoreOutcome.rolledBack,
            );
            equal(
              (await service.apply(fresh, review, '468135')).outcome,
              RestoreOutcome.rolledBack,
            );
          }
        }
        equal(
          Directory('${h.owner.home.path}/restore-pending').existsSync(),
          false,
        );
        await h.owner.use((db) async {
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
        await h.owner.dispose();
      }
    }
    print(
      'PASS: $checks actual protected restore assertions; real Admin PIN/roles, frozen review, duplicate submit, stale context, expiry, immutable safety copy, consumed approval, rollback and later-posting preservation.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
