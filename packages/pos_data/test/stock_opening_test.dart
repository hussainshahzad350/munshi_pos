import 'package:pos_data/recovery.dart';
import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/stock_opening.dart';
import 'package:pos_data/positive_stock.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<Object?> Function() f, {bool auth = false}) async {
  try {
    await f();
  } catch (e) {
    if (auth && e is! AuthenticationFailure) rethrow;
    checks++;
    return;
  }
  throw StateError('Expected rejection');
}

String key(int n) => 'stock-opening-${n.toRadixString(16).padLeft(32, '0')}';
StockOpeningCommand command(
  int n, {
  String product = 'rice',
  int value = 50000,
  String qty = '2',
  String unit = 'kg',
  String base = 'g',
  String name = 'Rice premium',
}) => StockOpeningCommand(
  key(n),
  product,
  name,
  base,
  qty,
  unit,
  value,
  '2026-11-07',
  'Synthetic purchase ledger / counted at cutover',
);
Future<void> main() async {
  final root = Directory.current.createTempSync(
    'synthetic_recovery_stock_opening_',
  );
  var owner = ApplicationDatabase(
    Directory('${root.path}/home'),
    accountSql(),
    restoreAuthority: (request) async {
      if (request.actor != 'synthetic-test-admin') throw StateError('Denied');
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
          service = StockOpenings(auth);
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g'),('oil','Oil 1 L','pc'),('water','Water','ml'),('zero','Rice premium','g'),('other','Rice premium','g')",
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
      await rejects(() => service.stage(token, command(1)), auth: true);
      await rejects(
        () => service.reviewLimit(manager, 'bad', 'manager', 50000),
        auth: true,
      );
      await rejects(() => service.reviewLimit(token, 'bad', 'cashier', 50000));
      await service.reviewLimit(token, 'limit-a', 'admin', 50000);
      await service.reviewLimit(token, 'limit-m', 'manager', 40000);
      await service.reviewLimit(token, 'limit-a', 'admin', 50000);
      await rejects(
        () => service.reviewLimit(token, 'limit-a', 'admin', 50001),
      );
      equal((await service.limits(token))['admin'], 50000);
      await rejects(() => service.stage(manager, command(1)), auth: true);
      await rejects(() => service.pending(cashier), auth: true);
      await rejects(() => service.stage(cashier, command(1)), auth: true);
      for (final c in [
        () => command(1, qty: '0'),
        () => command(1, qty: '0.0001'),
        () => command(1, unit: 'L'),
        () => command(1, value: -1),
      ]) {
        try {
          c();
          throw StateError('Expected validation');
        } on ArgumentError {
          checks++;
        } on FormatException {
          checks++;
        }
      }
      await service.stage(token, command(1));
      await service.stage(token, command(1));
      equal((await service.pending(token))!.saved, false);
      await rejects(() => service.stage(token, command(2)));
      await rejects(() => service.post(token, command(1)), auth: true);
      await rejects(
        () => service.approve(token, '123456', command(1)),
        auth: true,
      );
      var approval = await service.approve(token, '468135', command(1));
      now += 31000;
      await rejects(
        () => service.post(token, command(1), approval: approval),
        auth: true,
      );
      approval = await service.approve(token, '468135', command(1));
      await service.reviewLimit(token, 'limit-a2', 'admin', 50000);
      await rejects(
        () => service.post(token, command(1), approval: approval),
        auth: true,
      );
      approval = await service.approve(token, '468135', command(1));
      final writer = PositiveStockWriter(db, (_, _, _) async {});
      await writer.openingStock(
        requestId: 'unrelated',
        actor: 'admin',
        date: '2026-11-07',
        productId: 'other',
        quantityBase: 1,
        valuePaisa: 1,
      );
      await rejects(
        () => service.post(token, command(1), approval: approval),
        auth: true,
      );
      for (final point in StockOpeningBoundary.values.where(
        (p) => ![
          StockOpeningBoundary.staged,
          StockOpeningBoundary.afterCommit,
        ].contains(p),
      )) {
        approval = await service.approve(token, '468135', command(1));
        final failing = StockOpenings(
          auth,
          fault: (at) {
            if (at == point) throw StateError('Synthetic rollback');
          },
        );
        await rejects(
          () => failing.post(token, command(1), approval: approval),
        );
        equal(
          (await db
                  .customSelect(
                    "SELECT * FROM stock_openings WHERE product_id='rice'",
                  )
                  .get())
              .length,
          0,
        );
        equal(
          (await db
                  .customSelect(
                    "SELECT * FROM auth_approvals WHERE consumed_document_id='stock_opening:${key(1)}'",
                  )
                  .get())
              .length,
          0,
        );
        equal((await service.pending(token))!.saved, false);
      }
      approval = await service.approve(token, '468135', command(1));
      final failing = StockOpenings(
        auth,
        fault: (at) {
          if (at == StockOpeningBoundary.afterCommit)
            throw StateError('Synthetic lost response');
        },
      );
      await rejects(() => failing.post(token, command(1), approval: approval));
      equal((await service.pending(token))!.saved, true);
      await rejects(() => service.dismiss(token, command(1), saved: false));
      final ids = await Future.wait([
        service.post(token, command(1)),
        service.post(token, command(1)),
      ]);
      equal(ids.toSet().length, 1);
      await rejects(() => service.post(token, command(1, value: 49999)));
      equal(
        (await db
                .customSelect(
                  "SELECT * FROM stock_openings WHERE product_id='rice'",
                )
                .get())
            .length,
        1,
      );
      final balance =
          (await db
                  .customSelect(
                    "SELECT * FROM stock_balances WHERE product_id='rice'",
                  )
                  .get())
              .single;
      equal(balance.read<int>('quantity_base'), 2000);
      equal(balance.read<int>('value_paisa'), 50000);
      for (final table in ['money_events', 'party_entries', 'sales'])
        equal((await db.customSelect('SELECT * FROM $table').get()).length, 0);
      await rejects(
        () => db.customStatement(
          "UPDATE auth_events SET detail='{}' WHERE action='stock_opening_saved'",
        ),
      );
      await rejects(
        () => db.customStatement(
          "DELETE FROM stock_movements WHERE product_id='rice'",
        ),
      );
      await service.dismiss(token, command(1), saved: true);
      equal(await service.pending(token), null);
      await rejects(() => service.stage(token, command(2)));
      final oil = command(
        3,
        product: 'oil',
        name: 'Oil 1 L',
        base: 'pc',
        qty: '2',
        unit: 'pc',
        value: 40000,
      );
      await service.stage(manager, oil);
      await auth.changeUser(token, 'manager', role: 'cashier', active: true);
      await rejects(() => service.post(manager, oil), auth: true);
      final demoted = await auth.login('manager', '246802');
      await rejects(() => service.pending(demoted), auth: true);
      await auth.changeUser(token, 'manager', role: 'manager', active: true);
      final fresh = await auth.login('manager', '246802');
      final grant = await service.approve(fresh, '246802', oil);
      await service.post(fresh, oil, approval: grant);
      equal((await service.pending(fresh))!.command.unit, 'pc');
      final zero = command(4, product: 'zero', qty: '0.001', value: 0);
      await service.stage(token, zero);
      final zeroGrant = await service.approve(token, '468135', zero);
      await service.post(token, zero, approval: zeroGrant);
      equal((await service.pending(token))!.command.quantityBase, 1);
      equal((await service.pending(token))!.command.valuePaisa, 0);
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
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    await owner.dispose();
    owner = ApplicationDatabase(
      Directory('${root.path}/home'),
      accountSql(),
      restoreAuthority: (request) async {
        if (request.actor != 'synthetic-test-admin') throw StateError('Denied');
      },
    );
    await owner.start();
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          service = StockOpenings(Authentication(db, AuthRuntime()));
      final token = await auth.login('owner', '468135');
      await rejects(() => service.pending(token), auth: true);
      final current = StockOpenings(auth),
          pending = (await StockOpenings(auth).pending(token))!;
      equal(pending.saved, true);
      equal(pending.command.valuePaisa, 0);
      await current.post(token, pending.command);
      await current.dismiss(token, pending.command, saved: true);
      final water = command(
        5,
        product: 'water',
        name: 'Water',
        base: 'ml',
        unit: 'L',
        qty: '1.250',
        value: 100,
      );
      await current.stage(token, water);
      await current.dismiss(token, water, saved: false);
      await rejects(() => current.post(token, water));
      equal(
        (await db
                .customSelect(
                  "SELECT * FROM stock_movements WHERE product_id='water'",
                )
                .get())
            .length,
        0,
      );
    });
    final backup = Directory('${root.path}/selected'),
        manifest = await owner.backup(Directory('${root.path}/selected'));
    equal(
      (await owner.backups.validate(backup)).contentSha256,
      manifest.contentSha256,
    );
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135');
      final service = StockOpenings(auth),
          water = command(
            6,
            product: 'water',
            name: 'Water',
            base: 'ml',
            unit: 'L',
            qty: '1.250',
            value: 100,
          );
      await service.stage(token, water);
      await db.customStatement(
        "UPDATE products SET name='Changed water' WHERE id='water'",
      );
      await rejects(() => service.approve(token, '468135', water));
      await db.customStatement(
        "UPDATE products SET name='Water' WHERE id='water'",
      );
      final grant = await service.approve(token, '468135', water);
      await service.post(token, water, approval: grant);
      equal((await service.pending(token))!.command.quantityBase, 1250);
    });
    equal(
      (await owner.restore(
        backup,
        RestoreRequest(
          'stock-opening-restore',
          'synthetic-test-admin',
          'Synthetic opening snapshot restore',
          manifest.databaseSha256,
        ),
      )).outcome,
      RestoreOutcome.installed,
    );
    await owner.use((db) async {
      final auth = Authentication(db, AuthRuntime()),
          token = await auth.login('owner', '468135');
      final service = StockOpenings(auth);
      equal(await service.pending(token), null);
      equal(await service.post(token, command(1)), 'stock_opening:${key(1)}');
      equal(
        (await db
                .customSelect(
                  "SELECT * FROM stock_movements WHERE product_id='water'",
                )
                .get())
            .length,
        0,
      );
      final stock =
          (await db
                  .customSelect(
                    "SELECT * FROM stock_balances WHERE product_id='rice'",
                  )
                  .get())
              .single;
      equal(stock.read<int>('quantity_base'), 2000);
      equal(stock.read<int>('value_paisa'), 50000);
      equal(
        (await db.customSelect('SELECT * FROM stock_reconciliation').get())
            .length,
        0,
      );
      equal(
        (await db.customSelect('PRAGMA foreign_key_check').get()).length,
        0,
      );
    });
    print(
      'PASS: $checks actual SQLite/Argon2id stock-opening assertions: exact units/cost, reviewed caps, fresh expiry/security/financial-bound approval, atomic rollback, duplicate/lost response, current role, cancellation, restart and actual backup/restore.',
    );
  } finally {
    await owner.dispose();
    deleteSyntheticRecovery(root);
  }
}
