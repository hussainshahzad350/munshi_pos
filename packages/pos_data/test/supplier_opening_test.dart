import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/supplier_opening.dart';
import 'package:pos_data/suppliers.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/recovery.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f, {Type? type}) async {
  try {
    await f();
  } catch (e) {
    if (type != null && e.runtimeType != type) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

SupplierOpeningCommand command(
  int n, {
  String supplier = 'a',
  String position = 'payable',
  int amount = 200000,
}) => SupplierOpeningCommand(
  'supplier-opening-${n.toRadixString(16).padLeft(32, '0')}',
  supplier,
  'Synthetic $supplier',
  position,
  amount,
  '2026-11-07',
  'Synthetic cutover statement',
);
Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_supplier_opening_',
  );
  final dataHome = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    dataHome,
    accountSql(),
    restoreAuthority: (r) async {
      if (r.actor != 'synthetic-test-admin') throw StateError('Denied');
    },
  );
  try {
    await owner.start();
    await owner.use((db) async {
      var now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final auth = Authentication(
        db,
        AuthRuntime(wallMillis: () => now, elapsedMillis: () => 0),
      );
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic Admin',
        pin: '468135',
      );
      final token = await auth.login('owner', '468135'),
          service = SupplierOpenings(auth),
          writer = PositiveStockWriter(db, (_, _, _) async {});
      await db.customStatement(
        "INSERT INTO parties VALUES ('a','supplier','Synthetic a'),('b','supplier','Synthetic b'),('c','supplier','Synthetic c'),('d','supplier','Synthetic d'),('x','supplier','Synthetic x'),('customer','customer','Synthetic customer')",
      );
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g')",
      );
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
      equal((await service.limits(token)).length, 0);
      await rejects(
        () => service.stage(token, command(1)),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.reviewLimit(manager, 'bad', 'manager', 200000),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.reviewLimit(token, 'bad', 'cashier', 200000),
        type: ArgumentError,
      );
      await service.reviewLimit(token, 'admin-limit', 'admin', 200000);
      await service.reviewLimit(token, 'manager-limit', 'manager', 199999);
      await rejects(
        () => service.stage(manager, command(1, position: 'advance')),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.pending(cashier),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.stage(
          token,
          command(1, position: 'advance', amount: 200001),
        ),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.stage(token, command(1, supplier: 'customer')),
        type: StateError,
      );
      for (final invalid in [
        () => command(1, amount: -1),
        () => command(1, amount: 0),
        () => command(1, position: 'balanced', amount: 1),
        () => command(1, position: 'unknown'),
      ]) {
        try {
          invalid();
          throw StateError('Expected invalid command');
        } on ArgumentError {
          checks++;
        }
      }
      await service.stage(token, command(1));
      await service.stage(token, command(1));
      equal((await service.pending(token))!.saved, false);
      await rejects(() => service.stage(token, command(2)), type: StateError);
      await rejects(
        () => service.post(token, command(1)),
        type: AuthenticationFailure,
      );
      await rejects(
        () => service.approve(token, '123456', command(1)),
        type: AuthenticationFailure,
      );
      await db.customStatement(
        "UPDATE parties SET name='Changed a' WHERE id='a'",
      );
      await rejects(
        () => service.approve(token, '468135', command(1)),
        type: StateError,
      );
      await db.customStatement(
        "UPDATE parties SET name='Synthetic a' WHERE id='a'",
      );
      var grant = await service.approve(token, '468135', command(1));
      now += 31000;
      await rejects(
        () => service.post(token, command(1), approval: grant),
        type: AuthenticationFailure,
      );
      grant = await service.approve(token, '468135', command(1));
      await service.reviewLimit(token, 'admin-limit2', 'admin', 200000);
      await rejects(
        () => service.post(token, command(1), approval: grant),
        type: AuthenticationFailure,
      );
      grant = await service.approve(token, '468135', command(1));
      await writer.supplierOpening(
        requestId: 'unrelated',
        actor: 'admin',
        date: '2026-11-07',
        supplierId: 'x',
        amountPaisa: 1,
        note: 'Synthetic unrelated opening',
      );
      await rejects(
        () => service.post(token, command(1), approval: grant),
        type: AuthenticationFailure,
      );
      for (final point in SupplierOpeningBoundary.values.where(
        (p) => ![
          SupplierOpeningBoundary.staged,
          SupplierOpeningBoundary.afterCommit,
        ].contains(p),
      )) {
        grant = await service.approve(token, '468135', command(1));
        await rejects(
          () => SupplierOpenings(
            auth,
            fault: (at) {
              if (at == point) throw StateError('Synthetic rollback');
            },
          ).post(token, command(1), approval: grant),
          type: StateError,
        );
        equal(
          (await db
                  .customSelect(
                    "SELECT * FROM party_entries WHERE party_id='a'",
                  )
                  .get())
              .length,
          0,
        );
        equal(
          (await db
                  .customSelect(
                    "SELECT * FROM auth_approvals WHERE consumed_document_id='supplier_opening:${command(1).requestId}'",
                  )
                  .get())
              .length,
          0,
        );
        equal((await service.pending(token))!.saved, false);
      }
      grant = await service.approve(token, '468135', command(1));
      await rejects(
        () => SupplierOpenings(
          auth,
          fault: (at) {
            if (at == SupplierOpeningBoundary.afterCommit)
              throw StateError('Synthetic lost response');
          },
        ).post(token, command(1), approval: grant),
        type: StateError,
      );
      equal((await service.pending(token))!.saved, true);
      await rejects(
        () => service.dismiss(token, command(1), saved: false),
        type: StateError,
      );
      equal(
        (await Future.wait([
          service.post(token, command(1)),
          service.post(token, command(1)),
        ])).toSet().length,
        1,
      );
      equal(
        (await Suppliers(auth).review(token, 'a')).supplier.signedPaisa,
        200000,
      );
      for (final table in [
        'money_events',
        'stock_movements',
        'sales',
        'purchase_sources',
      ])
        equal((await db.customSelect('SELECT * FROM $table').get()).length, 0);
      equal(
        (await db
                .customSelect('SELECT net_sales_paisa FROM recorded_earnings')
                .getSingle())
            .read<int>('net_sales_paisa'),
        0,
      );
      await rejects(
        () => db.customStatement(
          "UPDATE party_entries SET amount_paisa=0 WHERE party_id='a'",
        ),
      );
      await rejects(
        () =>
            db.customStatement("DELETE FROM party_entries WHERE party_id='a'"),
      );
      await service.dismiss(token, command(1), saved: true);
      await rejects(() => service.stage(token, command(2)), type: StateError);
      // An unaccepted source is not activity; its later acceptance offsets the opening advance once.
      final source = await writer.savePurchase(
        requestId: 'b-source',
        actor: 'admin',
        date: '2026-11-07',
        supplierId: 'b',
        productId: 'rice',
        quantityBase: 10000,
        totalCostPaisa: 1000000,
      );
      equal(await service.hasActivity(token, 'b'), false);
      await service.reviewLimit(token, 'manager-limit2', 'manager', 200000);
      final advance = command(3, supplier: 'b', position: 'advance');
      await service.stage(manager, advance);
      grant = await service.approve(manager, '246802', advance);
      await auth.changeUser(token, 'manager', role: 'cashier');
      await rejects(
        () => service.post(manager, advance, approval: grant),
        type: AuthenticationFailure,
      );
      final demoted = await auth.login('manager', '246802');
      await rejects(
        () => service.pending(demoted),
        type: AuthenticationFailure,
      );
      await auth.changeUser(token, 'manager', role: 'manager');
      final fresh = await auth.login('manager', '246802');
      grant = await service.approve(fresh, '246802', advance);
      await service.post(fresh, advance, approval: grant);
      equal(
        (await Suppliers(auth).review(token, 'b')).supplier.signedPaisa,
        -200000,
      );
      await writer.accept(
        requestId: 'b-accept',
        actor: 'admin',
        date: '2026-11-07',
        sourceId: source,
        quantityBase: 10000,
      );
      equal(
        (await Suppliers(auth).review(token, 'b')).supplier.signedPaisa,
        800000,
      );
      await service.post(fresh, advance);
      equal(
        (await Suppliers(auth).review(token, 'b')).supplier.signedPaisa,
        800000,
      );
      final zero = command(4, supplier: 'c', position: 'balanced', amount: 0);
      await service.stage(token, zero);
      grant = await service.approve(token, '468135', zero);
      await service.post(token, zero, approval: grant);
      equal(await service.hasActivity(token, 'c'), true);
      await service.dismiss(token, zero, saved: true);
      await rejects(
        () => service.stage(
          token,
          command(5, supplier: 'c', position: 'balanced', amount: 0),
        ),
        type: StateError,
      );
      await db.customStatement(
        "INSERT INTO parties VALUES ('received','supplier','Synthetic received'),('paid','supplier','Synthetic paid'),('raced','supplier','Synthetic raced')",
      );
      final received = await writer.savePurchase(
        requestId: 'received-source',
        actor: 'admin',
        date: '2026-11-07',
        supplierId: 'received',
        productId: 'rice',
        quantityBase: 1,
        totalCostPaisa: 0,
      );
      await writer.accept(
        requestId: 'received-zero',
        actor: 'admin',
        date: '2026-11-07',
        sourceId: received,
        quantityBase: 1,
      );
      equal(
        (await Suppliers(auth).review(token, 'received')).supplier.signedPaisa,
        0,
      );
      await rejects(
        () => service.stage(token, command(20, supplier: 'received')),
        type: StateError,
      );
      await db.customStatement(
        "INSERT INTO money_accounts VALUES ('bank','Synthetic shop bank','bank',0)",
      );
      await writer.accountOpening(
        requestId: 'bank',
        actor: 'admin',
        date: '2026-11-01',
        accountId: 'bank',
        amountPaisa: 100000,
        note: 'Synthetic bank opening',
      );
      await writer.paySupplier(
        requestId: 'paid',
        actor: 'admin',
        date: '2026-11-07',
        supplierId: 'paid',
        accountId: 'bank',
        amountPaisa: 1,
        reason: 'Synthetic recorded payment',
      );
      await rejects(
        () => service.stage(token, command(21, supplier: 'paid')),
        type: StateError,
      );
      equal(
        (await db
                .customSelect(
                  "SELECT * FROM party_entries WHERE party_id='paid'",
                )
                .get())
            .length,
        1,
      );
      final raced = command(22, supplier: 'raced');
      await service.stage(token, raced);
      grant = await service.approve(token, '468135', raced);
      await writer.paySupplier(
        requestId: 'raced',
        actor: 'admin',
        date: '2026-11-07',
        supplierId: 'raced',
        accountId: 'bank',
        amountPaisa: 1,
        reason: 'Synthetic intervening payment',
      );
      await rejects(
        () => service.post(token, raced, approval: grant),
        type: StateError,
      );
      await service.dismiss(token, raced, saved: false);
      equal(
        (await db
                .customSelect(
                  "SELECT * FROM party_entries WHERE party_id='raced'",
                )
                .get())
            .length,
        1,
      );
      final penny = command(6, supplier: 'd', position: 'advance', amount: 1);
      await service.stage(token, penny);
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
    await owner.dispose();
    owner = ApplicationDatabase(
      dataHome,
      accountSql(),
      restoreAuthority: (r) async {
        if (r.actor != 'synthetic-test-admin') throw StateError('Denied');
      },
    );
    await owner.start();
    final backup = Directory('${root.path}/selected'),
        manifest = await owner.backup(Directory('${root.path}/selected'));
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135'),
          service = SupplierOpenings(auth);
      final pending = (await service.pending(token))!;
      equal(pending.saved, false);
      equal(pending.command.amountPaisa, -1);
      final grant = await service.approve(token, '468135', pending.command);
      await service.post(token, pending.command, approval: grant);
    });
    equal(
      (await owner.restore(
        backup,
        RestoreRequest(
          'supplier-opening-restore',
          'synthetic-test-admin',
          'Synthetic original position restore',
          manifest.databaseSha256,
        ),
      )).outcome,
      RestoreOutcome.installed,
    );
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135'),
          service = SupplierOpenings(auth);
      final pending = (await service.pending(token))!;
      equal(pending.saved, false);
      await rejects(
        () => service.post(token, pending.command),
        type: AuthenticationFailure,
      );
      final grant = await service.approve(token, '468135', pending.command);
      await service.post(token, pending.command, approval: grant);
      await service.post(token, pending.command);
      equal(
        (await Suppliers(auth).review(token, 'd')).supplier.signedPaisa,
        -1,
      );
      equal(
        (await db
                .customSelect("SELECT * FROM party_entries WHERE party_id='d'")
                .get())
            .length,
        1,
      );
      await service.dismiss(token, pending.command, saved: true);
      equal(await service.pending(token), null);
      final closed = command(7, supplier: 'd', position: 'advance', amount: 1);
      await rejects(() => service.stage(token, closed), type: StateError);
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    print(
      'PASS: $checks actual supplier opening SQLite/Argon2id assertions: signed positions/zero, inclusive caps, approval expiry/staleness, original-only cutoff, atomic rollback/replay, advance offset once, role/cancel and actual restore.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
