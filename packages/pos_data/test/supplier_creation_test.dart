import 'dart:io';
import 'dart:convert';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/supplier_creation.dart';
import 'package:pos_data/suppliers.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() action, {Type? type}) async {
  try {
    await action();
  } catch (e) {
    if (type != null && e.runtimeType != type) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

SupplierCommand command(int n, [String name = 'Synthetic supplier']) =>
    SupplierCommand('supplier-${n.toRadixString(16).padLeft(32, '0')}', name);
Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_supplier_creation_',
  );
  final dataHome = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    dataHome,
    accountSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic Admin',
        pin: '468135',
      );
      final token = await auth.login('owner', '468135'),
          service = SupplierCreation(auth);
      for (final role in ['manager', 'cashier']) {
        await auth.createUser(
          adminSession: token,
          requestId: role,
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
      }
      final manager = await auth.login('manager', '246802'),
          cashier = await auth.login('cashier', '246802');
      await rejects(
        () => service.pending(cashier),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.stage(cashier, command(1)),
        type: AuthenticationFailure,
      );
      await rejects(() => service.post(token, command(1)), type: StateError);
      for (final action in [
        () => command(1, ''),
        () => command(1, 'x' * 161),
        () => command(1, 'bad\nname'),
      ]) {
        try {
          action();
          throw StateError('Expected validation');
        } on ArgumentError {
          checks++;
        }
      }
      Future<String> financial() async => jsonEncode([
        for (final table in [
          'documents',
          'requests',
          'party_entries',
          'money_events',
          'stock_movements',
          'stock_balances',
          'auth_grants',
        ])
          (await db.customSelect('SELECT * FROM $table ORDER BY 1').get())
              .map((r) => r.data)
              .toList(),
      ]);
      final before = await financial();
      await service.stage(token, command(1));
      await service.stage(token, command(1));
      equal((await service.pending(token))!.saved, false);
      await rejects(() => service.stage(token, command(2)), type: StateError);
      await rejects(
        () => service.stage(token, command(1, 'Changed')),
        type: StateError,
      );
      await rejects(() => service.post(manager, command(1)), type: StateError);
      for (final point in SupplierBoundary.values.where(
        (p) => ![
          SupplierBoundary.staged,
          SupplierBoundary.afterCommit,
        ].contains(p),
      )) {
        await rejects(
          () => SupplierCreation(
            auth,
            fault: (at) {
              if (at == point) throw StateError('Synthetic interruption');
            },
          ).post(token, command(1)),
          type: StateError,
        );
        equal((await db.customSelect('SELECT * FROM parties').get()).length, 0);
        equal((await service.pending(token))!.saved, false);
      }
      await rejects(
        () => SupplierCreation(
          auth,
          fault: (at) {
            if (at == SupplierBoundary.afterCommit)
              throw StateError('Synthetic lost response');
          },
        ).post(token, command(1)),
        type: StateError,
      );
      equal((await service.pending(token))!.saved, true);
      await rejects(
        () => service.dismiss(token, command(1), saved: false),
        type: StateError,
      );
      final result = await Future.wait([
        service.post(token, command(1)),
        service.post(token, command(1)),
      ]);
      equal(result.map((r) => r.id).toSet().length, 1);
      equal((await db.customSelect('SELECT * FROM parties').get()).length, 1);
      equal((await Suppliers(auth).list(token)).items.single.signedPaisa, 0);
      equal(await financial(), before);
      await service.dismiss(token, command(1), saved: true);
      equal(await service.pending(token), null);
      await service.stage(manager, command(2));
      await auth.changeUser(token, 'manager', role: 'cashier');
      await rejects(
        () => service.post(manager, command(2)),
        type: AuthenticationFailure,
      );
      final demoted = await auth.login('manager', '246802');
      await rejects(
        () => service.pending(demoted),
        type: AuthenticationFailure,
      );
      await auth.changeUser(token, 'manager', role: 'manager');
      final fresh = await auth.login('manager', '246802');
      await service.post(fresh, command(2));
      await service.dismiss(fresh, command(2), saved: true);
      equal(
        (await Suppliers(auth).list(token)).items.length,
        2,
      ); // Equal names, distinct stable identities.
      await db.customStatement(
        "INSERT INTO parties VALUES (?,'customer','Existing synthetic customer')",
        [command(3).supplierId],
      );
      await service.stage(token, command(3));
      await rejects(() => service.post(token, command(3)));
      equal(
        (await db
                .customSelect("SELECT * FROM parties WHERE kind='customer'")
                .get())
            .length,
        1,
      );
      await service.dismiss(token, command(3), saved: false);
      await rejects(() => service.post(token, command(3)), type: StateError);
      await service.stage(token, command(4, '  Synthetic Ahmed Traders  '));
      equal(
        (await service.pending(token))!.command.name,
        'Synthetic Ahmed Traders',
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      dataHome,
      accountSql(),
      restoreAuthority: (_) async => throw StateError('Denied'),
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135'),
          service = SupplierCreation(auth);
      final pending = (await service.pending(token))!;
      equal(pending.saved, false);
      await service.post(token, pending.command);
      equal((await service.pending(token))!.saved, true);
      await service.dismiss(token, pending.command, saved: true);
      await auth.logout(token);
      await rejects(() => service.pending(token), type: AuthenticationFailure);
    });
    print(
      'PASS: $checks actual supplier identity SQLite/Argon2id assertions: current roles, atomic rollback, duplicate/lost response, cancellation, collision, distinct equal-name identities, no financial effects and restart.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
