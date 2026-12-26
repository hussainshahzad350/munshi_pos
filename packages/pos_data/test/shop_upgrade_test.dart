import 'dart:io';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/schema_upgrade.dart';
import 'auth_fixture.dart';
import 'recovery_fixture.dart';
import 'shop_fixture.dart';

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
  final root = Directory.current.createTempSync(
    'synthetic_recovery_shop_upgrade_',
  );
  final old = RecoverySchema(authenticationSql());
  final target = RecoverySchema(shopSql());
  try {
    final home = Directory('${root.path}/home');
    var owner = ApplicationDatabase(
      home,
      authenticationSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    late String code, before, fence;
    try {
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        code = (await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic',
          pin: '468135',
        )).recoveryCode!;
        fence = auth.recoveryGeneration.stamp();
      });
    } finally {
      await owner.dispose();
    }
    before = old.inspect(File('${home.path}/current/shop.sqlite'));
    owner = ApplicationDatabase(
      home,
      shopSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    try {
      equal(old.preservedContent(owner.dataFile), before);
      await owner.use((db) async {
        equal(db.schemaVersion, 9);
        final auth = Authentication(db, AuthRuntime());
        equal(auth.recoveryGeneration.stamp(), fence);
        equal(
          await AdminRecovery(auth).recover(
            requestId: 'after-upgrade',
            username: 'owner',
            code: code,
            newPin: '246802',
          ),
          'admin',
        );
        equal(
          (await db
                  .customSelect('SELECT * FROM shop_setup_reconciliation')
                  .get())
              .length,
          0,
        );
      });
      // Ordinary same-version restore still revokes an unused code.
      late String unused;
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        final session = await auth.login('owner', '246802');
        unused = (await AdminRecovery(
          auth,
        ).rotate(session, 'new-code', pin: '246802')).code!;
      });
      final backup = Directory('${root.path}/backup');
      final manifest = await owner.backup(backup);
      await owner.restore(
        backup,
        RestoreRequest(
          'normal-v9',
          'admin',
          'Synthetic restore',
          manifest.databaseSha256,
        ),
      );
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        await rejects(
          () => AdminRecovery(auth).recover(
            requestId: 'cannot-revive',
            username: 'owner',
            code: unused,
            newPin: '135790',
          ),
        );
      });
    } finally {
      await owner.dispose();
    }

    // A claimed upgrade cannot revive a code by installing pre-use credentials.
    final attackHome = Directory('${root.path}/changed-source');
    var source = ApplicationDatabase(
      attackHome,
      authenticationSql(),
      restoreAuthority: (_) async {},
    );
    await source.start();
    late String attackCode;
    try {
      await source.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        attackCode = (await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic',
          pin: '468135',
        )).recoveryCode!;
      });
    } finally {
      await source.dispose();
    }
    final adapters = RecoveryAdapters(BackupStore(target), [old]);
    final plan = await SchemaUpgrader(
      attackHome,
      shopSql(),
      adapters,
    ).prepare(File('${attackHome.path}/current/shop.sqlite'));
    source = ApplicationDatabase(
      attackHome,
      authenticationSql(),
      restoreAuthority: (_) async {},
    );
    await source.start();
    try {
      await source.use(
        (db) => AdminRecovery(Authentication(db, AuthRuntime())).recover(
          requestId: 'consumed-before-cutover',
          username: 'owner',
          code: attackCode,
          newPin: '246802',
        ),
      );
    } finally {
      await source.dispose();
    }
    final coordinator = RestoreCoordinator(
      attackHome,
      BackupStore(target),
      compatibleSchemas: [old],
      authority: (_) async {},
      closeConnections: () async {},
      verifyReopen: (_) async {},
    );
    await rejects(
      () => coordinator.restore(
        plan.backup,
        RestoreRequest(
          'forged-upgrade',
          'admin',
          'Synthetic forged claim',
          plan.candidate.databaseSha256,
          upgradeFrom: 8,
        ),
      ),
    );
    equal(Directory('${attackHome.path}/restore-pending').existsSync(), false);
    equal(
      old.inspect(File('${attackHome.path}/current/shop.sqlite')).isNotEmpty,
      true,
    );
    await rejects(
      () async => RestoreRequest(
        'invalid-repair-upgrade',
        'admin',
        'Synthetic',
        '0' * 64,
        repair: true,
        upgradeFrom: 8,
      ),
    );
    print(
      'PASS: $checks v8→v9 upgrade/recovery-code assertions; exact old rows and unused code retained only for verified forward upgrade, ordinary restore revokes and forged upgrade cannot revive spent credentials.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
