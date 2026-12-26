import 'dart:io';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

List<String> recoverySql() => [
  for (final name in [
    '001_foundation.sql',
    '002_positive_stock.sql',
    '003_returns.sql',
    '004_cash_collections.sql',
    '005_equal_exchange.sql',
    '006_collection_corrections.sql',
    '007_customer_waivers.sql',
  ])
    File('sql/$name').readAsStringSync(),
];
MunshiDatabase recoveryOpen(File file) {
  final s = recoverySql();
  return MunshiDatabase(
    file,
    s[0],
    positiveStockMigration: s[1],
    returnsMigration: s[2],
    cashMigration: s[3],
    exchangeMigration: s[4],
    correctionMigration: s[5],
    waiverMigration: s[6],
  );
}

Future<void> applicationReopen(File file) async {
  final db = recoveryOpen(file);
  try {
    if ((await db.customSelect('SELECT count(*) n FROM documents').getSingle())
            .read<int>('n') ==
        0)
      throw StateError('Expected posted application history');
    await db.customSelect('SELECT * FROM recorded_earnings').getSingle();
  } finally {
    await db.close();
  }
}

Future<MunshiDatabase> seedRecovery(File file, int marker) async {
  final db = recoveryOpen(file);
  await db.customStatement('PRAGMA wal_autocheckpoint=0');
  await db.customStatement(
    "INSERT INTO parties VALUES ('a','customer','Synthetic A'),('b','customer','Synthetic B'),('s','supplier','Synthetic supplier')",
  );
  await db.customStatement(
    "INSERT INTO products VALUES ('rice','Synthetic rice','g'),('soap','Synthetic soap','pc')",
  );
  await db.customStatement(
    "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1),('bank','Synthetic bank','bank',1)",
  );
  final opening = CustomerOpeningWriter(db, (_, _, _) async {});
  for (final e in {'a': 500000 + marker, 'b': 60000}.entries) {
    await opening.post(
      requestId: 'opening-${e.key}',
      actorId: 'manager',
      customerId: e.key,
      amountPaisa: e.value,
      effectiveDate: '2026-10-28',
      note: 'Synthetic opening $marker',
    );
  }
  final w = PositiveStockWriter(db, (_, _, _) async {});
  for (final e in {'cash': 100000, 'bank': 200000}.entries) {
    await w.accountOpening(
      requestId: 'opening-${e.key}',
      actor: 'manager',
      date: '2026-10-28',
      accountId: e.key,
      amountPaisa: e.value,
    );
  }
  await w.openingStock(
    requestId: 'rice-open',
    actor: 'manager',
    date: '2026-10-28',
    productId: 'rice',
    quantityBase: 10000,
    valuePaisa: 250000,
  );
  await w.openingStock(
    requestId: 'soap-open',
    actor: 'manager',
    date: '2026-10-28',
    productId: 'soap',
    quantityBase: 4,
    valuePaisa: 24000,
  );
  await w.openShift(
    requestId: 'shift',
    actor: 'manager',
    date: '2026-10-28',
    accountId: 'cash',
    countedPaisa: 100000,
  );
  await w.sell(
    requestId: 'sale',
    actor: 'manager',
    date: '2026-10-28',
    customerId: 'a',
    items: [const SaleItem('rice', 3000, 'kg', 30000)],
    paidPaisa: 50000,
    accountId: 'cash',
    cashTenderPaisa: 50000,
    shiftId: 'shift_open:shift',
  );
  await w.collect(
    requestId: 'collection',
    actor: 'manager',
    date: '2026-10-28',
    customerId: 'a',
    accountId: 'bank',
    tenderPaisa: 450000,
    confirmed: true,
  );
  await w.collect(
    requestId: 'wrong',
    actor: 'manager',
    date: '2026-10-28',
    customerId: 'a',
    accountId: 'cash',
    tenderPaisa: 10000,
    shiftId: 'shift_open:shift',
  );
  await w.closeShift(
    requestId: 'close',
    actor: 'manager',
    date: '2026-10-28',
    shiftId: 'shift_open:shift',
    countedPaisa: 160000,
    reason: 'Synthetic close',
  );
  await w.correctCollectionCustomer(
    requestId: 'correction',
    actor: 'manager',
    date: '2026-10-29',
    collectionId: 'customer_collection:wrong',
    customerId: 'b',
    reason: 'Synthetic correction',
  );
  await w.returnLine(
    requestId: 'return',
    actor: 'manager',
    date: '2026-10-29',
    saleId: 'sale:sale',
    lineNumber: 0,
    quantityBase: 1000,
    bucket: 'saleable',
    reason: 'Synthetic return',
  );
  await w.waiveCustomerDues(
    requestId: 'waiver',
    actor: 'manager',
    date: '2026-10-29',
    customerId: 'a',
    amountPaisa: 10000,
    reason: 'Synthetic waiver',
  );
  await w.equalExchange(
    requestId: 'exchange',
    actor: 'manager',
    date: '2026-10-29',
    saleId: 'sale:sale',
    lineNumber: 0,
    quantityBase: 1000,
    bucket: 'saleable',
    reason: 'Synthetic exchange',
    replacement: [const SaleItem('soap', 1, 'pc', 30000)],
  );
  final purchase = await w.savePurchase(
    requestId: 'purchase',
    actor: 'manager',
    date: '2026-10-29',
    supplierId: 's',
    productId: 'rice',
    quantityBase: 1000,
    totalCostPaisa: 28000,
  );
  await w.accept(
    requestId: 'accepted',
    actor: 'manager',
    date: '2026-10-29',
    sourceId: purchase,
    quantityBase: 1000,
  );
  await w.paySupplier(
    requestId: 'supplier-paid',
    actor: 'manager',
    date: '2026-10-29',
    supplierId: 's',
    accountId: 'bank',
    amountPaisa: 5000,
    reason: 'Synthetic payment',
  );
  await w.payExpense(
    requestId: 'expense',
    actor: 'manager',
    date: '2026-10-29',
    accountId: 'bank',
    amountPaisa: 1000,
    category: 'Rent',
    description: 'Synthetic rent',
  );
  await w.openShift(
    requestId: 'shift2',
    actor: 'manager',
    date: '2026-10-29',
    accountId: 'cash',
    countedPaisa: 160000,
  );
  await w.transfer(
    requestId: 'transfer',
    actor: 'manager',
    date: '2026-10-29',
    sourceId: 'bank',
    destinationId: 'cash',
    amountPaisa: 2000,
    feePaisa: 100,
    confirmed: true,
    reference: 'Synthetic transfer',
    destinationShiftId: 'shift_open:shift2',
  );
  await w.closeShift(
    requestId: 'close2',
    actor: 'manager',
    date: '2026-10-29',
    shiftId: 'shift_open:shift2',
    countedPaisa: 162000,
    reason: 'Synthetic close',
  );
  await w.ownerWithdrawal(
    requestId: 'drawing',
    actor: 'manager',
    date: '2026-10-29',
    accountId: 'bank',
    amountPaisa: 1000,
    reason: 'Synthetic drawing',
  );
  await w.loseStock(
    requestId: 'loss',
    actor: 'manager',
    date: '2026-10-29',
    productId: 'rice',
    quantityBase: 100,
    reason: 'damaged',
  );
  return db;
}

void deleteSyntheticRecovery(Directory directory) {
  final resolved = directory.resolveSymbolicLinksSync();
  final workspace = Directory.current.resolveSymbolicLinksSync();
  if (!resolved.startsWith('$workspace${Platform.pathSeparator}') ||
      !directory.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .last
          .startsWith('synthetic_recovery_'))
    throw StateError('Unsafe synthetic cleanup target');
  Directory(resolved).deleteSync(recursive: true);
}
