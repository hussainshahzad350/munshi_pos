import 'dart:convert';
import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/customer_opening.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

int checks = 0;
void equal(Object? actual, Object? expected) {
  checks++;
  if (actual != expected) throw StateError('$actual != $expected');
}

Future<void> rejects(Future<Object?> Function() f) async {
  var failed = false;
  try {
    await f();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_correction_');
  final schemas = [
    for (final file in [
      '001_foundation.sql',
      '002_positive_stock.sql',
      '003_returns.sql',
      '004_cash_collections.sql',
      '005_equal_exchange.sql',
      '006_collection_corrections.sql',
    ])
      File('sql/$file').readAsStringSync(),
  ];
  MunshiDatabase open({bool v6 = true}) => MunshiDatabase(
    File('${dir.path}/shop.sqlite'),
    schemas[0],
    positiveStockMigration: schemas[1],
    returnsMigration: schemas[2],
    cashMigration: schemas[3],
    exchangeMigration: schemas[4],
    correctionMigration: v6 ? schemas[5] : null,
  );
  var db = open(v6: false);
  var denyClosed = true;
  final closedApprovals = <String>[];
  Future<void> authority(String actor, String action, String payload) async {
    if (actor != 'manager') throw StateError('Manager required');
    if (action == 'closed_shift_correction') {
      closedApprovals.add(payload);
      if (denyClosed) throw StateError('Closed-shift approval denied');
    }
  }

  var writer = PositiveStockWriter(db, authority);
  Future<List<String>> tableNames() async =>
      (await db
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
              )
              .get())
          .map((r) => r.read<String>('name'))
          .toList();
  Future<String> snapshot([List<String>? tables]) async => jsonEncode([
    for (final table in tables ?? await tableNames())
      [
        table,
        (await db.customSelect('SELECT * FROM "$table" ORDER BY rowid').get())
            .map((r) => r.data)
            .toList(),
      ],
  ]);
  Future<int> n(String query) async =>
      (await db.customSelect(query).getSingle()).data.values.single as int;
  Future<String> correct({
    String key = 'fix',
    String actor = 'manager',
    String customer = 'b',
    String collection = 'customer_collection:receipt',
    String reason = 'Synthetic wrong customer',
    String date = '2026-10-29',
  }) => writer.correctCollectionCustomer(
    requestId: key,
    actor: actor,
    date: date,
    collectionId: collection,
    customerId: customer,
    reason: reason,
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('a','customer','Synthetic A'),('b','customer','Synthetic B'),('c','customer','Synthetic C'),('s','supplier','Synthetic supplier')",
    );
    await db.customStatement(
      "INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1),('bank','Synthetic bank','bank',1)",
    );
    final openings = CustomerOpeningWriter(db, (actor, _, _) async {
      if (actor != 'manager') throw StateError('Denied');
    });
    for (final entry in {'a': 50000, 'b': 60000, 'c': 10000}.entries) {
      await openings.post(
        requestId: 'opening-${entry.key}',
        actorId: 'manager',
        customerId: entry.key,
        amountPaisa: entry.value,
        effectiveDate: '2026-10-28',
        note: 'Synthetic opening',
      );
    }
    await writer.openShift(
      requestId: 'shift',
      actor: 'manager',
      date: '2026-10-28',
      accountId: 'cash',
      countedPaisa: 0,
    );
    await writer.collect(
      requestId: 'receipt',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'a',
      accountId: 'cash',
      tenderPaisa: 40000,
      actualChangePaisa: 10000,
      shiftId: 'shift_open:shift',
    );
    await writer.closeShift(
      requestId: 'close',
      actor: 'manager',
      date: '2026-10-28',
      shiftId: 'shift_open:shift',
      countedPaisa: 30000,
      reason: 'Synthetic closing',
    );
    await writer.collect(
      requestId: 'excess',
      actor: 'manager',
      date: '2026-10-28',
      customerId: 'c',
      accountId: 'bank',
      tenderPaisa: 20000,
      confirmed: true,
    );
    // Upgrade real synthetic v5 histories; compare every pre-existing row.
    final oldTables = await tableNames();
    final legacy = await snapshot(oldTables);
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await snapshot(oldTables), legacy);
    equal(await n('PRAGMA user_version'), 6);
    final before = await snapshot();
    // An intervening payment invalidates an earlier sufficient-dues preview.
    final rollback = Object();
    try {
      await db.transaction(() async {
        equal(
          await n(
            "SELECT balance_paisa n FROM party_balances WHERE party_id='b'",
          ),
          60000,
        );
        await writer.collect(
          requestId: 'intervening',
          actor: 'manager',
          date: '2026-10-29',
          customerId: 'b',
          accountId: 'bank',
          tenderPaisa: 40000,
          confirmed: true,
        );
        await rejects(() => correct());
        throw rollback;
      });
    } catch (error) {
      if (!identical(error, rollback)) rethrow;
    }
    equal(await snapshot(), before);
    await rejects(() => correct(actor: 'cashier'));
    await rejects(() => correct(customer: 'a'));
    await rejects(() => correct(customer: 'c'));
    await rejects(() => correct(customer: 's'));
    await rejects(() => correct(collection: 'missing'));
    await rejects(() => correct(collection: 'customer_collection:excess'));
    await rejects(() => correct(reason: ' '));
    await rejects(() => correct(date: '2026-02-30'));
    await rejects(() => correct()); // Explicit separate closed-shift authority.
    equal(closedApprovals.length, 1);
    equal(
      (jsonDecode(closedApprovals.single) as List).join('|'),
      'customer_collection:receipt|customer_collection:receipt:money|cash|shift_open:shift|shift_close:close|a|b|30000|2026-10-29|Synthetic wrong customer',
    );
    equal(await snapshot(), before);
    denyClosed = false;
    final occurrences = <WriteBoundary, int>{};
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        occurrences[at] = (occurrences[at] ?? 0) + 1;
        if (at == WriteBoundary.beforeCommit)
          throw StateError('Discover rollback');
      },
    );
    await rejects(() => correct());
    equal(await snapshot(), before);
    for (final entry in occurrences.entries) {
      for (var target = 1; target <= entry.value; target++) {
        var hits = 0;
        writer = PositiveStockWriter(
          db,
          authority,
          fault: (at) {
            if (at == entry.key && ++hits == target)
              throw StateError('Injected write');
          },
        );
        await rejects(() => correct());
        equal(hits, target);
        equal(await snapshot(), before);
      }
    }
    writer = PositiveStockWriter(
      db,
      authority,
      fault: (at) {
        if (at == WriteBoundary.afterCommit) throw StateError('Lost response');
      },
    );
    await rejects(() => correct());
    await db.close();
    db = open();
    writer = PositiveStockWriter(db, authority);
    equal(await correct(), 'collection_reattribution:fix');
    equal(
      (await Future.wait([
        for (var i = 0; i < 8; i++) correct(),
      ])).toSet().length,
      1,
    );
    equal(await n('SELECT count(*) n FROM collection_reattributions'), 1);
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='a'"),
      50000,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='b'"),
      30000,
    );
    equal(await n('SELECT count(*) n FROM money_events'), 2);
    equal(
      await n(
        "SELECT balance_paisa n FROM expected_money WHERE account_id='cash'",
      ),
      30000,
    );
    equal(await n('SELECT sum(remaining_paisa) n FROM refund_balances'), 10000);
    equal(await n('SELECT expected_paisa n FROM shift_closes'), 30000);
    equal(await n('SELECT difference_paisa n FROM shift_closes'), 0);
    equal(
      await n('SELECT count(*) n FROM closed_shift_collection_corrections'),
      1,
    );
    final attribution =
        (await db
                .customSelect(
                  "SELECT * FROM collection_attribution WHERE collection_id='customer_collection:receipt'",
                )
                .getSingle())
            .data;
    equal(attribution['customer_id'], 'b');
    equal(attribution['original_customer_id'], 'a');
    equal(attribution['money_event_id'], 'customer_collection:receipt:money');
    equal(attribution['shift_id'], 'shift_open:shift');
    equal(
      (await db
              .customSelect(
                "SELECT effective_at,reason,reverses_id,kind FROM documents WHERE id='collection_reattribution:fix'",
              )
              .getSingle())
          .data
          .toString(),
      '{effective_at: 2026-10-29, reason: Synthetic wrong customer, reverses_id: customer_collection:receipt, kind: correction}',
    );
    for (final table in jsonDecode(legacy) as List) {
      final originalRows = table[1] as List;
      final preserved =
          (await db
                  .customSelect(
                    'SELECT * FROM "${table[0]}" ORDER BY rowid LIMIT ${originalRows.length}',
                  )
                  .get())
              .map((r) => r.data)
              .toList();
      equal(jsonEncode(preserved), jsonEncode(originalRows));
    }
    final finalBefore = await snapshot();
    await rejects(() => correct(key: 'duplicate-source'));
    await rejects(() => correct(customer: 'c'));
    await rejects(
      () => db.customStatement(
        "UPDATE collection_reattributions SET amount_paisa=1",
      ),
    );
    await rejects(
      () => db.customStatement('DELETE FROM collection_reattributions'),
    );
    await rejects(
      () => db.customStatement(
        "UPDATE documents SET effective_at='2026-10-29' WHERE id='customer_collection:receipt'",
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO party_entries VALUES ('extra','collection_reattribution:fix','a','charge',1)",
      ),
    );
    await rejects(
      () => db.customStatement(
        "INSERT INTO money_events (id,document_id,role,account_id,amount_paisa) VALUES ('extra','collection_reattribution:fix','fictional','bank',1)",
      ),
    );
    equal(await snapshot(), finalBefore);
    // Electronic correction works with receiving Off: no new receipt occurred.
    await writer.collect(
      requestId: 'electronic',
      actor: 'manager',
      date: '2026-10-29',
      customerId: 'a',
      accountId: 'bank',
      tenderPaisa: 10000,
      confirmed: true,
    );
    final directBefore = await snapshot();
    await rejects(
      () => db.transaction<void>(() async {
        await db.customStatement(
          "INSERT INTO documents VALUES ('fake','fake','correction','manager','2026-10-29','2026-10-29','Asia/Karachi','Synthetic direct','customer_collection:electronic')",
        );
        await db.customStatement(
          "INSERT INTO party_entries VALUES ('fake-restore','fake','a','correction',9999),('fake-apply','fake','b','correction',-9999)",
        );
        await db.customStatement(
          "INSERT INTO collection_reattributions VALUES ('fake','customer_collection:electronic','a','b',10000,'customer_collection:electronic:money','Synthetic direct','A','B',NULL)",
        );
      }),
    );
    equal(await snapshot(), directBefore);
    final approvalCount = closedApprovals.length;
    await db.customStatement(
      "UPDATE money_accounts SET receive_enabled=0 WHERE id='bank'",
    );
    await correct(
      key: 'electronic-fix',
      collection: 'customer_collection:electronic',
    );
    equal(closedApprovals.length, approvalCount);
    equal(
      await n(
        "SELECT balance_paisa n FROM expected_money WHERE account_id='bank'",
      ),
      30000,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='a'"),
      50000,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='b'"),
      20000,
    );
    // Closing later must not relabel an earlier correction as a post-close one.
    await writer.openShift(
      requestId: 'shift2',
      actor: 'manager',
      date: '2026-10-29',
      accountId: 'cash',
      countedPaisa: 30000,
    );
    await writer.collect(
      requestId: 'open-receipt',
      actor: 'manager',
      date: '2026-10-29',
      customerId: 'a',
      accountId: 'cash',
      tenderPaisa: 5000,
      shiftId: 'shift_open:shift2',
    );
    await correct(
      key: 'open-fix',
      collection: 'customer_collection:open-receipt',
    );
    equal(closedApprovals.length, approvalCount);
    await writer.closeShift(
      requestId: 'close2',
      actor: 'manager',
      date: '2026-10-29',
      shiftId: 'shift_open:shift2',
      countedPaisa: 35000,
      reason: 'Synthetic closing',
    );
    equal(
      await n('SELECT count(*) n FROM closed_shift_collection_corrections'),
      1,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='a'"),
      50000,
    );
    equal(
      await n("SELECT balance_paisa n FROM party_balances WHERE party_id='b'"),
      15000,
    );
    // Reviewed names are snapshots, not mutable catalogue labels.
    await db.customStatement("UPDATE parties SET name='Renamed' WHERE id='b'");
    equal(
      (await db
              .customSelect(
                "SELECT to_customer_name FROM collection_reattributions WHERE document_id='collection_reattribution:fix'",
              )
              .getSingle())
          .read<String>('to_customer_name'),
      'Synthetic B',
    );
    for (final view in [
      'collection_correction_reconciliation',
      'collection_reconciliation',
      'close_reconciliation',
    ]) {
      equal((await db.customSelect('SELECT * FROM $view').get()).length, 0);
    }
    equal((await db.customSelect('PRAGMA foreign_key_check').get()).length, 0);
    equal(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
          .data
          .values
          .single,
      'ok',
    );
    print(
      'PASS: $checks collection-correction database assertions; ${occurrences.values.fold<int>(0, (a, b) => a + b)} injected write occurrences.',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
