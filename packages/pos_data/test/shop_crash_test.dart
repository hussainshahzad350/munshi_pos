import 'dart:io';
import 'package:sqlite3/sqlite3.dart';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/schema_upgrade.dart';
import 'package:pos_data/shop_setup.dart';
import 'auth_fixture.dart';
import 'crash_support.dart';
import 'recovery_fixture.dart';
import 'shop_fixture.dart';
import 'account_fixture.dart';

Future<void> main(List<String> args) async {
  final accountMode = args.contains('account');
  final sourceSql = accountMode ? shopSql() : authenticationSql();
  final targetSql = accountMode ? accountSql() : shopSql();
  final root = Directory.current.createTempSync(
    'synthetic_recovery_shop_crash_',
  );
  var cases = 0;
  final old = RecoverySchema(sourceSql);
  try {
    final worker = await prepareCrashWorker(
      root,
      workerFile: 'test/shop_worker.dart',
      extraFiles: [
        'test/shop_fixture.dart',
        'test/account_fixture.dart',
        'test/auth_fixture.dart',
        'test/recovery_fixture.dart',
      ],
    );
    final source = Directory('${root.path}/source')..createSync();
    Directory('${source.path}/current').createSync();
    final seeded = await seedRecovery(
      File('${source.path}/current/shop.sqlite'),
      1000,
    );
    await seeded.close();
    var owner = ApplicationDatabase(
      source,
      sourceSql,
      restoreAuthority: (_) async {},
    );
    await owner.start();
    late String code, fence;
    try {
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        code = (await auth.bootstrap(
          requestId: 'admin',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic',
          pin: '468135',
        )).recoveryCode!;
        fence = auth.recoveryGeneration.stamp();
      });
      await owner.backup(Directory('${root.path}/upgrade-template'));
    } finally {
      await owner.dispose();
    }
    final original = old.inspect(
      File('${root.path}/upgrade-template/shop.sqlite'),
    );

    Future<Directory> clone(
      String name,
      String template,
      Directory securitySource,
    ) async {
      final home = Directory('${root.path}/$name')..createSync();
      Directory('${home.path}/current').createSync();
      await File(
        '${root.path}/$template/shop.sqlite',
      ).copy('${home.path}/current/shop.sqlite');
      final dest = Directory('${home.path}/security-generations')..createSync();
      for (final file in Directory(
        '${securitySource.path}/security-generations',
      ).listSync().whereType<File>()) {
        await file.copy('${dest.path}/${file.uri.pathSegments.last}');
      }
      return home;
    }

    Future<void> crash(List<String> args) async {
      final result = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/shop_worker.dart',
        ...args,
      ], workingDirectory: worker.path);
      if (result.exitCode != 70)
        throw StateError(
          'Expected requested crash: $args ${result.exitCode} ${result.stdout} ${result.stderr}',
        );
    }

    for (final entry in [
      for (final phase in UpgradeBoundary.values) ('prepare', phase.name),
      for (final phase in RestoreBoundary.values.take(12))
        ('cutover', phase.name),
    ]) {
      final home = await clone(
        '${entry.$1}-${entry.$2}',
        'upgrade-template',
        source,
      );
      final file = File('${home.path}/current/shop.sqlite');
      await crash([
        accountMode ? 'upgrade10' : 'upgrade',
        home.path,
        entry.$1,
        entry.$2,
      ]);
      if (entry.$1 == 'prepare') {
        if (old.inspect(file) != original)
          throw StateError('Preparation changed old history');
        if (entry.$2 == 'duringDdl') {
          final work = Directory(
            '${home.path}/upgrades',
          ).listSync().whereType<Directory>().single;
          final staged = sqlite3.open('${work.path}/working.sqlite');
          try {
            if (staged.userVersion != sourceSql.length ||
                staged
                    .select(
                      "SELECT name FROM sqlite_master WHERE name='${accountMode ? 'account_setup_openings' : 'shop_configuration'}'",
                    )
                    .isNotEmpty) {
              throw StateError('Partial shop DDL survived process death');
            }
          } finally {
            staged.close();
          }
        }
      }
      owner = ApplicationDatabase(
        home,
        targetSql,
        restoreAuthority: (_) async {},
      );
      try {
        await owner.start(upgradeAttempt: 'retry');
        if (old.preservedContent(file) != original)
          throw StateError('Upgrade changed prior financial/security rows');
        await owner.use((db) async {
          final auth = Authentication(db, AuthRuntime());
          if (db.schemaVersion != targetSql.length ||
              auth.recoveryGeneration.stamp() != fence)
            throw StateError('Wrong schema or code scope');
          if (await AdminRecovery(auth).recover(
                requestId: 'after-upgrade',
                username: 'owner',
                code: code,
                newPin: '246802',
              ) !=
              'admin') {
            throw StateError(
              'Verified additive upgrade revoked unchanged unused code',
            );
          }
          if ((await db
                      .customSelect(
                        'SELECT * FROM ${accountMode ? 'account_setup_reconciliation' : 'shop_setup_reconciliation'}',
                      )
                      .get())
                  .isNotEmpty ||
              (await db.customSelect('SELECT * FROM auth_reconciliation').get())
                  .isNotEmpty ||
              (await db.customSelect('PRAGMA foreign_key_check').get())
                  .isNotEmpty)
            throw StateError('Upgrade integrity');
        });
      } finally {
        await owner.dispose();
      }
      cases++;
    }

    if (accountMode) {
      print(
        'PASS: $cases actual v9→v10 upgrade process-crash cases; old financial/security rows preserved and recovery-code scope retained across preparation/cutover retries.',
      );
      return;
    }
    final fresh = Directory('${root.path}/fresh');
    owner = ApplicationDatabase(
      fresh,
      shopSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    try {
      await owner.use(
        (db) => Authentication(db, AuthRuntime()).bootstrap(
          requestId: 'admin',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic',
          pin: '468135',
        ),
      );
      await owner.backup(Directory('${root.path}/shop-template'));
    } finally {
      await owner.dispose();
    }
    for (final phase in ShopSetupBoundary.values) {
      final home = await clone('shop-${phase.name}', 'shop-template', fresh);
      await crash(['shop', home.path, phase.name]);
      owner = ApplicationDatabase(
        home,
        shopSql(),
        restoreAuthority: (_) async {},
      );
      try {
        await owner.start();
        await owner.use((db) async {
          Future<int> n(String q) async =>
              (await db.customSelect(q).getSingle()).data.values.single as int;
          final committed = phase == ShopSetupBoundary.afterCommit;
          if (await n('SELECT count(*) FROM shop_configuration') !=
                  (committed ? 1 : 0) ||
              await n('SELECT count(*) FROM money_accounts') !=
                  (committed ? 1 : 0) ||
              await n(
                    "SELECT count(*) FROM auth_requests WHERE action='setup_shop'",
                  ) !=
                  (committed ? 1 : 0) ||
              await n(
                    "SELECT count(*) FROM auth_events WHERE action='shop_setup'",
                  ) !=
                  (committed ? 1 : 0))
            throw StateError('Partial shop setup survived');
          final auth = Authentication(db, AuthRuntime());
          final session = await auth.login('owner', '468135');
          final setup = ShopSetup(auth);
          Future<ShopProfile> retry() => setup.save(
            session: session,
            requestId: 'shop-crash',
            name: 'Synthetic shop',
            phone: '',
            registerName: 'Main register',
          );
          if ((await retry()).cashAccountId != 'cash-drawer' ||
              (await retry()).name != 'Synthetic shop' ||
              await n('SELECT count(*) FROM money_accounts') != 1 ||
              await n('SELECT count(*) FROM documents') != 0 ||
              await n('SELECT count(*) FROM money_events') != 0 ||
              await n('SELECT count(*) FROM account_openings') != 0 ||
              (await db
                      .customSelect('SELECT * FROM shop_setup_reconciliation')
                      .get())
                  .isNotEmpty)
            throw StateError('Unsafe retry or invented money');
        });
      } finally {
        await owner.dispose();
      }
      cases++;
    }
    print(
      'PASS: $cases actual shop setup/v8→v9 process-crash cases; six atomic setup boundaries and twenty preparation/cutover phases, prior financial/security history and offline code scope preserved.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
