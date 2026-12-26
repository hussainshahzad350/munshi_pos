import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';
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

String key(String request) => sha256.convert(utf8.encode(request)).toString();
String tree(Directory root) {
  final files = root.listSync(recursive: true).whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return files
      .map((f) => '${f.path}:${sha256.convert(f.readAsBytesSync())}')
      .join('|');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
        'synthetic_recovery_retention_',
      ),
      home = Directory('${root.path}/home'),
      media = Directory('${root.path}/media')..createSync();
  Directory('${home.path}/current').createSync(recursive: true);
  final seed = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await seed.close();
  final owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('No live restore'),
      ),
      runtime = AuthRuntime();
  final local = LocalBackups(owner, runtime),
      external = ExternalBackups(LocalBackups(owner, runtime));
  var now = DateTime.now().toUtc().add(const Duration(days: 90));
  final preview = BackupRetentionPreview(local, now: () => now);
  late String session;
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, runtime);
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      session = await auth.login('owner', '468135');
      for (final role in ['manager', 'cashier'])
        await auth.createUser(
          adminSession: session,
          requestId: 'create-$role',
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
    });
    equal(
      (await preview.preview(session, keepLatest: 2, keepDays: 30)).candidates,
      0,
    );
    equal(Directory('${home.path}/local-backups').existsSync(), false);
    final earnings = await owner.use(
      (db) async =>
          (await db.customSelect('SELECT * FROM recorded_earnings').getSingle())
              .data
              .toString(),
    );
    for (final role in ['manager', 'cashier']) {
      final token = await owner.use(
        (db) => Authentication(db, runtime).login(role, '246802'),
      );
      await rejects(() => preview.preview(token, keepLatest: 2, keepDays: 30));
    }
    await rejects(() => preview.preview(session, keepLatest: 1, keepDays: 30));
    await rejects(() => preview.preview(session, keepLatest: 2, keepDays: 0));
    for (var i = 0; i < 4; i++) await local.create(session, 'local$i');
    final configuration = await external.review(
      session,
      'destination',
      enabled: true,
      path: media.path,
      expectedRevision: 0,
    );
    for (var i = 0; i < 3; i++)
      equal((await external.copyNow(session)).phase, 'verified');
    final snapshots = Directory('${home.path}/local-backups/snapshots'),
        metadata = Directory('${home.path}/local-backups/records');
    final beforeLocal = tree(Directory('${home.path}/local-backups')),
        beforeMedia = tree(media);
    var report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(
      report.items.where((e) => e.source == 'local' && e.candidate).length,
      5,
    );
    equal(
      report.items.where((e) => e.source == 'external' && e.candidate).length,
      1,
    );
    equal(report.candidates, 6);
    equal(report.potentialBytes > 0, true);
    equal(
      report.items
          .where((e) => e.source == 'operational')
          .every((e) => !e.candidate),
      true,
    );
    equal(tree(Directory('${home.path}/local-backups')), beforeLocal);
    equal(tree(media), beforeMedia);
    final old = report.items.singleWhere(
      (e) => e.source == 'local' && e.id == key('local0'),
    );
    now = DateTime.parse(old.verifiedUtc!).add(const Duration(days: 30));
    equal(
      (await preview.preview(session, keepLatest: 2, keepDays: 30)).items
          .singleWhere((e) => e.source == 'local' && e.id == old.id)
          .candidate,
      true,
    );
    now = now.subtract(const Duration(milliseconds: 1));
    equal(
      (await preview.preview(session, keepLatest: 2, keepDays: 30)).items
          .singleWhere((e) => e.source == 'local' && e.id == old.id)
          .candidate,
      false,
    );
    now = DateTime.now().toUtc().subtract(const Duration(days: 1));
    equal(
      (await preview.preview(session, keepLatest: 2, keepDays: 30)).candidates,
      0,
    );
    now = DateTime.now().toUtc().add(const Duration(days: 90));
    final pending = File('${home.path}/local-backups/schedule-state.json')
      ..writeAsStringSync(
        jsonEncode({
          'format': 1,
          'config': 'synthetic',
          'observed': 0,
          'due': 0,
          'sequence': 1,
          'phase': 'running',
          'pending': 'local0',
        }),
      );
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(
      report.items
          .singleWhere((e) => e.source == 'local' && e.id == old.id)
          .reason,
      'pending',
    );
    equal(report.candidates, 5);
    pending.deleteSync();
    final unknown = Directory('${snapshots.path}/unrelated-notes')
      ..createSync();
    File(
      '${unknown.path}/keep.txt',
    ).writeAsStringSync('Synthetic unrelated notes');
    final partial = Directory('${snapshots.path}/backup.partial-interrupted')
      ..createSync();
    File(
      '${partial.path}/evidence',
    ).writeAsStringSync('Keep forensic material');
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(
      report.items.singleWhere((e) => e.id == 'unrelated-notes').reason,
      'unknown',
    );
    equal(
      report.items
          .singleWhere((e) => e.id == 'backup.partial-interrupted')
          .candidate,
      false,
    );
    final damaged = File('${snapshots.path}/${key('local1')}/shop.sqlite'),
        saved = damaged.readAsBytesSync();
    damaged.writeAsStringSync('Synthetic damaged backup');
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(
      report.items
          .singleWhere((e) => e.source == 'local' && e.id == key('local1'))
          .reason,
      'invalid',
    );
    damaged.writeAsBytesSync(saved);
    final bad = File('${metadata.path}/bad.json')..writeAsStringSync('{');
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(report.candidates, 0);
    equal(report.notices.contains('metadataBlocked'), true);
    equal(bad.readAsStringSync(), '{');
    bad.deleteSync();
    final recovery = Directory('${home.path}/restore-pending')..createSync();
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(report.candidates, 0);
    equal(report.notices.contains('pendingRecovery'), true);
    recovery.deleteSync();
    final proofs =
        Directory(
          '${home.path}/local-backups/external-results',
        ).listSync().whereType<File>().toList()..sort(
          (a, b) => (jsonDecode(a.readAsStringSync())['sequence'] as int)
              .compareTo(jsonDecode(b.readAsStringSync())['sequence'] as int),
        );
    final legacy = proofs.first,
        legacyName = legacy.uri.pathSegments.last.replaceAll('.json', '');
    final hold = legacy.renameSync('${root.path}/legacy-proof-held.json');
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(
      report.items
          .singleWhere((e) => e.source == 'external' && e.id == legacyName)
          .reason,
      'unproven',
    );
    equal(
      report.items.where((e) => e.source == 'external' && e.candidate).length,
      0,
    );
    hold.renameSync(legacy.path);
    final offline = media.renameSync('${root.path}/offline');
    report = await preview.preview(session, keepLatest: 2, keepDays: 30);
    equal(report.notices.contains('externalUnavailable'), true);
    equal(media.existsSync(), false);
    offline.renameSync(media.path);
    equal(
      (await external.status(session)).destination,
      configuration.destination,
    );
    await owner.use((db) async {
      equal(
        (await db.customSelect('SELECT * FROM auth_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    equal(
      await owner.use(
        (db) async =>
            (await db
                    .customSelect('SELECT * FROM recorded_earnings')
                    .getSingle())
                .data
                .toString(),
      ),
      earnings,
    );
    print(
      'PASS: $checks actual retention-preview database/filesystem assertions; Admin authority, real restored-copy provenance, newest/age/pending protection, corruption/unknown/recovery exclusion and unchanged backup bytes. Preview never deletes or saves a policy.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
