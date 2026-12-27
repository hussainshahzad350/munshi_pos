import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/accepted_receiving.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/purchase_source_command.dart';
import 'package:pos_data/purchase_sources.dart';

int _checks = 0;

void _equal(Object? actual, Object? expected, String label) {
  _checks++;
  if (actual != expected) {
    throw StateError('$label: $actual != $expected');
  }
}

Future<void> _rejects(Future<void> Function() action, String label) async {
  try {
    await action();
  } catch (_) {
    _checks++;
    return;
  }
  throw StateError('Expected rejection: $label');
}

MunshiDatabase _openV12(File file) {
  String sql(String name) => File('sql/$name').readAsStringSync();
  return MunshiDatabase(
    file,
    sql('001_foundation.sql'),
    positiveStockMigration: sql('002_positive_stock.sql'),
    returnsMigration: sql('003_returns.sql'),
    cashMigration: sql('004_cash_collections.sql'),
    exchangeMigration: sql('005_equal_exchange.sql'),
    correctionMigration: sql('006_collection_corrections.sql'),
    waiverMigration: sql('007_customer_waivers.sql'),
    authenticationMigration: sql('008_authentication.sql'),
    shopSetupMigration: sql('009_shop_setup.sql'),
    accountSetupMigration: sql('010_account_setup.sql'),
    catalogueMigration: sql('011_catalogue.sql'),
    savedPriceMigration: sql('012_saved_prices.sql'),
  );
}

Future<void> main() async {
  final dir = Directory.systemTemp.createTempSync('munshi_accepted_receiving_');
  try {
    final db = _openV12(File('${dir.path}/shop.sqlite'));
    try {
      // Seed auth_users (owner admin + cashier), supplier, product, cash account.
      final auth = Authentication(db, AuthRuntime());
      await auth.bootstrap(
        requestId: 'setup-owner',
        id: 'owner-1',
        username: 'owner',
        name: 'Shop Owner',
        pin: '468135',
      );
      const ownerId = 'owner-1';
      final session = await auth.login('owner', '468135');
      await auth.createUser(
        adminSession: session,
        requestId: 'create-cashier',
        id: 'cashier-1',
        username: 'cashier1',
        name: 'Counter Cashier',
        role: 'cashier',
        pin: '135790',
      );
      const cashierId = 'cashier-1';

      await db.customStatement(
        "INSERT INTO parties VALUES ('sup-1','supplier','Synthetic Mills')",
      );
      await db.customStatement(
        "INSERT INTO products VALUES ('rice','Rice premium','g')",
      );
      await db.customStatement(
        "INSERT INTO products VALUES ('oil','Cooking Oil','pc')",
      );
      await db.customStatement(
        "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
      );

      final writer = PositiveStockWriter(db, (_, _, _) async {});
      await writer.accountOpening(
        requestId: 'open-cash',
        actor: ownerId,
        date: '2026-12-27',
        accountId: 'cash',
        amountPaisa: 500000, // Rs 5,000
      );
      await writer.openShift(
        requestId: 'open-shift-1',
        actor: ownerId,
        date: '2026-12-27',
        accountId: 'cash',
        countedPaisa: 500000,
      );

      // Save a Slice 41 purchase source: 10 kg rice @ Rs 2,500 (10,000 g @ 250,000 paisa).
      final sources = PurchaseSources(auth);
      final cmd = PurchaseSourceCommand(
        requestId: 'purchase-00000000000000000000000000000001',
        supplierId: 'sup-1',
        supplierName: 'Synthetic Mills',
        productId: 'rice',
        productName: 'Rice premium',
        baseUnit: 'g',
        unit: 'kg',
        quantityText: '10',
        date: '2026-12-27',
        reference: 'INV-1001',
        totalCostPaisa: 250000,
      );
      await sources.stage(session, cmd);
      final sourceId = await sources.post(session, cmd);

      // Save a 3-piece non-divisible source: 3 pc oil @ 100 paisa (1 Re) to verify cumulative rounding.
      final oilSourceId = await writer.savePurchase(
        requestId: 'src-oil-1',
        actor: ownerId,
        date: '2026-12-27',
        supplierId: 'sup-1',
        productId: 'oil',
        quantityBase: 3,
        totalCostPaisa: 100,
      );

      final receiving = AcceptedReceiving(db);

      // 1. Cashier cannot list or post receipts.
      await _rejects(
        () => receiving.listOpenSources(actorId: cashierId),
        'cashier list denied',
      );

      // 2. Owner sees both open sources with exact residual quantities.
      final open = await receiving.listOpenSources(actorId: ownerId);
      _equal(open.length, 2, 'two open sources');
      final riceOpen = open.firstWhere((s) => s.sourceId == sourceId);
      _equal(riceOpen.remainingBase, 10000, 'rice remaining 10kg');
      _equal(riceOpen.displayUnit, 'kg', 'rice snapshot display unit');
      _equal(riceOpen.reference, 'INV-1001', 'rice snapshot reference');

      // 3. Partial receipt (4 kg = 4,000 g => Rs 1,000) WITH separate E-03 freight Rs 300.
      final review1 = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-rice-1',
        sourceId: sourceId,
        acceptingBase: 4000,
        date: '2026-12-27',
        freightPaisa: 30000, // Rs 300 third-party delivery
        freightAccountId: 'cash',
        freightDescription: 'Rickshaw delivery INV-1001',
      );
      _equal(review1.expectedCostPaisa, 100000, '4kg proportional cost Rs1,000');
      _equal(review1.remainingAfterBase, 6000, '6kg left after first receipt');
      _equal(
        review1.supplierBalanceAfterPaisa,
        100000,
        'E-03: supplier payable excludes freight',
      );

      // Capture a second concurrent stale review BEFORE posting review1.
      final staleReview = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-rice-stale',
        sourceId: sourceId,
        acceptingBase: 2000,
        date: '2026-12-27',
      );

      final result1 = await receiving.postReceipt(review1, actorId: ownerId);
      _equal(result1.acceptedBase, 4000, 'posted 4kg');
      _equal(result1.acceptedCostPaisa, 100000, 'posted Rs1,000 goods cost');
      _equal(result1.freightPaisa, 30000, 'posted Rs300 separate freight');
      _equal(
        result1.freightExpenseDocumentId,
        'paid_expense:rcpt-rice-1:freight',
        'separate freight expense doc',
      );
      _equal(result1.supplierBalanceAfterPaisa, 100000, 'payable is Rs1,000');

      // Verify E-03 database invariants directly:
      // - stock_balances value is strictly 100,000 (NOT 130,000)
      final stockRow = (await db.customSelect(
        "SELECT quantity_base, value_paisa FROM stock_balances WHERE product_id='rice'",
      ).getSingle());
      _equal(stockRow.read<int>('quantity_base'), 4000, 'stock qty 4kg');
      _equal(
        stockRow.read<int>('value_paisa'),
        100000,
        'E-03: stock value excludes Rs300 freight',
      );
      // - paid_expenses holds the Rs 300 freight under category 'freight'
      final expenseRow = (await db.customSelect(
        "SELECT amount_paisa, category, description FROM paid_expenses WHERE document_id='paid_expense:rcpt-rice-1:freight'",
      ).getSingle());
      _equal(expenseRow.read<int>('amount_paisa'), 30000, 'freight expense Rs300');
      _equal(expenseRow.read<String>('category'), 'Shop transport', 'freight category');
      // - cash drawer decreased by Rs 300 (500,000 -> 470,000)
      final cashRow = (await db.customSelect(
        "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
      ).getSingle());
      _equal(cashRow.read<int>('balance_paisa'), 470000, 'cash after Rs300 freight');
      // - Owner user_id stamped in audit_events
      final auditRow = (await db.customSelect(
        "SELECT actor_id FROM audit_events WHERE document_id='accepted_receipt:rcpt-rice-1'",
      ).getSingle());
      _equal(auditRow.read<String>('actor_id'), ownerId, 'owner user_id stamped');

      // 4. Exact idempotent replay returns same result without duplicating stock/payable/freight.
      final replay = await receiving.postReceipt(review1, actorId: ownerId);
      _equal(replay.receiptDocumentId, result1.receiptDocumentId, 'idempotent receipt id');
      _equal(
        replay.freightExpenseDocumentId,
        result1.freightExpenseDocumentId,
        'idempotent freight id',
      );
      final cashAfterReplay = (await db.customSelect(
        "SELECT balance_paisa FROM expected_money WHERE account_id='cash'",
      ).getSingle()).read<int>('balance_paisa');
      _equal(cashAfterReplay, 470000, 'no duplicate freight on replay');

      // 5. Same requestId with conflicting payload fails.
      final conflict = AcceptedReceiptReview(
        requestId: 'rcpt-rice-1',
        sourceId: sourceId,
        supplierId: 'sup-1',
        supplierName: 'Synthetic Mills',
        productId: 'rice',
        productName: 'Rice premium',
        baseUnit: 'g',
        orderedBase: 10000,
        previouslyAcceptedBase: 0,
        acceptingBase: 5000,
        sourceTotalCostPaisa: 250000,
        expectedCostPaisa: 125000,
        supplierBalanceBeforePaisa: 0,
        date: '2026-12-27',
      );
      await _rejects(
        () => receiving.postReceipt(conflict, actorId: ownerId),
        'conflicting request payload rejected',
      );

      // 6. Stale review (captured before review1) is rejected inside transaction.
      await _rejects(
        () => receiving.postReceipt(staleReview, actorId: ownerId),
        'stale residual quantity rejected',
      );

      // 7. Over-receiving remaining 6kg with 7kg is rejected.
      await _rejects(
        () => receiving.prepareReview(
          actorId: ownerId,
          requestId: 'rcpt-over',
          sourceId: sourceId,
          acceptingBase: 7000,
          date: '2026-12-27',
        ),
        'over-receive rejected',
      );

      // 8. Fault injection rolls back BOTH accepted receipt and separate freight atomically.
      final review2 = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-rice-2',
        sourceId: sourceId,
        acceptingBase: 6000,
        date: '2026-12-27',
        freightPaisa: 10000,
        freightAccountId: 'cash',
      );
      var hitCount = 0;
      final faulty = AcceptedReceiving(
        db,
        fault: (boundary) {
          if (boundary == WriteBoundary.beforeCommit) {
            hitCount++;
            // Fail on the second beforeCommit (inside freight expense) to prove full rollback!
            if (hitCount == 2) throw StateError('Simulated crash before freight commit');
          }
        },
      );
      await _rejects(
        () => faulty.postReceipt(review2, actorId: ownerId),
        'atomic rollback on freight failure',
      );
      final stockAfterRollback = (await db.customSelect(
        "SELECT quantity_base FROM stock_balances WHERE product_id='rice'",
      ).getSingle()).read<int>('quantity_base');
      _equal(stockAfterRollback, 4000, 'receipt rolled back with freight');

      // Now commit review2 cleanly; source should disappear from open sources.
      final result2 = await receiving.postReceipt(review2, actorId: ownerId);
      _equal(result2.acceptedBase, 6000, 'remaining 6kg posted');
      _equal(result2.acceptedCostPaisa, 150000, 'remaining Rs1,500 posted');
      _equal(result2.supplierBalanceAfterPaisa, 250000, 'full payable Rs2,500');
      final openAfterRice = await receiving.listOpenSources(actorId: ownerId);
      _equal(openAfterRice.length, 1, 'only oil source remains open');

      // 9. Exact cumulative cost conservation on 3 units @ 100 paisa -> 33, 34, 33.
      final costs = <int>[];
      for (var i = 1; i <= 3; i++) {
        final r = await receiving.prepareReview(
          actorId: ownerId,
          requestId: 'rcpt-oil-$i',
          sourceId: oilSourceId,
          acceptingBase: 1,
          date: '2026-12-27',
        );
        final res = await receiving.postReceipt(r, actorId: ownerId);
        costs.add(res.acceptedCostPaisa);
      }
      _equal(costs.join(','), '33,34,33', 'exact cumulative cost conservation');
      _equal(costs.reduce((a, b) => a + b), 100, 'total cost conserved to paisa');

      // 10. All SQLite reconciliation views report 0 discrepancies.
      for (final view in const [
        'receipt_reconciliation',
        'stock_reconciliation',
        'operation_reconciliation',
      ]) {
        final bad = await db.customSelect('SELECT * FROM $view').get();
        _equal(bad.length, 0, '$view clean');
      }

      print(
        'PASS: $_checks Slice 42 AcceptedReceiving assertions (partial/full receipts, E-03 separate freight, stale-review rejection, idempotent replay, atomic rollback, exact paisa conservation).',
      );
    } finally {
      await db.close();
    }
  } finally {
    dir.deleteSync(recursive: true);
  }
}
