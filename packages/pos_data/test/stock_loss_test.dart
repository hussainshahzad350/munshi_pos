import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/stock_loss.dart';
import 'package:pos_data/recovery.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(
  Future<Object?> Function() f, {
  bool auth = false,
  Type? type,
}) async {
  try {
    await f();
  } catch (e) {
    if (auth && e is! AuthenticationFailure) rethrow;
    if (type != null && e.runtimeType != type) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

StockLossInput input(
  int n, {
  String product = 'rice',
  String qty = '0.5',
  String unit = 'kg',
  String reason = 'damaged',
}) => StockLossInput(
  'stock-loss-${n.toRadixString(16).padLeft(32, '0')}',
  product,
  qty,
  unit,
  '2026-11-07',
  reason,
  'Synthetic counted loss',
);
Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_stock_loss_',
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
          service = StockLosses(auth),
          writer = PositiveStockWriter(db, (_, _, _) async {});
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g'),('oil','Oil 1 L','pc'),('water','Water','ml'),('empty','Empty','g')",
      );
      for (final p in ['rice', 'oil', 'water']) {
        await writer.openingStock(
          requestId: 'opening-$p',
          actor: 'admin',
          date: '2026-11-01',
          productId: p,
          quantityBase: p == 'oil' ? 3 : 2000,
          valuePaisa: p == 'oil' ? 1 : 50000,
        );
      }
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
      await rejects(() => service.prepare(token, input(1)), auth: true);
      await rejects(
        () => service.reviewLimit(manager, 'bad', 'manager', 12500),
        auth: true,
      );
      await rejects(() => service.reviewLimit(token, 'bad', 'cashier', 12500));
      await service.reviewLimit(token, 'limit', 'admin', 12500);
      await service.reviewLimit(token, 'limit-manager', 'manager', 12499);
      await rejects(() => service.prepare(manager, input(1)), auth: true);
      await rejects(() => service.pending(cashier), auth: true);
      for (final action in [
        () => input(1, qty: '0'),
        () => input(1, qty: '0.0001'),
        () => input(1, reason: 'expired'),
      ]) {
        try {
          action();
          throw StateError('Expected invalid input');
        } on ArgumentError {
          checks++;
        } on FormatException {
          checks++;
        }
      }
      await rejects(() => service.prepare(token, input(1, unit: 'L')));
      await rejects(() => service.prepare(token, input(1, qty: '3')));
      await rejects(() => service.prepare(token, input(1, product: 'empty')));
      var c = await service.prepare(token, input(1));
      equal(c.quantityBase, 500);
      equal(c.valuePaisa, 12500);
      equal(c.remainingQuantityBase, 1500);
      equal(c.remainingValuePaisa, 37500);
      equal(
        (await service.prepare(token, input(1))).payload('admin'),
        c.payload('admin'),
      );
      await rejects(() => service.prepare(token, input(2)));
      await rejects(() => service.post(token, c), auth: true);
      await rejects(() => service.approve(token, '123456', c), auth: true);
      var grant = await service.approve(token, '468135', c);
      now += 31000;
      await rejects(() => service.post(token, c, approval: grant), auth: true);
      grant = await service.approve(token, '468135', c);
      await service.reviewLimit(token, 'limit2', 'admin', 12500);
      await rejects(() => service.post(token, c, approval: grant), auth: true);
      grant = await service.approve(token, '468135', c);
      await db.customStatement(
        "INSERT INTO products VALUES ('other','Other','g')",
      );
      await writer.openingStock(
        requestId: 'unrelated',
        actor: 'admin',
        date: '2026-11-07',
        productId: 'other',
        quantityBase: 1,
        valuePaisa: 1,
      );
      await rejects(() => service.post(token, c, approval: grant), auth: true);
      for (final point in StockLossBoundary.values.where(
        (p) => ![
          StockLossBoundary.staged,
          StockLossBoundary.afterCommit,
        ].contains(p),
      )) {
        grant = await service.approve(token, '468135', c);
        await rejects(
          () => StockLosses(
            auth,
            fault: (at) {
              if (at == point) throw StateError('Synthetic interruption');
            },
          ).post(token, c, approval: grant),
        );
        equal(
          (await db.customSelect('SELECT * FROM stock_losses').get()).length,
          0,
        );
        equal(
          (await db
                  .customSelect(
                    "SELECT * FROM auth_approvals WHERE consumed_document_id='stock_loss:${c.requestId}'",
                  )
                  .get())
              .length,
          0,
        );
        equal((await service.pending(token))!.saved, false);
      }
      grant = await service.approve(token, '468135', c);
      await rejects(
        () => StockLosses(
          auth,
          fault: (at) {
            if (at == StockLossBoundary.afterCommit)
              throw StateError('Synthetic lost response');
          },
        ).post(token, c, approval: grant),
      );
      equal((await service.pending(token))!.saved, true);
      await rejects(() => service.dismiss(token, c, saved: false));
      equal(
        (await Future.wait([
          service.post(token, c),
          service.post(token, c),
        ])).toSet().length,
        1,
      );
      equal(
        (await db
                .customSelect('SELECT stock_loss_paisa FROM recorded_earnings')
                .getSingle())
            .read<int>('stock_loss_paisa'),
        12500,
      );
      for (final table in ['money_events', 'party_entries', 'sales'])
        equal((await db.customSelect('SELECT * FROM $table').get()).length, 0);
      await rejects(
        () => db.customStatement('UPDATE stock_losses SET cost_paisa=1'),
      );
      await rejects(() => db.customStatement('DELETE FROM stock_losses'));
      await service.dismiss(token, c, saved: true);
      // A stale review is rejected even after equal-cost replenishment restores quantity/value.
      c = await service.prepare(token, input(2));
      grant = await service.approve(token, '468135', c);
      await writer.loseStock(
        requestId: 'intervening',
        actor: 'admin',
        date: '2026-11-07',
        productId: 'rice',
        quantityBase: 500,
        reason: 'missing',
      );
      await rejects(
        () => service.post(token, c, approval: grant),
        type: StateError,
      );
      await rejects(
        () => service.approve(token, '468135', c),
        type: StateError,
      );
      await db.customStatement(
        "INSERT INTO parties VALUES ('supplier','supplier','Synthetic supplier')",
      );
      final purchase = await writer.savePurchase(
        requestId: 'replenish',
        actor: 'admin',
        date: '2026-11-07',
        supplierId: 'supplier',
        productId: 'rice',
        quantityBase: 500,
        totalCostPaisa: 12500,
      );
      await writer.accept(
        requestId: 'accept',
        actor: 'admin',
        date: '2026-11-07',
        sourceId: purchase,
        quantityBase: 500,
      );
      final restored =
          (await db
                  .customSelect(
                    "SELECT * FROM stock_balances WHERE product_id='rice'",
                  )
                  .get())
              .single;
      equal(restored.read<int>('quantity_base'), c.expectedQuantityBase);
      equal(restored.read<int>('value_paisa'), c.expectedValuePaisa);
      await rejects(
        () => service.approve(token, '468135', c),
        type: StateError,
      );
      await service.dismiss(token, c, saved: false);
      // Last-unit drain preserves a one-paisa residual and the full loss total.
      await service.reviewLimit(token, 'limit-manager2', 'manager', 12500);
      final oil = await service.prepare(
        manager,
        input(3, product: 'oil', unit: 'pc', qty: '1'),
      );
      equal(oil.valuePaisa, 0);
      grant = await service.approve(manager, '246802', oil);
      await service.post(manager, oil, approval: grant);
      await service.dismiss(manager, oil, saved: true);
      final last = await service.prepare(
        manager,
        input(4, product: 'oil', unit: 'pc', qty: '2'),
      );
      equal(last.valuePaisa, 1);
      equal(last.remainingValuePaisa, 0);
      await auth.changeUser(token, 'manager', role: 'cashier');
      await rejects(() => service.post(manager, last), auth: true);
      await auth.changeUser(token, 'manager', role: 'manager');
      final fresh = await auth.login('manager', '246802');
      grant = await service.approve(fresh, '246802', last);
      await service.post(fresh, last, approval: grant);
      final oilStock =
          (await db
                  .customSelect(
                    "SELECT * FROM stock_balances WHERE product_id='oil'",
                  )
                  .get())
              .single;
      equal(oilStock.read<int>('quantity_base'), 0);
      equal(oilStock.read<int>('value_paisa'), 0);
      await db.customStatement(
        "DELETE FROM stock_balances WHERE product_id='water'",
      );
      await rejects(
        () => service.prepare(
          token,
          input(5, product: 'water', unit: 'L', qty: '0.5'),
        ),
      );
      await db.customStatement(
        "INSERT INTO stock_balances VALUES ('water','saleable',2000,50000)",
      );
      await service.prepare(
        token,
        input(5, product: 'water', unit: 'L', qty: '0.5'),
      );
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM operation_reconciliation').get())
            .length,
        0,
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
      restoreAuthority: (r) async {
        if (r.actor != 'synthetic-test-admin') throw StateError('Denied');
      },
    );
    await owner.start();
    final backup = Directory('${root.path}/selected'),
        manifest = await owner.backup(Directory('${root.path}/selected'));
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135');
      final service = StockLosses(auth),
          pending = (await StockLosses(auth).pending(token))!;
      equal(pending.saved, false);
      equal(pending.command.valuePaisa, 12500);
      equal(pending.command.unit, 'L');
      final grant = await service.approve(token, '468135', pending.command);
      await service.post(token, pending.command, approval: grant);
    });
    equal(
      (await owner.restore(
        backup,
        RestoreRequest(
          'stock-loss-restore',
          'synthetic-test-admin',
          'Synthetic loss snapshot restore',
          manifest.databaseSha256,
        ),
      )).outcome,
      RestoreOutcome.installed,
    );
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135'),
          service = StockLosses(auth);
      final pending = (await service.pending(token))!;
      equal(pending.saved, false);
      equal(pending.command.valuePaisa, 12500);
      final grant = await service.approve(token, '468135', pending.command);
      await service.post(token, pending.command, approval: grant);
      await service.post(token, pending.command);
      equal(
        (await db
                .customSelect(
                  "SELECT count(*) n FROM stock_losses WHERE product_id='water'",
                )
                .getSingle())
            .read<int>('n'),
        1,
      );
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('SELECT * FROM operation_reconciliation').get())
            .length,
        0,
      );
    });
    print(
      'PASS: $checks actual SQLite/Argon2id loss assertions: cost previews, caps/authority, stale/ABA rejection, atomic rollback/retry, residual drain, earnings once, restart and actual backup/restore.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
