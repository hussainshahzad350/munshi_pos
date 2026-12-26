import 'dart:io';
import 'dart:convert';
import 'package:pos_core/product_templates.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/product_creation.dart';
import 'package:pos_data/positive_stock.dart';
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
    if (type != null && e.runtimeType != type) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

Future<void> main() async {
  final root = Directory.current.createTempSync(
        'synthetic_recovery_product_templates_',
      ),
      home = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    home,
    catalogueSql(),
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
        name: 'Synthetic owner',
        pin: '468135',
      );
      final session = await auth.login('owner', '468135'),
          service = ProductCreation(auth);
      final legacy = ProductCommand(
        'product-00000000000000000000000000000001',
        'Existing sealed rice 25 kg',
        'pc',
      );
      equal(legacy.values.length, 3);
      await service.stage(session, legacy);
      await service.post(session, legacy);
      await service.dismiss(session, legacy);
      await PositiveStockWriter(db, (_, _, _) async {}).openingStock(
        requestId: 'stock',
        actor: 'admin',
        date: '2026-11-02',
        productId: legacy.productId,
        quantityBase: 2,
        valuePaisa: 100000,
      );
      final before = jsonEncode(
        (await db.customSelect('SELECT * FROM stock_movements').get())
            .map((row) => row.data)
            .toList(),
      );
      final suggested = ProductTemplate.find('loose-weight', 1);
      final draft = suggested.apply(
        ProductIdentityDraft('Edited other rice 25 kg', 'pc'),
        useSuggestion: false,
      );
      final command = ProductCommand(
        'product-00000000000000000000000000000002',
        draft.name,
        draft.baseUnit!,
        templateId: suggested.id,
        templateRevision: 1,
      );
      equal(command.values.length, 5);
      await service.stage(session, command);
      await rejects(
        () => service.post(
          session,
          ProductCommand(command.requestId, command.name, command.baseUnit),
        ),
        StateError,
      );
      await service.post(session, command);
      await service.post(session, command);
      equal(
        (await service.pending(session))!.command.templateId,
        'loose-weight',
      );
      equal((await service.pending(session))!.command.baseUnit, 'pc');
      equal(
        jsonEncode(
          (await db.customSelect('SELECT * FROM stock_movements').get())
              .map((row) => row.data)
              .toList(),
        ),
        before,
      );
      equal(
        (await db
                .customSelect(
                  "SELECT base_unit FROM products WHERE name='Existing sealed rice 25 kg'",
                )
                .getSingle())
            .read<String>('base_unit'),
        'pc',
      );
      equal(
        (await db.customSelect('SELECT count(*) n FROM products').getSingle())
            .read<int>('n'),
        2,
      );
      for (final table in [
        'money_events',
        'party_entries',
        'product_barcodes',
        'product_categories',
        'catalogue_categories',
      ]) {
        equal(
          (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
              .read<int>('n'),
          0,
        );
      }
      await rejects(
        () => db.customStatement(
          "UPDATE products SET base_unit='g' WHERE id=?",
          [legacy.productId],
        ),
      );
      await rejects(
        () async => ProductCommand(
          command.requestId,
          'Invalid',
          'pc',
          templateId: 'sealed-item',
        ),
        ArgumentError,
      );
      await rejects(
        () async => ProductCommand(
          command.requestId,
          'Invalid',
          'pc',
          templateId: 'sealed-item',
          templateRevision: 9,
        ),
        ArgumentError,
      );
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      catalogueSql(),
      restoreAuthority: (_) async => throw StateError('Denied'),
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          session = await Authentication(db, AuthRuntime()).needsSetup();
      equal(session, false);
      final token = await auth.login('owner', '468135'),
          service = ProductCreation(auth);
      final pending = (await service.pending(token))!;
      equal(pending.saved, true);
      equal(pending.command.templateId, 'loose-weight');
      equal(pending.command.templateRevision, 1);
      equal(pending.command.baseUnit, 'pc');
      await service.post(token, pending.command);
      await service.dismiss(token, pending.command);
      equal(
        (await db.customSelect('SELECT count(*) n FROM products').getSingle())
            .read<int>('n'),
        2,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM auth_reconciliation').get())
            .length,
        0,
      );
    });
    print(
      'PASS: $checks actual template product SQLite assertions; provenance/retry/restart, unchanged used units and no inferred stock or money.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
