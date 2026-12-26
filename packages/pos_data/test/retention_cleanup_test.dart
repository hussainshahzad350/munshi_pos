import 'dart:io';
import 'dart:convert';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'package:pos_data/customer_opening.dart';
import 'retention_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f) async {
  var failed = false;
  try {
    await f();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final root = Directory.current.createTempSync('synthetic_recovery_cleanup_');
  try {
    final base = await cleanupBase(root);
    for (final phase in CleanupBoundary.values) {
      final h = CleanupHarness(cloneCleanup(root, base, phase.name));
      await h.start();
      try {
        final earnings = await h.owner.use(
          (db) async =>
              (await db
                      .customSelect('SELECT * FROM recorded_earnings')
                      .getSingle())
                  .data
                  .toString(),
        );
        final fence = await h.owner.use(
          (db) async =>
              Authentication(db, h.runtime).recoveryGeneration.stamp(),
        );
        final plan = await h.cleanup.freeze(h.session, 2, 30);
        equal(plan.count, 2);
        equal(jsonEncode(plan.data).contains('468135'), false);
        equal(jsonEncode(plan.data).contains(h.session), false);
        await rejects(
          () => RetentionCleanup(
            h.local,
            now: cleanupAge,
            fault: (at) {
              if (at == phase) throw StateError('Synthetic fault');
            },
          ).apply(h.session, plan, '468135'),
        );
        await h.cleanup.recover();
        final committed = phase.index >= CleanupBoundary.committed.index;
        equal(h.snapshots, committed ? 2 : 4);
        if (committed) {
          equal(
            (await h.cleanup.apply(h.session, plan, '000000')).outcome,
            'committed',
          );
        } else {
          final fresh = await h.cleanup.freeze(h.session, 2, 30);
          equal(
            (await h.cleanup.apply(h.session, fresh, '468135')).outcome,
            'committed',
          );
        }
        equal(h.snapshots, 2);
        equal((await h.local.status(h.session)).verifiedCount, 2);
        equal((await h.local.status(h.session)).failedCount, 0);
        await rejects(() => h.local.create(h.session, 'backup-0'));
        await h.owner.use((db) async {
          equal(
            (await db
                    .customSelect('SELECT * FROM recorded_earnings')
                    .getSingle())
                .data
                .toString(),
            earnings,
          );
          equal(
            Authentication(db, h.runtime).recoveryGeneration.stamp(),
            fence,
          );
          equal(
            (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          equal(
            (await db
                    .customSelect(
                      "SELECT count(*) AS n FROM auth_events WHERE action='retention_completed'",
                    )
                    .getSingle())
                .read<int>('n'),
            1,
          );
        });
      } finally {
        await h.owner.dispose();
      }
    }
    final h = CleanupHarness(cloneCleanup(root, base, 'authority'));
    await h.start();
    try {
      var plan = await h.cleanup.freeze(h.session, 2, 30);
      for (final role in ['cashier', 'manager']) {
        final token = await h.owner.use(
          (db) => Authentication(db, h.runtime).login(role, '246802'),
        );
        await rejects(() => h.cleanup.freeze(token, 2, 30));
        await rejects(() => h.cleanup.apply(token, plan, '246802'));
      }
      await rejects(() => h.cleanup.apply(h.session, plan, '000000'));
      equal(h.snapshots, 4);
      final pending =
          File('${h.owner.home.path}/local-backups/schedule-state.json')
            ..writeAsStringSync(
              jsonEncode({
                'format': 1,
                'config': 'test',
                'observed': 0,
                'due': 0,
                'sequence': 1,
                'phase': 'running',
                'pending': 'backup-0',
              }),
            );
      await rejects(() => h.cleanup.apply(h.session, plan, '468135'));
      equal(h.snapshots, 4);
      pending.deleteSync();
      await h.owner.use(
        (db) => Authentication(db, h.runtime).logout(h.session),
      );
      h.session = await h.owner.use(
        (db) => Authentication(db, h.runtime).login('owner', '468135'),
      );
      await rejects(() => h.cleanup.apply(h.session, plan, '468135'));
      equal(h.snapshots, 4);
      plan = await h.cleanup.freeze(h.session, 2, 30);
      await h.owner.use(
        (db) => Authentication(db, h.runtime).createUser(
          adminSession: h.session,
          requestId: 'other',
          id: 'other',
          username: 'other',
          name: 'Synthetic other',
          role: 'admin',
          pin: '135790',
        ),
      );
      await rejects(() => h.cleanup.apply(h.session, plan, '468135'));
      equal(h.snapshots, 4);
      plan = await h.cleanup.freeze(h.session, 2, 30);
      await rejects(
        () => RetentionCleanup(
          h.local,
          now: cleanupAge,
          fault: (at) {
            if (at == CleanupBoundary.staged) h.elapsed += 31000;
          },
        ).apply(h.session, plan, '468135'),
      );
      equal(h.snapshots, 4);
      await h.cleanup.recover();
      plan = await h.cleanup.freeze(h.session, 2, 30);
      final result = await Future.wait([
        for (var i = 0; i < 8; i++) h.cleanup.apply(h.session, plan, '468135'),
      ]);
      equal(result.map((e) => e.id).toSet().length, 1);
      equal(h.snapshots, 2);
    } finally {
      await h.owner.dispose();
    }
    final stale = CleanupHarness(cloneCleanup(root, base, 'financial-stale'));
    await stale.start();
    try {
      var plan = await stale.cleanup.freeze(stale.session, 2, 30);
      await stale.owner.use((db) async {
        await db.customStatement(
          "INSERT INTO parties VALUES ('new-customer','customer','Synthetic stale customer')",
        );
        await CustomerOpeningWriter(db, (_, _, _) async {}).post(
          requestId: 'new-opening',
          actorId: 'manager',
          customerId: 'new-customer',
          amountPaisa: 100,
          effectiveDate: '2026-11-01',
          note: 'Synthetic financial revision change',
        );
      });
      await rejects(() => stale.cleanup.apply(stale.session, plan, '468135'));
      equal(stale.snapshots, 4);
      plan = await stale.cleanup.freeze(stale.session, 2, 30);
      stale.elapsed = 200000;
      await stale.owner.use(
        (db) => Authentication(db, stale.runtime).current(stale.session),
      );
      stale.elapsed = 300001;
      await rejects(() => stale.cleanup.apply(stale.session, plan, '468135'));
      equal(stale.snapshots, 4);
      equal(
        (await stale.owner.use(
          (db) => Authentication(db, stale.runtime).current(stale.session),
        )).role,
        'admin',
      );
    } finally {
      await stale.owner.dispose();
    }
    final unknown = CleanupHarness(
      cloneCleanup(root, base, 'unknown-material'),
    );
    await unknown.start();
    try {
      final plan = await unknown.cleanup.freeze(unknown.session, 2, 30);
      final expected = File(
        '${unknown.owner.home.path}/local-backups/retention/${plan.id}/copies/${plan.targets.first['id']}/user-notes.txt',
      );
      await rejects(
        () => RetentionCleanup(
          unknown.local,
          now: cleanupAge,
          fault: (at) {
            if (at == CleanupBoundary.retired) {
              expected.writeAsStringSync('Synthetic unrelated material');
              throw StateError('Investigate unexpected file');
            }
          },
        ).apply(unknown.session, plan, '468135'),
      );
      await rejects(() => unknown.cleanup.recover());
      equal(unknown.cleanup.needsAttention, true);
      equal(expected.readAsStringSync(), 'Synthetic unrelated material');
      equal(unknown.snapshots, 2);
      await rejects(() => unknown.cleanup.freeze(unknown.session, 2, 30));
      equal(
        Directory(
          '${unknown.owner.home.path}/local-backups/retention/${plan.id}/copies',
        ).listSync(recursive: true).whereType<File>().length,
        5,
      );
    } finally {
      await unknown.owner.dispose();
    }
    print(
      'PASS: $checks actual approved local-cleanup assertions; fresh PIN/role/session/revision/expiry and exact pending protection, all fault boundaries, rollback/finish, duplicate submits, retired-source replay protection and unchanged earnings/recovery fence.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
