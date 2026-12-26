import 'dart:io';
import 'dart:convert';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/catalogue.dart';
import 'package:pos_data/catalogue_metadata.dart';
import 'package:pos_data/product_creation.dart';
import 'catalogue_fixture.dart';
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
    if (type != null && type != e.runtimeType) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

String key(int n) => 'catalogue-${n.toRadixString(16).padLeft(32, '0')}';
Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_catalogue_metadata_',
  );
  final owner = ApplicationDatabase(
    Directory('${root.path}/home'),
    catalogueSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  try {
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          service = CatalogueMetadata(Authentication(db, AuthRuntime()));
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      final token = await auth.login('owner', '468135'),
          metadata = CatalogueMetadata(auth),
          products = ProductCreation(auth),
          catalogue = Catalogue(auth);
      Future<int> count(String table) async =>
          (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
              .read<int>('n');
      for (var i = 1; i <= 2; i++) {
        final command = ProductCommand(
          'product-${i.toRadixString(16).padLeft(32, '0')}',
          'Synthetic item $i',
          i == 1 ? 'pc' : 'g',
        );
        await products.stage(token, command);
        await products.post(token, command);
        await products.dismiss(token, command);
      }
      final ids = (await catalogue.read(token)).items.map((e) => e.id).toList();
      for (final role in ['manager', 'cashier']) {
        await auth.createUser(
          adminSession: token,
          requestId: role,
          id: role,
          username: role,
          name: role,
          role: role,
          pin: '246802',
        );
      }
      final manager = await auth.login('manager', '246802'),
          cashier = await auth.login('cashier', '246802');
      final category = CatalogueCommand(key(1), 'category', 'Rice');
      await rejects(
        () => service.stage(token, category),
        AuthenticationFailure,
      );
      await rejects(
        () => metadata.stage(cashier, category),
        AuthenticationFailure,
      );
      await rejects(() => metadata.apply(token, category), StateError);
      await metadata.stage(manager, category);
      await rejects(() => metadata.apply(token, category), StateError);
      await metadata.apply(manager, category);
      await metadata.apply(manager, category);
      equal((await metadata.pending(manager))!.saved, true);
      await metadata.dismiss(manager, category);
      equal((await metadata.categories(cashier)).single.name, 'Rice');
      final group = CatalogueCommand(
        key(2),
        'group',
        category.requestId,
        productId: ids[0],
      );
      await metadata.stage(manager, group);
      await metadata.apply(manager, group);
      await metadata.dismiss(manager, group);
      equal((await metadata.details(cashier, ids[0])).category, 'Rice');
      equal((await metadata.details(token, ids[1])).category, null);
      final barcode = CatalogueCommand(
        key(3),
        'barcode',
        '000123',
        productId: ids[0],
      );
      for (final invalid in [' ', '000123 ', 'a\nb', 'a\u0000b', 'دودھ']) {
        await rejects(
          () async =>
              CatalogueCommand(key(90), 'barcode', invalid, productId: ids[0]),
          ArgumentError,
        );
      }
      await metadata.stage(token, barcode);
      final requests = await count('auth_requests'),
          events = await count('auth_events');
      for (final point in [
        CatalogueBoundary.metadata,
        CatalogueBoundary.request,
        CatalogueBoundary.audit,
        CatalogueBoundary.beforeCommit,
      ]) {
        final failed = CatalogueMetadata(
          auth,
          fault: (at) {
            if (at == point) throw StateError('Synthetic failure');
          },
        );
        await rejects(() => failed.apply(token, barcode), StateError);
        equal(await count('product_barcodes'), 0);
        equal(await count('auth_requests'), requests);
        equal(await count('auth_events'), events);
      }
      await rejects(
        () => CatalogueMetadata(
          auth,
          fault: (at) {
            if (at == CatalogueBoundary.afterCommit)
              throw StateError('Lost response');
          },
        ).apply(token, barcode),
        StateError,
      );
      await Future.wait([
        for (var i = 0; i < 4; i++) metadata.apply(token, barcode),
      ]);
      equal(await count('product_barcodes'), 1);
      equal((await catalogue.resolveBarcode(cashier, '000123'))!.id, ids[0]);
      equal(await catalogue.resolveBarcode(cashier, '123'), null);
      equal(
        (await catalogue.read(cashier, search: '000123')).items.single.id,
        ids[0],
      );
      equal((await metadata.details(token, ids[0])).barcodes.single, '000123');
      await metadata.dismiss(token, barcode);
      final duplicate = CatalogueCommand(
        key(4),
        'barcode',
        '000123',
        productId: ids[1],
      );
      await metadata.stage(token, duplicate);
      await rejects(() => metadata.apply(token, duplicate));
      equal((await catalogue.resolveBarcode(token, '000123'))!.id, ids[0]);
      equal((await metadata.pending(token))!.saved, false);
      await metadata.dismiss(token, duplicate);
      await rejects(() => metadata.apply(token, duplicate), StateError);
      for (final code in ['123', 'ABC', 'abc']) {
        final command = CatalogueCommand(
          key(10 + code.codeUnitAt(0)),
          'barcode',
          code,
          productId: ids[1],
        );
        await metadata.stage(token, command);
        await metadata.apply(token, command);
        await metadata.dismiss(token, command);
      }
      equal(await count('product_barcodes'), 4);
      final raceA = CatalogueCommand(
        key(200),
        'barcode',
        'RACE',
        productId: ids[0],
      );
      final raceB = CatalogueCommand(
        key(201),
        'barcode',
        'RACE',
        productId: ids[1],
      );
      await metadata.stage(token, raceA);
      await metadata.stage(manager, raceB);
      final outcomes = await Future.wait([
        metadata
            .apply(token, raceA)
            .then((_) => true, onError: (Object _) => false),
        metadata
            .apply(manager, raceB)
            .then((_) => true, onError: (Object _) => false),
      ]);
      equal(outcomes.where((ok) => ok).length, 1);
      equal(
        (await catalogue.resolveBarcode(cashier, 'RACE'))!.id,
        outcomes[0] ? ids[0] : ids[1],
      );
      equal(await count('product_barcodes'), 5);
      await metadata.dismiss(token, raceA);
      await metadata.dismiss(manager, raceB);
      final duplicateCategory = CatalogueCommand(key(5), 'category', 'rice');
      await metadata.stage(token, duplicateCategory);
      await rejects(() => metadata.apply(token, duplicateCategory));
      await metadata.dismiss(token, duplicateCategory);
      equal(await count('catalogue_categories'), 1);
      await rejects(
        () => db.customStatement(
          "UPDATE product_barcodes SET product_id=? WHERE barcode='000123'",
          [ids[1]],
        ),
      );
      await rejects(
        () => db.customStatement(
          "DELETE FROM product_barcodes WHERE barcode='000123'",
        ),
      );
      await rejects(
        () => db.customStatement("UPDATE product_categories SET product_id=?", [
          ids[1],
        ]),
      );
      await rejects(
        () => db.customStatement("DELETE FROM catalogue_categories"),
      );
      // Direct SQL duplicates fail before they can replace scanner identity.
      await rejects(
        () => db.customStatement(
          "INSERT INTO product_barcodes VALUES ('000123',?,?)",
          [ids[1], '${duplicate.requestId}:save'],
        ),
      );
      equal(
        (await db.customSelect('SELECT * FROM catalogue_reconciliation').get())
            .length,
        0,
      );
      await rejects(
        () => db.transaction(() async {
          final request = '${key(300)}:save';
          await db.customStatement(
            'INSERT INTO auth_requests VALUES (?,?,?,?)',
            [
              request,
              'catalogue_barcode',
              'admin',
              List.filled(64, '0').join(),
            ],
          );
          await db.customStatement(
            'INSERT INTO product_barcodes VALUES (?,?,?)',
            ['WRONG', ids[0], request],
          );
          await db.customStatement(
            'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
            [
              0,
              'admin',
              'catalogue_barcode',
              request,
              jsonEncode(
                CatalogueCommand(
                  key(300),
                  'barcode',
                  'OTHER',
                  productId: ids[0],
                ).json,
              ),
            ],
          );
          equal(
            (await db
                    .customSelect('SELECT * FROM catalogue_reconciliation')
                    .get())
                .single
                .read<String>('problem'),
            'barcode',
          );
          throw StateError('Rollback intentionally mismatched audit fixture');
        }),
        StateError,
      );
      equal(
        (await db.customSelect('SELECT * FROM catalogue_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
      for (final table in [
        'documents',
        'stock_movements',
        'money_events',
        'party_entries',
      ])
        equal(await count(table), 0);
      await auth.logout(token);
      await rejects(
        () => metadata.apply(token, barcode),
        AuthenticationFailure,
      );
    });
    print(
      'PASS: $checks actual catalogue metadata SQLite assertions; exact barcode identity, atomic audit, roles and no financial effects.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
