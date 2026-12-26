import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/purchase_source_command.dart';
import 'package:pos_data/purchase_sources.dart';
import 'package:pos_data/suppliers.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

void check(bool condition, String detail) {
  if (!condition) throw StateError(detail);
}

Future<void> rejects(Future<Object?> Function() action, Type type) async {
  try {
    await action();
  } catch (error) {
    if (error.runtimeType != type) rethrow;
    return;
  }
  throw StateError('Expected rejection: $type');
}

PurchaseSourceCommand command({String quantity = '10', String unit = 'kg'}) =>
    PurchaseSourceCommand(
      requestId: 'purchase-00000000000000000000000000000001',
      supplierId: 'supplier',
      supplierName: 'Synthetic supplier',
      productId: 'rice',
      productName: 'Rice premium',
      baseUnit: 'g',
      unit: unit,
      quantityText: quantity,
      date: '2026-11-12',
      reference: 'Synthetic invoice 1',
      totalCostPaisa: 250000,
    );

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_purchase_source_',
  );
  final dataHome = Directory('${root.path}/home');
  ApplicationDatabase open() => ApplicationDatabase(
    dataHome,
    accountSql(),
    restoreAuthority: (_) async => throw StateError('Denied'),
  );
  var owner = open();
  final purchase = command();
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
      final admin = await auth.login('owner', '468135');
      for (final role in ['manager', 'cashier']) {
        await auth.createUser(
          adminSession: admin,
          requestId: role,
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
      }
      final manager = await auth.login('manager', '246802');
      final cashier = await auth.login('cashier', '246802');
      final service = PurchaseSources(auth);
      await db.customStatement(
        "INSERT INTO parties VALUES ('supplier','supplier','Synthetic supplier')",
      );
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g')",
      );
      check(purchase.quantityBase == 10000, 'kg conversion');
      await rejects(() async => command(unit: 'L'), ArgumentError);
      await rejects(() async => command(quantity: '0.0001'), FormatException);
      await rejects(
        () => service.stage(cashier, purchase),
        AuthenticationFailure,
      );
      await rejects(() => service.post(manager, purchase), StateError);
      await service.stage(manager, purchase);
      await service.stage(manager, purchase);
      await rejects(
        () => service.stage(manager, command(quantity: '11')),
        StateError,
      );
      await rejects(() => service.post(admin, purchase), StateError);
      await db.customStatement(
        "UPDATE products SET name='Changed' WHERE id='rice'",
      );
      await rejects(() => service.post(manager, purchase), StateError);
      await db.customStatement(
        "UPDATE products SET name='Rice premium' WHERE id='rice'",
      );
      for (final point in [
        PurchaseSourceBoundary.source,
        PurchaseSourceBoundary.request,
        PurchaseSourceBoundary.audit,
        PurchaseSourceBoundary.beforeCommit,
      ]) {
        final failing = PurchaseSources(
          auth,
          fault: (at) {
            if (at == point) throw StateError('Synthetic interruption');
          },
        );
        await rejects(() => failing.post(manager, purchase), StateError);
        for (final table in [
          'purchase_sources',
          'documents',
          'requests',
          'audit_events',
        ]) {
          check(
            (await db.customSelect('SELECT * FROM $table').get()).isEmpty,
            'Rollback $point: $table',
          );
        }
        check(
          !(await service.pending(manager))!.saved,
          'Draft survives rollback',
        );
      }
      final lost = PurchaseSources(
        auth,
        fault: (at) {
          if (at == PurchaseSourceBoundary.afterCommit)
            throw StateError('Synthetic lost reply');
        },
      );
      await rejects(() => lost.post(manager, purchase), StateError);
      check(
        (await service.pending(manager))!.saved,
        'Saved review survives lost reply',
      );
      await rejects(
        () => service.dismiss(manager, purchase, saved: false),
        StateError,
      );
      final ids = await Future.wait([
        service.post(manager, purchase),
        service.post(manager, purchase),
      ]);
      check(ids.toSet().length == 1, 'Concurrent replay');
      for (final table in [
        'stock_movements',
        'stock_balances',
        'party_entries',
        'money_events',
        'accepted_receipts',
      ]) {
        check(
          (await db.customSelect('SELECT * FROM $table').get()).isEmpty,
          'Source has no effect: $table',
        );
      }
      check(
        (await Suppliers(
              auth,
            ).review(admin, 'supplier')).supplier.signedPaisa ==
            0,
        'Source has no payable',
      );
    });
    await owner.dispose();
    owner = open();
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime());
      final manager = await auth.login('manager', '246802');
      final service = PurchaseSources(auth);
      final pending = (await service.pending(manager))!;
      check(
        pending.saved && pending.command.reference == 'Synthetic invoice 1',
        'Exact restart',
      );
      final id = await service.post(manager, pending.command);
      await service.dismiss(manager, pending.command, saved: true);
      await db.customStatement(
        "UPDATE parties SET name='Renamed supplier' WHERE id='supplier'",
      );
      await db.customStatement(
        "UPDATE products SET name='Renamed rice',base_unit='pc' WHERE id='rice'",
      );
      final read = Suppliers(auth);
      final original = (await read.purchase(manager, 'supplier', id)).purchase;
      check(
        original.snapshot!.supplierName == 'Synthetic supplier' &&
            original.productName == 'Rice premium' &&
            original.baseUnit == 'g' &&
            original.snapshot!.unit == 'kg',
        'Historical snapshot survives catalogue changes',
      );
      final writer = PositiveStockWriter(db, (_, _, _) async {});
      Future<String> accept() => writer.accept(
        requestId: 'receive',
        actor: 'manager',
        date: '2026-11-12',
        sourceId: id,
        quantityBase: 4000,
      );
      await rejects(accept, StateError);
      check(
        (await db.customSelect('SELECT * FROM accepted_receipts').get())
            .isEmpty,
        'Dimension mismatch rollback',
      );
      await db.customStatement(
        "UPDATE products SET base_unit='g' WHERE id='rice'",
      );
      await accept();
      await accept();
      final result = await read.purchase(manager, 'supplier', id);
      check(
        result.supplier.signedPaisa == 100000,
        'Only accepted cost becomes payable',
      );
      check(
        result.purchase.notAcceptedBase == 6000 &&
            result.receipts.single.quantityBase == 4000,
        'Partial receipt',
      );
      check(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .isEmpty,
        'Stock reconciles',
      );
      check(
        (await db.customSelect('SELECT * FROM receipt_reconciliation').get())
            .isEmpty,
        'Receipt reconciles',
      );
      check(
        (await db.customSelect('PRAGMA foreign_key_check').get()).isEmpty,
        'Foreign keys',
      );
    });
    print(
      'PASS: actual reviewed purchase source, role and identity checks, rollback at four boundaries, replay/restart, immutable snapshots and partial acceptance.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
