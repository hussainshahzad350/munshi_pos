import 'dart:convert';
import 'dart:io';
import 'package:pos_data/account_setup.dart';
import 'package:pos_data/admin_recovery.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/recovery.dart';
import 'package:pos_data/shop_setup.dart';
import 'account_fixture.dart';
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
    'synthetic_recovery_account_upgrade_',
  );
  final home = Directory('${root.path}/home')..createSync();
  Directory('${home.path}/current').createSync();
  final file = File('${home.path}/current/shop.sqlite');
  final seed = await seedRecovery(file, 1000);
  await seed.close();
  final old = RecoverySchema(shopSql());
  var owner = ApplicationDatabase(
    home,
    shopSql(),
    restoreAuthority: (_) async {},
  );
  late String code, before, fence, earnings;
  late int moneyEvents;
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      code = (await auth.bootstrap(
        requestId: 'admin',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic',
        pin: '468135',
      )).recoveryCode!;
      final session = await auth.login('owner', '468135');
      await ShopSetup(auth).save(
        session: session,
        requestId: 'shop',
        name: 'Synthetic shop',
        phone: '',
        registerName: 'Main',
        existingCashId: 'cash',
      );
      fence = auth.recoveryGeneration.stamp();
      earnings = jsonEncode(
        (await db.customSelect('SELECT * FROM recorded_earnings').getSingle())
            .data,
      );
      moneyEvents =
          (await db
                  .customSelect('SELECT count(*) n FROM money_events')
                  .getSingle())
              .read<int>('n');
    });
    await owner.dispose();
    before = old.inspect(file);
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async {},
    );
    await owner.start();
    equal(old.preservedContent(file), before);
    await owner.use((db) async {
      equal(db.schemaVersion, 10);
      final auth = Authentication(db, AuthRuntime());
      equal(auth.recoveryGeneration.stamp(), fence);
      equal(
        await AdminRecovery(auth).recover(
          requestId: 'after-update',
          username: 'owner',
          code: code,
          newPin: '246802',
        ),
        'admin',
      );
      final session = await auth.login('owner', '246802');
      final setup = AccountSetup(auth);
      equal((await setup.accounts(session)).length, 2);
      equal(await setup.reviewedLimit(session), null);
      await setup.reviewLimit(session, 'cap', 10000);
      final command = AccountOpeningCommand(
        requestId: 'new-wallet',
        date: '2026-11-01',
        accountId: 'wallet-new',
        name: 'Synthetic wallet',
        kind: 'wallet',
        provider: 'Synthetic provider',
        note: 'Reviewed synthetic cutover',
        receiveEnabled: true,
        create: true,
        amountPaisa: 10000,
      );
      final token = await setup.approve(session, '246802', command);
      await setup.post(session, command, approval: token);
      equal(
        jsonEncode(
          (await db.customSelect('SELECT * FROM recorded_earnings').getSingle())
              .data,
        ),
        earnings,
      );
      equal(
        (await db
                .customSelect('SELECT count(*) n FROM money_events')
                .getSingle())
            .read<int>('n'),
        moneyEvents,
      );
      equal(
        (await db
                .customSelect(
                  "SELECT balance_paisa n FROM party_balances WHERE party_id='a'",
                )
                .getSingle())
            .read<int>('n'),
        51000,
      );
      equal(
        (await db
                .customSelect(
                  "SELECT balance_paisa n FROM expected_money WHERE account_id='wallet-new'",
                )
                .getSingle())
            .read<int>('n'),
        10000,
      );
      equal(
        (await db
                .customSelect('SELECT * FROM account_setup_reconciliation')
                .get())
            .length,
        0,
      );
      code = (await AdminRecovery(
        auth,
      ).rotate(session, 'fresh-code', pin: '246802')).code!;
    });
    final backup = Directory('${root.path}/v10-backup'),
        manifest = await owner.backup(Directory('${root.path}/v10-backup'));
    await rejects(
      () => owner.restore(
        backup,
        RestoreRequest(
          'same-version-forgery',
          'admin',
          'Synthetic',
          manifest.databaseSha256,
          upgradeFrom: 10,
        ),
      ),
    );
    await owner.restore(
      backup,
      RestoreRequest(
        'normal-v10-restore',
        'admin',
        'Synthetic',
        manifest.databaseSha256,
      ),
    );
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      await rejects(
        () => AdminRecovery(auth).recover(
          requestId: 'revived',
          username: 'owner',
          code: code,
          newPin: '135790',
        ),
      );
      equal(
        (await db
                .customSelect('SELECT * FROM account_setup_reconciliation')
                .get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    print(
      'PASS: $checks v9→v10 upgrade/restore financial assertions; all prior shop/security/financial rows preserved, code retained for update and revoked for restore, new account opening changes no prior earnings or actual movement.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
