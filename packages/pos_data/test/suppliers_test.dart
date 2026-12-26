import 'dart:io';
import 'dart:convert';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/suppliers.dart';
import 'package:pos_data/positive_stock.dart';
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

class Rollback implements Exception {}

Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_suppliers_',
  );
  final home = Directory('${root.path}/home');
  var owner = ApplicationDatabase(
    home,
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
          service = Suppliers(auth),
          writer = PositiveStockWriter(db, (_, _, _) async {});
      equal((await service.list(token)).items.length, 0);
      await db.customStatement(
        "INSERT INTO parties VALUES ('a','supplier','Synthetic supplier'),('b','supplier','Synthetic advance'),('c','supplier','100%_special'),('d','customer','Hidden customer')",
      );
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g')",
      );
      await db.customStatement(
        "INSERT INTO money_accounts VALUES ('bank','Synthetic shop bank','bank',0)",
      );
      await writer.accountOpening(
        requestId: 'bank-opening',
        actor: 'admin',
        date: '2026-11-01',
        accountId: 'bank',
        amountPaisa: 1000000,
        note: 'Synthetic opening',
      );
      await writer.paySupplier(
        requestId: 'advance-a',
        actor: 'admin',
        date: '2026-11-02',
        supplierId: 'a',
        accountId: 'bank',
        amountPaisa: 200000,
        reason: 'Synthetic advance',
      );
      var review = await service.review(token, 'a');
      equal(review.supplier.signedPaisa, -200000);
      equal(review.supplier.amountPaisa, 200000);
      equal(review.supplier.isAdvance, true);
      equal(review.entries.single.amountPaisa, -200000);
      final first = await writer.savePurchase(
        requestId: 'one',
        actor: 'admin',
        date: '2026-11-03',
        supplierId: 'a',
        productId: 'rice',
        quantityBase: 100000,
        totalCostPaisa: 1000000,
      );
      equal((await service.review(token, 'a')).supplier.signedPaisa, -200000);
      var source = await service.purchase(token, 'a', first);
      equal(source.purchase.notAcceptedBase, 100000);
      equal(source.purchase.acceptedCostPaisa, 0);
      equal(source.receipts.length, 0);
      await writer.accept(
        requestId: 'receipt-1',
        actor: 'admin',
        date: '2026-11-04',
        sourceId: first,
        quantityBase: 95000,
      );
      final second = await writer.savePurchase(
        requestId: 'two',
        actor: 'admin',
        date: '2026-11-05',
        supplierId: 'a',
        productId: 'rice',
        quantityBase: 5000,
        totalCostPaisa: 50000,
      );
      await writer.paySupplier(
        requestId: 'advance-b',
        actor: 'admin',
        date: '2026-11-02',
        supplierId: 'b',
        accountId: 'bank',
        amountPaisa: 100,
        reason: 'Synthetic separate advance',
      );
      Future<String> financial() async => jsonEncode([
        for (final table in [
          'documents',
          'requests',
          'audit_events',
          'party_entries',
          'money_events',
          'money_operations',
          'stock_movements',
          'stock_balances',
          'purchase_sources',
          'accepted_receipts',
        ])
          (await db.customSelect('SELECT * FROM $table ORDER BY 1').get())
              .map((r) => r.data)
              .toList(),
      ]);
      final before = await financial();
      final page = await service.list(token, limit: 2);
      equal(page.items.map((s) => s.id).join(','), 'a,b');
      equal(page.nextId, 'b');
      equal(page.items.first.signedPaisa, 750000);
      equal(page.items.last.signedPaisa, -100);
      equal(
        (await service.list(
          token,
          afterId: page.nextId,
          limit: 2,
        )).items.single.id,
        'c',
      );
      equal((await service.list(token, search: '%_')).items.single.id, 'c');
      equal(
        (await service.list(
          token,
          search: 'SYNTHETIC SUPPLIER',
        )).items.single.id,
        'a',
      );
      equal((await service.list(token, search: "' OR 1=1 --")).items.length, 0);
      equal((await service.review(token, 'c')).supplier.signedPaisa, 0);
      await rejects(() => service.review(token, 'd'), type: StateError);
      await rejects(() => service.list(token, limit: 0), type: ArgumentError);
      await rejects(() => service.list(token, limit: 101), type: ArgumentError);
      await rejects(
        () => service.list(token, search: 'x' * 161),
        type: ArgumentError,
      );
      review = await service.review(token, 'a', limit: 1);
      equal(review.entries.single.amountPaisa, 950000);
      equal(review.entries.single.role, 'charge');
      equal(review.purchases.single.id, second);
      equal(review.nextSourceId, second);
      final older = await service.review(
        token,
        'a',
        entryAfterId: review.nextEntryId,
        sourceAfterId: review.nextSourceId,
        limit: 1,
      );
      equal(older.entries.single.amountPaisa, -200000);
      equal(older.nextEntryId, null);
      equal(older.purchases.single.id, first);
      equal(older.nextSourceId, null);
      source = await service.purchase(token, 'a', first, limit: 1);
      equal(source.purchase.orderedBase, 100000);
      equal(source.purchase.acceptedBase, 95000);
      equal(source.purchase.notAcceptedBase, 5000);
      equal(source.purchase.acceptedCostPaisa, 950000);
      equal(source.purchase.totalCostPaisa, 1000000);
      equal(source.purchase.baseUnit, 'g');
      equal(source.receipts.single.quantityBase, 95000);
      equal(source.receipts.single.costPaisa, 950000);
      await rejects(
        () => service.purchase(token, 'b', first),
        type: StateError,
      );
      await rejects(
        () => service.review(token, 'b', entryAfterId: review.nextEntryId),
        type: StateError,
      );
      await rejects(
        () => service.review(token, 'b', sourceAfterId: first),
        type: StateError,
      );
      await rejects(
        () => service.purchase(
          token,
          'a',
          second,
          afterId: source.receipts.single.id,
        ),
        type: StateError,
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
        final session = await auth.login(role, '246802');
        if (role == 'manager') {
          equal((await service.list(session)).items.length, 3);
          equal(
            (await service.purchase(session, 'a', first)).receipts.length,
            1,
          );
        } else {
          await rejects(
            () => service.list(session),
            type: AuthenticationFailure,
          );
          await rejects(
            () => service.review(session, 'a'),
            type: AuthenticationFailure,
          );
          await rejects(
            () => service.purchase(session, 'a', first),
            type: AuthenticationFailure,
          );
        }
        await auth.logout(session);
        await rejects(
          () => service.review(session, 'a'),
          type: AuthenticationFailure,
        );
      }
      equal(await financial(), before);
      // Deliberately inconsistent synthetic source rolls back without editing history.
      try {
        await db.transaction(() async {
          await db.customStatement(
            "INSERT INTO documents VALUES ('bad','bad','receipt','admin','2026-11-07','2026-11-07T00:00:00Z','Asia/Karachi','Synthetic broken charge',NULL)",
          );
          await db.customStatement(
            "INSERT INTO party_entries VALUES ('bad','bad','a','charge',1)",
          );
          await rejects(() => service.review(token, 'a'), type: StateError);
          await rejects(() => service.list(token), type: StateError);
          throw Rollback();
        });
      } on Rollback {}
      equal(await financial(), before);
      final zeroSource = await writer.savePurchase(
        requestId: 'zero',
        actor: 'admin',
        date: '2026-11-05',
        supplierId: 'c',
        productId: 'rice',
        quantityBase: 1000,
        totalCostPaisa: 0,
      );
      try {
        await db.transaction(() async {
          await db.customStatement(
            "INSERT INTO documents VALUES ('zero-receipt','zero-receipt','receipt','admin','2026-11-07','2026-11-07T00:00:00Z','Asia/Karachi','Synthetic missing zero charge',NULL)",
          );
          await db.customStatement(
            "INSERT INTO requests VALUES ('zero-receipt','[]','zero-receipt')",
          );
          await db.customStatement(
            "INSERT INTO audit_events VALUES ('zero-receipt','zero-receipt','admin','accepted_receipt','[]')",
          );
          await db.customStatement(
            "INSERT INTO accepted_receipts VALUES ('zero-receipt',?,1,0)",
            [zeroSource],
          );
          await db.customStatement(
            "INSERT INTO stock_movements VALUES ('zero-receipt:accepted','zero-receipt','rice','saleable','accepted',1,0)",
          );
          equal(
            (await db
                    .customSelect(
                      "SELECT * FROM receipt_reconciliation WHERE document_id='zero-receipt'",
                    )
                    .get())
                .length,
            0,
          );
          await rejects(() => service.review(token, 'c'), type: StateError);
          throw Rollback();
        });
      } on Rollback {}
      equal(
        (await service.purchase(token, 'c', zeroSource)).receipts.length,
        0,
      );
      final activeManager = await auth.login('manager', '246802');
      await auth.changeUser(token, 'manager', role: 'cashier');
      await rejects(
        () => service.list(activeManager),
        type: AuthenticationFailure,
      );
      final demoted = await auth.login('manager', '246802');
      await rejects(
        () => service.purchase(demoted, 'a', first),
        type: AuthenticationFailure,
      );
      await writer.accept(
        requestId: 'receipt-2',
        actor: 'admin',
        date: '2026-11-06',
        sourceId: first,
        quantityBase: 5000,
      );
      equal((await service.review(token, 'a')).supplier.signedPaisa, 800000);
      source = await service.purchase(token, 'a', first, limit: 1);
      equal(source.receipts.single.quantityBase, 5000);
      final prior = await service.purchase(
        token,
        'a',
        first,
        afterId: source.nextId,
        limit: 1,
      );
      equal(prior.receipts.single.quantityBase, 95000);
      equal(prior.nextId, null);
      equal(source.purchase.notAcceptedBase, 0);
      equal(source.purchase.acceptedCostPaisa, 1000000);
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM receipt_reconciliation').get())
            .length,
        0,
      );
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      home,
      accountSql(),
      restoreAuthority: (_) async => throw StateError('Denied'),
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          session = await auth.login('owner', '468135');
      equal(
        (await Suppliers(auth).review(session, 'a')).supplier.signedPaisa,
        800000,
      );
      await auth.logout(session);
      await rejects(
        () => Suppliers(auth).list(session),
        type: AuthenticationFailure,
      );
    });
    print(
      'PASS: $checks actual supplier SQLite/Argon2id assertions: signed advance/payable, partial acceptance, source/receipt/ledger pages, scope/role checks, source corruption rejection, unchanged finances and restart. Read-only slice; no new posting claim.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
