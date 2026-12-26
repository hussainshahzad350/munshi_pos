import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/positive_stock.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(Future<Object?> Function() action, [Type? type]) async {
  try {
    await action();
  } catch (e) {
    if (type != null && e.runtimeType != type) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

String key(int n) => 'product-${n.toRadixString(16).padLeft(32, '0')}';
Future<void> main() async {
  final root = Directory.current.createTempSync('synthetic_recovery_products_');
  final home = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    home,
    accountSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  final command = ProductCommand(key(1), '  Oil 1 L  ', 'pc');
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          service = ProductCreation(Authentication(db, AuthRuntime()));
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      final session = await auth.login('owner', '468135');
      final products = ProductCreation(auth);
      Future<int> n(String table) async =>
          (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
              .read<int>('n');
      equal(await products.pending(session), null);
      await rejects(
        () => service.stage(session, command),
        AuthenticationFailure,
      );
      for (final role in ['manager', 'cashier']) {
        await auth.createUser(
          adminSession: session,
          requestId: 'new-$role',
          id: role,
          username: role,
          name: role,
          role: role,
          pin: '246802',
        );
      }
      final cashier = await auth.login('cashier', '246802'),
          manager = await auth.login('manager', '246802');
      await rejects(
        () => products.stage(cashier, command),
        AuthenticationFailure,
      );
      await rejects(() => products.pending(cashier), AuthenticationFailure);
      await rejects(() => products.post(session, command), StateError);
      for (final invalid in ['', 'kg', 'L', 'bag']) {
        await rejects(
          () async => ProductCommand(key(2), 'Rice', invalid),
          ArgumentError,
        );
      }
      await rejects(
        () async => ProductCommand(key(2), '\n', 'pc'),
        ArgumentError,
      );
      await rejects(
        () async => ProductCommand(key(2), 'Bad\u0000name', 'pc'),
        ArgumentError,
      );
      await products.stage(session, command);
      await products.stage(session, command);
      equal((await products.pending(session))!.command.name, 'Oil 1 L');
      equal((await products.pending(session))!.saved, false);
      await rejects(
        () => products.stage(session, ProductCommand(key(2), 'Other', 'pc')),
        StateError,
      );
      await rejects(() => products.post(manager, command), StateError);
      await rejects(() => products.dismiss(manager, command), StateError);
      await rejects(
        () => products.post(session, ProductCommand(key(1), 'Changed', 'g')),
        StateError,
      );
      equal(await n('products'), 0);
      final initialEvents = await n('auth_events'),
          initialRequests = await n('auth_requests');
      for (final point in [
        ProductBoundary.product,
        ProductBoundary.request,
        ProductBoundary.audit,
        ProductBoundary.beforeCommit,
      ]) {
        final fail = ProductCreation(
          auth,
          fault: (at) {
            if (at == point) throw StateError('Synthetic failure');
          },
        );
        await rejects(() => fail.post(session, command), StateError);
        equal(await n('products'), 0);
        equal(await n('auth_events'), initialEvents);
        equal(await n('auth_requests'), initialRequests);
        equal((await products.pending(session))!.saved, false);
      }
      final lost = ProductCreation(
        auth,
        fault: (at) {
          if (at == ProductBoundary.afterCommit)
            throw StateError('Lost response');
        },
      );
      await rejects(() => lost.post(session, command), StateError);
      equal(await n('products'), 1);
      equal((await products.pending(session))!.saved, true);
      await Future.wait([
        for (var i = 0; i < 4; i++) products.post(session, command),
      ]);
      equal(await n('products'), 1);
      equal(await n('auth_requests'), initialRequests + 1);
      equal(await n('auth_events'), initialEvents + 1);
      await products.dismiss(session, command);
      await products.dismiss(session, command);
      equal(await products.pending(session), null);
      equal((await products.post(session, command)).name, 'Oil 1 L');
      // A later independent product is never changed by an older request retry.
      final rice = ProductCommand(key(3), 'Rice premium', 'g');
      await products.stage(manager, rice);
      await auth.changeUser(session, 'manager', role: 'cashier', active: true);
      await rejects(() => products.post(manager, rice), AuthenticationFailure);
      final downgraded = await auth.login('manager', '246802');
      await rejects(
        () => products.post(downgraded, rice),
        AuthenticationFailure,
      );
      await auth.changeUser(session, 'manager', role: 'manager', active: true);
      final managerAgain = await auth.login('manager', '246802');
      await Future.wait([
        for (var i = 0; i < 4; i++) products.post(managerAgain, rice),
      ]);
      equal(await n('products'), 2);
      await products.dismiss(managerAgain, rice);
      final volume = ProductCommand(key(4), 'دودھ', 'ml');
      await products.stage(managerAgain, volume);
      await products.dismiss(managerAgain, volume);
      await rejects(() => products.post(managerAgain, volume), StateError);
      equal(await n('products'), 2);
      await products.post(session, command);
      equal(await n('products'), 2);
      // Existing stock and snapshots retain the approved base-unit guard.
      equal(await n('stock_movements'), 0);
      equal(await n('stock_balances'), 0);
      await PositiveStockWriter(db, (_, _, _) async {}).openingStock(
        requestId: 'used',
        actor: 'admin',
        date: '2026-11-02',
        productId: command.productId,
        quantityBase: 1,
        valuePaisa: 100,
      );
      await rejects(
        () => db.customStatement(
          "UPDATE products SET base_unit='g' WHERE id=?",
          [command.productId],
        ),
      );
      equal(
        (await db
                .customSelect(
                  "SELECT base_unit FROM products WHERE name='Oil 1 L'",
                )
                .getSingle())
            .read<String>('base_unit'),
        'pc',
      );
    });
    // Restart recovery of an unacknowledged saved product uses exact DB evidence.
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await Authentication(db, AuthRuntime()).needsSetup();
      equal(token, false);
      final session = await auth.login('owner', '468135');
      final products = ProductCreation(auth),
          cmd = ProductCommand(key(5), 'Restart item', 'pc');
      await products.stage(session, cmd);
      await products.post(session, cmd);
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async => throw StateError('Denied'),
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      final session = await auth.login('owner', '468135'),
          products = ProductCreation(auth);
      final pending = (await products.pending(session))!;
      equal(pending.saved, true);
      equal(pending.command.name, 'Restart item');
      await products.post(session, pending.command);
      equal(
        (await db.customSelect('SELECT count(*) n FROM products').getSingle())
            .read<int>('n'),
        3,
      );
      for (final table in [
        'money_events',
        'party_entries',
        'account_openings',
      ]) {
        equal(
          (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
              .read<int>('n'),
          0,
        );
      }
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM auth_reconciliation').get())
            .length,
        0,
      );
      await auth.logout(session);
      await rejects(
        () => products.post(session, pending.command),
        AuthenticationFailure,
      );
    });
    print(
      'PASS: $checks actual product-creation database assertions; atomic identity/request/audit, roles, retry and restart.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
