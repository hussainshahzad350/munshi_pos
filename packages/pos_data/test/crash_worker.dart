import 'dart:io';
import 'package:pos_data/database.dart';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_core/posting.dart';

Future<void> main(List<String> args) async {
  final mode = args.length > 2 ? args[2] : 'opening';
  final cashMode = [
    'shift',
    'collection',
    'close',
    'exchange',
    'correction',
    'waiver',
  ].contains(mode);
  final db = MunshiDatabase(
    File(args[0]),
    File('sql/001_foundation.sql').readAsStringSync(),
    positiveStockMigration: mode == 'opening'
        ? null
        : File('sql/002_positive_stock.sql').readAsStringSync(),
    returnsMigration: (['return', 'refund'].contains(mode) || cashMode)
        ? File('sql/003_returns.sql').readAsStringSync()
        : null,
    cashMigration: cashMode
        ? File('sql/004_cash_collections.sql').readAsStringSync()
        : null,
    exchangeMigration: ['exchange', 'correction', 'waiver'].contains(mode)
        ? File('sql/005_equal_exchange.sql').readAsStringSync()
        : null,
    correctionMigration: ['correction', 'waiver'].contains(mode)
        ? File('sql/006_collection_corrections.sql').readAsStringSync()
        : null,
    waiverMigration: mode == 'waiver'
        ? File('sql/007_customer_waivers.sql').readAsStringSync()
        : null,
  );
  var hits = 0;
  void crash(WriteBoundary boundary) {
    if (boundary.name == args[1] &&
        ++hits == (args.length > 3 ? int.parse(args[3]) : 1))
      exit(70);
  }

  if (mode != 'opening') {
    final stock = PositiveStockWriter(db, (_, _, _) async {}, fault: crash);
    if (mode == 'waiver') {
      await stock.waiveCustomerDues(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-29',
        customerId: 'a',
        amountPaisa: 50000,
        reason: 'Synthetic crash waiver',
      );
    } else if (mode == 'correction') {
      await stock.correctCollectionCustomer(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-29',
        collectionId: 'customer_collection:receipt',
        customerId: 'b',
        reason: 'Synthetic crash correction',
      );
    } else if (mode == 'exchange') {
      await stock.equalExchange(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-29',
        saleId: 'sale:original',
        lineNumber: 0,
        quantityBase: 1,
        bucket: 'saleable',
        reason: 'Synthetic crash exchange',
        replacement: [const SaleItem('b', 1, 'pc', 10000)],
      );
    } else if (mode == 'shift') {
      await stock.openShift(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        accountId: 'cash',
        countedPaisa: 500000,
      );
    } else if (mode == 'collection') {
      await stock.collect(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        customerId: 'c',
        accountId: 'cash',
        tenderPaisa: 600000,
        actualChangePaisa: 0,
        shiftId: 'shift_open:shift',
      );
    } else if (mode == 'close') {
      await stock.closeShift(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        shiftId: 'shift_open:shift',
        countedPaisa: 999000,
        reason: 'Synthetic shortage',
      );
    } else if (mode == 'receipt') {
      await stock.accept(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        sourceId: 'purchase_source:source',
        quantityBase: 10000,
      );
    } else if (mode == 'return') {
      await stock.returnLine(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        saleId: 'sale:original',
        lineNumber: 0,
        quantityBase: 1000,
        bucket: 'saleable',
        reason: 'Synthetic crash return',
      );
    } else if (mode == 'refund') {
      await stock.refund(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        obligationId: 'sale_return:original-return',
        amountPaisa: 10000,
        accountId: 'wallet',
        confirmed: true,
      );
    } else {
      await stock.sell(
        requestId: 'crash',
        actor: 'synthetic-manager',
        date: '2026-10-28',
        customerId: 'c',
        items: [const SaleItem('rice', 3000, 'kg', 30000)],
        paidPaisa: 50000,
        accountId: 'wallet',
        confirmed: true,
      );
    }
    await db.close();
    return;
  }
  final writer = CustomerOpeningWriter(
    db,
    (_, _, _) async {},
    fault: (boundary) {
      if (boundary.name == args[1]) exit(70); // deliberately no close/rollback
    },
  );
  await writer.post(
    requestId: 'crash',
    actorId: 'synthetic-manager',
    customerId: 'c',
    amountPaisa: 200000,
    effectiveDate: '2026-10-28',
    note: 'Synthetic crash test',
  );
  await db.close();
}
