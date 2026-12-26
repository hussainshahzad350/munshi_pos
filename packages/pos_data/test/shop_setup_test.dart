import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/shop_setup.dart';
import 'recovery_fixture.dart';
import 'shop_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f) async {
  var rejected = false;
  try {
    await f();
  } catch (_) {
    rejected = true;
  }
  equal(rejected, true);
}

Future<void> main() async {
  final root = Directory.current.createTempSync('synthetic_recovery_shop_');
  try {
    for (final phase in [null, ...ShopSetupBoundary.values]) {
      final home = Directory('${root.path}/${phase?.name ?? 'success'}');
      final owner = ApplicationDatabase(
        home,
        shopSql(),
        restoreAuthority: (_) async {},
      );
      try {
        await owner.start();
        await owner.use((db) async {
          Future<int> n(String sql) async =>
              (await db.customSelect(sql).getSingle()).data.values.single
                  as int;
          final auth = Authentication(db, AuthRuntime());
          await auth.bootstrap(
            requestId: 'admin',
            id: 'admin',
            username: 'owner',
            name: 'Synthetic Admin',
            pin: '468135',
          );
          final session = await auth.login('owner', '468135');
          final setup = ShopSetup(auth);
          Future<ShopProfile> save({
            ShopSetup? writer,
            String name = 'Synthetic کریانہ 123',
            String request = 'shop',
            String? cash,
          }) => (writer ?? setup).save(
            session: session,
            requestId: request,
            name: name,
            phone: '',
            registerName: 'Main register',
            existingCashId: cash,
          );
          equal(await setup.read(session), null);
          if (phase != null) {
            final failed = ShopSetup(
              auth,
              fault: (at) {
                if (at == phase)
                  throw StateError('Injected shop setup interruption');
              },
            );
            await rejects(() => save(writer: failed));
            final committed = phase == ShopSetupBoundary.afterCommit;
            equal(
              await n('SELECT count(*) FROM shop_configuration'),
              committed ? 1 : 0,
            );
            equal(
              await n('SELECT count(*) FROM money_accounts'),
              committed ? 1 : 0,
            );
            equal(
              await n(
                "SELECT count(*) FROM auth_requests WHERE action='setup_shop'",
              ),
              committed ? 1 : 0,
            );
            equal(
              await n(
                "SELECT count(*) FROM auth_events WHERE action='shop_setup'",
              ),
              committed ? 1 : 0,
            );
          }
          final first = await save();
          equal(first.name, 'Synthetic کریانہ 123');
          equal(first.cashAccountId, 'cash-drawer');
          final retry = await save();
          equal(retry.cashAccountId, first.cashAccountId);
          equal(await n('SELECT count(*) FROM shop_configuration'), 1);
          equal(await n('SELECT count(*) FROM money_accounts'), 1);
          equal(await n('SELECT count(*) FROM account_openings'), 0);
          equal(await n('SELECT count(*) FROM documents'), 0);
          equal(await n('SELECT count(*) FROM money_events'), 0);
          equal(await n('SELECT count(*) FROM stock_movements'), 0);
          equal(await n('SELECT count(*) FROM shifts'), 0);
          equal(await n('SELECT count(*) FROM auth_grants'), 0);
          equal(
            await n(
              "SELECT receive_enabled FROM money_accounts WHERE id='cash-drawer'",
            ),
            1,
          );
          await rejects(() => save(name: 'Different shop'));
          await rejects(() => save(request: 'another-shop'));
          await rejects(
            () => db.customStatement(
              "UPDATE shop_configuration SET shop_name='Changed'",
            ),
          );
          await rejects(
            () => db.customStatement('DELETE FROM shop_configuration'),
          );
          equal(
            (await db
                    .customSelect('SELECT * FROM shop_setup_reconciliation')
                    .get())
                .length,
            0,
          );
          equal(
            (await db.customSelect('PRAGMA foreign_key_check').get()).length,
            0,
          );
          if (phase == null) {
            await auth.createUser(
              adminSession: session,
              requestId: 'manager',
              id: 'manager',
              username: 'manager',
              name: 'Synthetic Manager',
              role: 'manager',
              pin: '975310',
            );
            final manager = await auth.login('manager', '975310');
            await rejects(
              () => setup.save(
                session: manager,
                requestId: 'denied',
                name: 'Denied',
                phone: '',
                registerName: 'Main',
              ),
            );
            await rejects(() => setup.cashDrawers(manager));
            equal((await setup.read(manager))!.name, first.name);
          }
        });
      } finally {
        await owner.dispose();
      }
      final restarted = ApplicationDatabase(
        home,
        shopSql(),
        restoreAuthority: (_) async {},
      );
      try {
        await restarted.start();
        await restarted.use((db) async {
          final auth = Authentication(db, AuthRuntime());
          final session = await auth.login('owner', '468135');
          equal(
            (await ShopSetup(auth).read(session))!.name,
            'Synthetic کریانہ 123',
          );
        });
      } finally {
        await restarted.dispose();
      }
    }
    // Existing drawer identity/balance must be selected, never duplicated/reset.
    final owner = ApplicationDatabase(
      Directory('${root.path}/existing'),
      shopSql(),
      restoreAuthority: (_) async {},
    );
    try {
      await owner.start();
      await owner.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        await auth.bootstrap(
          requestId: 'setup',
          id: 'admin',
          username: 'owner',
          name: 'Synthetic',
          pin: '468135',
        );
        final session = await auth.login('owner', '468135');
        await db.customStatement(
          "INSERT INTO money_accounts VALUES ('existing','Original drawer','cash',0)",
        );
        await db.customStatement(
          "INSERT INTO money_accounts VALUES ('bank','Named bank','bank',1)",
        );
        await auth.createUser(
          adminSession: session,
          requestId: 'manager',
          id: 'manager',
          username: 'manager',
          name: 'Synthetic Manager',
          role: 'manager',
          pin: '975310',
        );
        for (final check in [
          ('manager', 'existing', 'active Admin'),
          ('admin', 'bank', 'specific cash drawer'),
        ]) {
          var failure = '';
          try {
            await db.customStatement(
              "INSERT INTO shop_configuration VALUES (1,'unpublished','Synthetic','','register-1','Main','Asia/Karachi','PKR','kiryana',?,?,0)",
              [check.$2, check.$1],
            );
          } catch (error) {
            failure = error.toString();
          }
          equal(failure.contains(check.$3), true);
        }
        final setup = ShopSetup(auth);
        equal((await setup.cashDrawers(session)).single.id, 'existing');
        Future<ShopProfile> save(String? cash) => setup.save(
          session: session,
          requestId: 'shop',
          name: 'Synthetic shop',
          phone: '000',
          registerName: 'Till 1',
          existingCashId: cash,
        );
        await rejects(() => save(null));
        await rejects(() => save('bank'));
        equal((await save('existing')).cashAccountId, 'existing');
        equal(
          (await db
                  .customSelect('SELECT count(*) n FROM money_accounts')
                  .getSingle())
              .read<int>('n'),
          2,
        );
        equal(
          (await db
                  .customSelect(
                    "SELECT receive_enabled n FROM money_accounts WHERE id='existing'",
                  )
                  .getSingle())
              .read<int>('n'),
          0,
        );
      });
    } finally {
      await owner.dispose();
    }
    print(
      'PASS: $checks authenticated shop/register setup database assertions; all atomic boundaries, default drawer identity without financial effects, explicit legacy selection, restart and immutable provenance.',
    );
  } finally {
    deleteSyntheticRecovery(root);
  }
}
