import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/schema_upgrade.dart';
import 'package:pos_data/appearance.dart';
import 'auth_fixture.dart';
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
  final dir = Directory.current.createTempSync('synthetic_recovery_upgrade_');
  final sql = authenticationSql();
  final old = RecoverySchema(recoverySql());
  final latest = RecoverySchema(sql);
  ApplicationDatabase app(
    Directory home, {
    void Function(UpgradeBoundary)? prepare,
    void Function(RestoreBoundary)? restore,
  }) => ApplicationDatabase(
    home,
    sql,
    restoreAuthority: (r) async {
      if (r.actor != 'manager') throw StateError('Denied');
    },
    upgradeFault: prepare,
    upgradeRestoreFault: restore,
  );
  Future<Directory> seed(String name) async {
    final home = Directory('${dir.path}/$name')..createSync();
    Directory('${home.path}/current').createSync();
    final db = await seedRecovery(
      File('${home.path}/current/shop.sqlite'),
      1000,
    );
    await db.close();
    return home;
  }

  try {
    final home = await seed('success');
    await AppearanceStore(home).save(true);
    final file = File('${home.path}/current/shop.sqlite');
    final before = old.inspect(file);
    final legacy = Directory('${dir.path}/legacy');
    final saved = await BackupStore(old).create(file, legacy);
    var owner = app(home);
    try {
      await owner.start();
      equal((await AppearanceStore(home).load()).dark, true);
      equal((await AppearanceStore(home).load()).readable, true);
      equal(old.preservedContent(file), before);
      equal(
        await owner.use(
          (db) async =>
              (await db.customSelect('PRAGMA user_version').getSingle())
                  .data
                  .values
                  .single,
        ),
        8,
      );
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect('SELECT count(*) FROM auth_users')
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        0,
      );
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect('SELECT count(*) FROM auth_grants')
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        0,
      );
      equal(
        (await owner.adapters.validate(legacy)).contentSha256,
        saved.contentSha256,
      );
      final backup = await owner.backup(Directory('${dir.path}/v8'));
      equal(backup.values['schemaVersion'], 8);
      await owner.use(
        (db) => PositiveStockWriter(db, (_, _, _) async {}).collect(
          requestId: 'after-upgrade',
          actor: 'manager',
          date: '2026-10-29',
          customerId: 'a',
          accountId: 'bank',
          tenderPaisa: 1000,
          confirmed: true,
        ),
      );
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect(
                        "SELECT balance_paisa FROM party_balances WHERE party_id='a'",
                      )
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        50000,
      );
      equal(
        await owner.use(
          (db) async =>
              (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                  .length,
        ),
        0,
      );
    } finally {
      await owner.dispose();
    }
    owner = app(home);
    try {
      await owner.start();
      equal(
        await owner.use(
          (db) async =>
              (await db
                      .customSelect(
                        "SELECT count(*) FROM requests WHERE id='after-upgrade'",
                      )
                      .getSingle())
                  .data
                  .values
                  .single,
        ),
        1,
      );
    } finally {
      await owner.dispose();
    }
    for (final phase in UpgradeBoundary.values) {
      final home = await seed('prepare-${phase.name}');
      final file = File('${home.path}/current/shop.sqlite');
      final original = old.inspect(file);
      var hit = false;
      final failed = app(
        home,
        prepare: (at) {
          if (at == phase) {
            hit = true;
            throw StateError('Injected');
          }
        },
      );
      try {
        await rejects(() => failed.start());
        equal(hit, true);
        equal(old.inspect(file), original);
        await rejects(
          () => failed.use((db) => db.customSelect('SELECT 1').get()),
        );
      } finally {
        await failed.dispose();
      }
      final resumed = app(home);
      try {
        await resumed.start();
        equal(old.preservedContent(file), original);
        latest.inspect(file);
      } finally {
        await resumed.dispose();
      }
    }
    for (final phase in RestoreBoundary.values.take(12)) {
      final home = await seed('cutover-${phase.name}');
      final file = File('${home.path}/current/shop.sqlite');
      final original = old.inspect(file);
      var hit = false;
      final failed = app(
        home,
        restore: (at) {
          if (at == phase) {
            hit = true;
            throw StateError('Injected');
          }
        },
      );
      try {
        await rejects(() => failed.start());
        equal(hit, true);
      } finally {
        await failed.dispose();
      }
      final committed = [
        RestoreBoundary.committed,
        RestoreBoundary.archivePrepared,
        RestoreBoundary.archived,
      ].contains(phase);
      equal(
        (await (committed ? latest : old).inspectClosed(file, home)).isNotEmpty,
        true,
      );
      final resumed = app(home);
      try {
        await resumed.start(upgradeAttempt: 'retry');
        equal(old.preservedContent(file), original);
        latest.inspect(file);
      } finally {
        await resumed.dispose();
      }
    }
    // A canonical-looking additive migration that edits even mutable catalogue
    // rows is rejected by the historical projection, before live cutover.
    final bad = await seed('bad-migration');
    final badFile = File('${bad.path}/current/shop.sqlite');
    final original = old.inspect(badFile);
    final badSql = [
      ...sql.take(7),
      sql[7].replaceFirst(
        'PRAGMA user_version=8;',
        "UPDATE products SET name='Unapproved change'; PRAGMA user_version=8;",
      ),
    ];
    final badSchema = RecoverySchema(badSql);
    final upgrader = SchemaUpgrader(
      bad,
      badSql,
      RecoveryAdapters(BackupStore(badSchema), [old]),
    );
    await rejects(() => upgrader.prepare(badFile));
    equal(old.inspect(badFile), original);
    print(
      'PASS: $checks staged schema-upgrade database assertions; complete financial-row preservation, retained v7 backups, locked v8 authentication, all preparation/cutover failures and restart.',
    );
  } finally {
    deleteSyntheticRecovery(dir);
  }
}
