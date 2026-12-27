import 'dart:io';
import 'package:pos_data/accepted_receiving.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/negative_stock.dart';
import 'package:pos_data/positive_stock.dart';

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
  final dir = Directory.systemTemp.createTempSync('munshi_negative_stock_');
  try {
    final db = _openV12(File('${dir.path}/shop.sqlite'));
    try {
      final auth = Authentication(db, AuthRuntime());
      await auth.bootstrap(
        requestId: 'setup-owner',
        id: 'owner-1',
        username: 'owner',
        name: 'Shop Owner',
        pin: '468135',
      );
      const ownerId = 'owner-1';

      await db.customStatement(
        "INSERT INTO parties VALUES ('sup-1','supplier','Synthetic Mills'),('cust-1','customer','Walk-in')",
      );
      await db.customStatement(
        "INSERT INTO products VALUES ('tea','Tea Pack','pc'),('sugar','Sugar','pc'),('soap','Soap','pc'),('oil','Oil','pc')",
      );
      await db.customStatement(
        "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)",
      );

      final writer = PositiveStockWriter(db, (_, _, _) async {});
      final negStock = NegativeStockService(db);
      final receiving = AcceptedReceiving(db);

      // 1. E-02 NO-KNOWN-COST BLOCKING:
      // 'sugar' has no prior cost -> must block oversell unless Manager enters evidenced provisional cost + note.
      await _rejects(
        () => negStock.recordOversellDeficit(
          requestId: 'def-sugar-blocked',
          actorId: ownerId,
          date: '2026-12-27',
          productId: 'sugar',
          deficitQuantityBase: 2,
        ),
        'no known cost blocks oversell',
      );
      await _rejects(
        () => negStock.recordOversellDeficit(
          requestId: 'def-sugar-no-note',
          actorId: ownerId,
          date: '2026-12-27',
          productId: 'sugar',
          deficitQuantityBase: 2,
          managerEvidencedProvisionalValuePaisa: 20000,
          evidenceNote: '',
        ),
        'manager evidenced cost requires non-empty note',
      );

      // Manager enters evidenced provisional cost for 'sugar' (2 units @ Rs 100 = 20,000 paisa).
      final sugarDef = await negStock.recordOversellDeficit(
        requestId: 'def-sugar-1',
        actorId: ownerId,
        date: '2026-12-27',
        productId: 'sugar',
        deficitQuantityBase: 2,
        managerEvidencedProvisionalValuePaisa: 20000,
        evidenceNote: 'Owner invoice quote Rs100/pc',
      );
      _equal(sugarDef.costSource, 'manager_evidenced', 'evidenced cost source');
      _equal(sugarDef.provisionalValuePaisa, 20000, 'evidenced provisional Rs200');

      // 2. E-02 WORKED EXAMPLE FROM DECISIONS.MD (last-known cost + automatic reconciliation via AcceptedReceiving):
      // Seed 'tea' with 1 pc @ Rs 100 (10,000 paisa), then sell it out so balance is 0 but last-known cost is Rs 100/pc.
      await writer.openingStock(
        requestId: 'open-tea',
        actor: ownerId,
        date: '2026-12-26',
        productId: 'tea',
        quantityBase: 1,
        valuePaisa: 10000,
      );
      await writer.sell(
        requestId: 'sell-tea-initial',
        actor: ownerId,
        date: '2026-12-26',
        customerId: 'cust-1',
        items: const [SaleItem('tea', 1, 'pc', 15000)],
        paidPaisa: 0,
      );

      // Oversell 2 units of 'tea': last-known cost Rs 100/pc -> Rs 200 (20,000 paisa) provisional COGS.
      final teaDef = await negStock.recordOversellDeficit(
        requestId: 'def-tea-1',
        actorId: ownerId,
        date: '2026-12-27',
        productId: 'tea',
        deficitQuantityBase: 2,
      );
      _equal(teaDef.costSource, 'last_known', 'last_known cost source');
      _equal(teaDef.provisionalValuePaisa, 20000, 'Rs200 original provisional COGS');

      // Idempotent replay of recordOversellDeficit returns identical record.
      final teaDefReplay = await negStock.recordOversellDeficit(
        requestId: 'def-tea-1',
        actorId: ownerId,
        date: '2026-12-27',
        productId: 'tea',
        deficitQuantityBase: 2,
      );
      _equal(teaDefReplay.id, teaDef.id, 'idempotent deficit replay');

      // Receipt #1 arrives via AcceptedReceiving: 1 unit @ Rs 120 (12,000 paisa).
      // Automatic reconciliation settles 1 unit: +Rs 20 (+2,000 paisa), leaving 0 in stock_balances and 1 unit deficit.
      final srcTea1 = await writer.savePurchase(
        requestId: 'src-tea-1',
        actor: ownerId,
        date: '2026-12-27',
        supplierId: 'sup-1',
        productId: 'tea',
        quantityBase: 1,
        totalCostPaisa: 12000,
      );
      final rev1 = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-tea-1',
        sourceId: srcTea1,
        acceptingBase: 1,
        date: '2026-12-27',
      );
      await receiving.postReceipt(rev1, actorId: ownerId);

      final teaBalAfter1 = await db
          .customSelect(
            "SELECT quantity_base, value_paisa FROM stock_balances WHERE product_id='tea'",
          )
          .getSingle();
      _equal(teaBalAfter1.read<int>('quantity_base'), 0, '0 positive stock after 1st receipt settles 1 deficit');
      _equal(teaBalAfter1.read<int>('value_paisa'), 0, '0 value when qty=0');

      final openTeaAfter1 = await negStock.listOpenDeficits('tea');
      _equal(openTeaAfter1.single.remainingQuantityBase, 1, '1 unit deficit remaining');

      final settle1 = await db
          .customSelect(
            "SELECT matched_quantity_base, provisional_cost_paisa, actual_cost_paisa, settlement_adjustment_paisa "
            "FROM stock_deficit_settlements WHERE deficit_id='deficit:def-tea-1'",
          )
          .getSingle();
      _equal(settle1.read<int>('matched_quantity_base'), 1, '1st receipt matched 1 unit');
      _equal(settle1.read<int>('provisional_cost_paisa'), 10000, 'provisional Rs100');
      _equal(settle1.read<int>('actual_cost_paisa'), 12000, 'actual Rs120');
      _equal(settle1.read<int>('settlement_adjustment_paisa'), 2000, '+Rs20 dated cost adjustment');

      // Receipt #2 arrives via AcceptedReceiving: 2 units @ Rs 130 each (26,000 paisa total).
      // Automatic reconciliation settles remaining 1 deficit unit (+Rs 30) and leaves 1 surplus unit @ Rs 130 in stock!
      final srcTea2 = await writer.savePurchase(
        requestId: 'src-tea-2',
        actor: ownerId,
        date: '2026-12-28',
        supplierId: 'sup-1',
        productId: 'tea',
        quantityBase: 2,
        totalCostPaisa: 26000,
      );
      final rev2 = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-tea-2',
        sourceId: srcTea2,
        acceptingBase: 2,
        date: '2026-12-28',
      );
      await receiving.postReceipt(rev2, actorId: ownerId);

      final openTeaAfter2 = await negStock.listOpenDeficits('tea');
      _equal(openTeaAfter2.length, 0, 'tea deficit fully settled');

      final teaBalAfter2 = await db
          .customSelect(
            "SELECT quantity_base, value_paisa FROM stock_balances WHERE product_id='tea'",
          )
          .getSingle();
      _equal(teaBalAfter2.read<int>('quantity_base'), 1, '1 surplus unit remains in positive stock');
      _equal(teaBalAfter2.read<int>('value_paisa'), 13000, 'surplus unit valued at exact Rs130');

      final totalAdjTea = (await db
              .customSelect(
                "SELECT sum(settlement_adjustment_paisa) s FROM stock_deficit_settlements WHERE deficit_id='deficit:def-tea-1'",
              )
              .getSingle())
          .read<int>('s');
      _equal(totalAdjTea, 5000, 'total E-02 adjustments = +Rs20 + +Rs30 = +Rs50');
      // Conservation: original provisional Rs200 + Rs50 adjustments + Rs130 remaining stock == Rs120 + Rs260 received.
      _equal(20000 + totalAdjTea + 13000, 12000 + 26000, 'exact paisa conservation');

      // 3. NEGATIVE SETTLEMENT ADJUSTMENT (replacement stock arrives cheaper than provisional cost):
      // 'sugar' had 2 units @ Rs 100 provisional (20,000). Receive 2 units @ Rs 80 each (16,000) -> -Rs 40 (-4,000 paisa).
      final srcSugar = await writer.savePurchase(
        requestId: 'src-sugar-1',
        actor: ownerId,
        date: '2026-12-28',
        supplierId: 'sup-1',
        productId: 'sugar',
        quantityBase: 2,
        totalCostPaisa: 16000,
      );
      final revSugar = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-sugar-1',
        sourceId: srcSugar,
        acceptingBase: 2,
        date: '2026-12-28',
      );
      await receiving.postReceipt(revSugar, actorId: ownerId);
      final sugarAdj = (await db
              .customSelect(
                "SELECT settlement_adjustment_paisa FROM stock_deficit_settlements WHERE deficit_id='deficit:def-sugar-1'",
              )
              .getSingle())
          .read<int>('settlement_adjustment_paisa');
      _equal(sugarAdj, -4000, 'cheaper replacement records -Rs40 cost savings adjustment');

      // 4. FIFO MULTI-DEFICIT ORDERING & NON-DIVISIBLE PAISA CONSERVATION:
      // Two older/newer deficits for 'soap' (1 unit @ Rs 50 on Dec 26, 2 units @ Rs 60 on Dec 27).
      // Receive 2 units @ Rs 70 each (14,000 paisa) -> settles ALL of Dec 26 (1 unit, +Rs 20) and 1 unit of Dec 27 (+Rs 10).
      await negStock.recordOversellDeficit(
        requestId: 'def-soap-older',
        actorId: ownerId,
        date: '2026-12-26',
        productId: 'soap',
        deficitQuantityBase: 1,
        managerEvidencedProvisionalValuePaisa: 5000,
        evidenceNote: 'Older deficit Rs50',
      );
      await negStock.recordOversellDeficit(
        requestId: 'def-soap-newer',
        actorId: ownerId,
        date: '2026-12-27',
        productId: 'soap',
        deficitQuantityBase: 2,
        managerEvidencedProvisionalValuePaisa: 12000,
        evidenceNote: 'Newer deficit Rs60/pc',
      );
      final srcSoap = await writer.savePurchase(
        requestId: 'src-soap-1',
        actor: ownerId,
        date: '2026-12-28',
        supplierId: 'sup-1',
        productId: 'soap',
        quantityBase: 2,
        totalCostPaisa: 14000,
      );
      final revSoap = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-soap-1',
        sourceId: srcSoap,
        acceptingBase: 2,
        date: '2026-12-28',
      );
      await receiving.postReceipt(revSoap, actorId: ownerId);

      final soapOpen = await negStock.listOpenDeficits('soap');
      _equal(soapOpen.length, 1, 'older soap deficit closed, newer remains');
      _equal(soapOpen.single.id, 'deficit:def-soap-newer', 'FIFO closed older deficit first');
      _equal(soapOpen.single.remainingQuantityBase, 1, '1 unit remaining on newer deficit');

      // Non-divisible 3-unit receipt @ 100 paisa settling 3 single-unit zero-provisional deficits -> 33, 34, 33.
      for (var i = 1; i <= 3; i++) {
        await negStock.recordOversellDeficit(
          requestId: 'def-oil-$i',
          actorId: ownerId,
          date: '2026-12-2$i',
          productId: 'oil',
          deficitQuantityBase: 1,
          managerEvidencedProvisionalValuePaisa: 0,
          evidenceNote: 'Zero evidenced cost $i',
        );
      }
      final srcOil = await writer.savePurchase(
        requestId: 'src-oil-1',
        actor: ownerId,
        date: '2026-12-28',
        supplierId: 'sup-1',
        productId: 'oil',
        quantityBase: 3,
        totalCostPaisa: 100,
      );
      final revOil = await receiving.prepareReview(
        actorId: ownerId,
        requestId: 'rcpt-oil-1',
        sourceId: srcOil,
        acceptingBase: 3,
        date: '2026-12-28',
      );
      await receiving.postReceipt(revOil, actorId: ownerId);
      final oilSettlements = await db
          .customSelect(
            "SELECT actual_cost_paisa FROM stock_deficit_settlements WHERE product_id='oil' ORDER BY id ASC",
          )
          .get();
      _equal(
        oilSettlements.map((r) => r.read<int>('actual_cost_paisa')).join(','),
        '33,34,33',
        'exact cumulative paisa conservation on 3-way split',
      );

      // 5. IMMUTABILITY TRIGGERS: UPDATE and DELETE on deficits/settlements must abort.
      await _rejects(
        () => db.customStatement(
          "UPDATE stock_deficits SET provisional_value_paisa=0 WHERE id='deficit:def-tea-1'",
        ),
        'stock_deficits immutable on UPDATE',
      );
      await _rejects(
        () => db.customStatement(
          "DELETE FROM stock_deficits WHERE id='deficit:def-tea-1'",
        ),
        'stock_deficits immutable on DELETE',
      );
      await _rejects(
        () => db.customStatement(
          "UPDATE stock_deficit_settlements SET actual_cost_paisa=0 WHERE deficit_id='deficit:def-tea-1'",
        ),
        'stock_deficit_settlements immutable on UPDATE',
      );
      await _rejects(
        () => db.customStatement(
          "DELETE FROM stock_deficit_settlements WHERE deficit_id='deficit:def-tea-1'",
        ),
        'stock_deficit_settlements immutable on DELETE',
      );

      // 6. ALL RECONCILIATION VIEWS MUST HAVE 0 DISCREPANCIES.
      for (final view in const [
        'stock_reconciliation',
        'receipt_reconciliation',
        'negative_stock_reconciliation',
      ]) {
        final bad = await db.customSelect('SELECT * FROM $view').get();
        _equal(bad.length, 0, '$view clean');
      }

      print(
        'PASS: $_checks E-02 negative-stock provisional cost & FIFO reconciliation assertions (last-known cost, no-cost blocking, automatic receipt settlement, cheaper replacement credit, multi-deficit FIFO, exact paisa conservation, immutability triggers).',
      );
    } finally {
      await db.close();
    }
  } finally {
    dir.deleteSync(recursive: true);
  }
}
