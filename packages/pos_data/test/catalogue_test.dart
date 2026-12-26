import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/catalogue.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> denied(Future<Object?> Function() action) async {
  try {
    await action();
  } on AuthenticationFailure {
    checks++;
    return;
  }
  throw StateError('Expected authentication denial');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_catalogue_',
  );
  final owner = ApplicationDatabase(
    Directory('${root.path}/home'),
    accountSql(),
    restoreAuthority: (_) async {},
  );
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          catalogue = Catalogue(Authentication(db, AuthRuntime()));
      final service = Catalogue(auth);
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      final session = await auth.login('owner', '468135');
      equal((await service.read(session)).items.length, 0);
      await denied(() => catalogue.read(session));
      await db.customStatement(
        "INSERT INTO products VALUES ('a','Oil 1 L','pc'),('b','Rice premium','g'),('c','دودھ','ml'),('d','100%_special','pc')",
      );
      final first = await service.read(session, limit: 2);
      equal(first.items.map((e) => e.id).join(','), 'a,b');
      equal(first.nextId, 'b');
      final second = await service.read(
        session,
        limit: 2,
        afterId: first.nextId,
      );
      equal(second.items.map((e) => e.id).join(','), 'c,d');
      equal(second.nextId, null);
      equal(
        (await service.read(session, search: 'OIL')).items.single.baseUnit,
        'pc',
      );
      equal(
        (await service.read(session, search: 'rice')).items.single.baseUnit,
        'g',
      );
      equal(
        (await service.read(session, search: 'دودھ')).items.single.baseUnit,
        'ml',
      );
      equal((await service.read(session, search: '%_')).items.single.id, 'd');
      equal(
        (await service.read(session, search: "' OR 1=1 --")).items.length,
        0,
      );
      for (final role in ['manager', 'cashier']) {
        await auth.createUser(
          adminSession: session,
          requestId: role,
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
        final token = await auth.login(role, '246802');
        equal((await service.read(token)).items.length, 4);
        await auth.logout(token);
        await denied(() => service.read(token));
      }
      for (final table in [
        'documents',
        'stock_movements',
        'stock_balances',
        'money_events',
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
      await auth.logout(session);
      await denied(() => service.read(session));
    });
    print(
      'PASS: $checks actual catalogue SQLite assertions; no financial posting performed.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
