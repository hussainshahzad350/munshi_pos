import 'dart:io';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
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
  final dir = Directory.current.createTempSync(
    'synthetic_recovery_code_restore_',
  );
  final home = Directory('${dir.path}/home')..createSync();
  Directory('${home.path}/current').createSync();
  final source = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await source.close();
  final oldSchema = RecoverySchema(recoverySql());
  final financialBefore = oldSchema.inspect(
    File('${home.path}/current/shop.sqlite'),
  );
  final sql = authenticationSql();
  var owner = ApplicationDatabase(home, sql, restoreAuthority: (_) async {});
  final runtime = AuthRuntime();
  try {
    await owner.start();
    final setup = await owner.use(
      (db) => Authentication(db, runtime).bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic Admin',
        pin: '468135',
      ),
    );
    final code = setup.recoveryCode!;
    final backup = Directory('${dir.path}/before-code-use');
    final manifest = await owner.backup(backup);
    await owner.use(
      (db) => AdminRecovery(Authentication(db, runtime)).recover(
        requestId: 'reset',
        username: 'owner',
        code: code,
        newPin: '246802',
      ),
    );
    // Restoring pre-consumption SQL rows must not resurrect the old code.
    await owner.restore(
      backup,
      RestoreRequest(
        'restore-old',
        'manager',
        'Synthetic restore before code use',
        manifest.databaseSha256,
      ),
    );
    await owner.use((db) async {
      final auth = Authentication(db, runtime);
      final recovery = AdminRecovery(auth);
      equal(
        (await db
                .customSelect(
                  'SELECT count(*) n FROM auth_recovery_codes WHERE consumed_ms IS NULL',
                )
                .getSingle())
            .read<int>('n'),
        1,
      );
      await rejects(
        () => recovery.recover(
          requestId: 'replay-restored',
          username: 'owner',
          code: code,
          newPin: '135790',
        ),
      );
      final admin = await auth.login('owner', '468135');
      final fresh = await recovery.rotate(
        admin,
        'fresh-after-restore',
        pin: '468135',
      );
      equal(fresh.code != null, true);
    });
    await rejects(
      () => owner.use(
        (db) => AdminRecovery(
          Authentication(db, runtime),
        ).rotate('', 'not-used', pin: '468135'),
      ),
    );
    final admin = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    final fresh = await owner.use(
      (db) => AdminRecovery(
        Authentication(db, runtime),
      ).rotate(admin, 'repair-code', pin: '468135'),
    );
    final repairBackup = Directory('${dir.path}/before-repair');
    final repairManifest = await owner.backup(repairBackup);
    await owner.dispose();
    await File(
      '${home.path}/current/shop.sqlite',
    ).writeAsString('Synthetic damaged database', flush: true);
    owner = ApplicationDatabase(home, sql, restoreAuthority: (_) async {});
    await rejects(() => owner.start());
    await owner.repair(
      repairBackup,
      RestoreRequest(
        'repair-current',
        'manager',
        'Synthetic repair',
        repairManifest.databaseSha256,
        repair: true,
      ),
    );
    await owner.use((db) async {
      final auth = Authentication(db, runtime);
      final recovery = AdminRecovery(auth);
      await rejects(
        () => recovery.recover(
          requestId: 'repair-replay',
          username: 'owner',
          code: fresh.code!,
          newPin: '135790',
        ),
      );
      final admin = await auth.login('owner', '468135');
      final next = await recovery.rotate(admin, 'after-repair', pin: '468135');
      equal(
        await recovery.recover(
          requestId: 'valid-new-code',
          username: 'owner',
          code: next.code!,
          newPin: '135790',
        ),
        'admin',
      );
      equal(oldSchema.preservedContent(owner.dataFile), financialBefore);
      equal(
        (await db.customSelect('SELECT * FROM auth_reconciliation').get())
            .length,
        0,
      );
    });
    equal(
      Directory('${home.path}/security-generations')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.json'))
              .length >=
          3,
      true,
    );
    print(
      'PASS: $checks recovery-code restore/repair anti-replay assertions; restored unused rows cannot revive old codes, fresh Admin issuance works and financial rows remain unchanged.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(dir);
  }
}
