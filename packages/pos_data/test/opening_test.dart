import 'dart:io';
import 'package:pos_core/posting.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/customer_opening.dart';

var assertions = 0;
void check(bool valid, String label) {
  assertions++;
  if (!valid) throw StateError(label);
}

Future<void> rejects(Future<void> Function() operation) async {
  var rejected = false;
  try {
    await operation();
  } catch (_) {
    rejected = true;
  }
  check(rejected, 'Expected failure');
}

Future<void> main() async {
  final dir = Directory.current.createTempSync('synthetic_opening_');
  final file = File('${dir.path}/shop.sqlite');
  final schema = File('sql/001_foundation.sql').readAsStringSync();
  var db = MunshiDatabase(file, schema);
  Future<void> authority(String actor, String customer, int amount) async {
    if (actor != 'manager') throw StateError('Authority denied');
  }

  Future<String> post(
    CustomerOpeningWriter writer, {
    String request = 'r',
    String actor = 'manager',
    int amount = 200000,
  }) => writer.post(
    requestId: request,
    actorId: actor,
    customerId: 'c',
    amountPaisa: amount,
    effectiveDate: '2026-10-28',
    note: 'Synthetic cutover',
  );
  try {
    await db.customStatement(
      "INSERT INTO parties VALUES ('c','customer','Synthetic اردو customer')",
    );
    for (final boundary in [
      WriteBoundary.document,
      WriteBoundary.ledger,
      WriteBoundary.audit,
      WriteBoundary.request,
      WriteBoundary.beforeCommit,
    ]) {
      final writer = CustomerOpeningWriter(
        db,
        authority,
        fault: (at) {
          if (at == boundary) throw StateError('Injected $at');
        },
      );
      await rejects(() => post(writer));
      for (final table in [
        'documents',
        'party_entries',
        'requests',
        'audit_events',
      ]) {
        check(
          (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
                  .read<int>('n') ==
              0,
          'Rollback $boundary/$table',
        );
      }
    }
    await rejects(
      () => post(CustomerOpeningWriter(db, authority), actor: 'cashier'),
    );
    final lostResponse = CustomerOpeningWriter(
      db,
      authority,
      fault: (at) {
        if (at == WriteBoundary.afterCommit) throw StateError('Lost response');
      },
    );
    await rejects(() => post(lostResponse));
    await db.close();
    db = MunshiDatabase(file, schema);
    final writer = CustomerOpeningWriter(db, authority);
    check(await writer.recover('r') == 'opening:r', 'Durable committed result');
    check(
      await post(writer) == 'opening:r',
      'Same request returns same result',
    );
    final simultaneous = await Future.wait(
      List.generate(8, (_) => post(writer)),
    );
    check(
      simultaneous.every((id) => id == 'opening:r'),
      'Concurrent duplicate submission',
    );
    await rejects(() => post(writer, amount: 200001));
    await rejects(() => post(writer, request: 'another-opening'));
    check(
      (await db
                  .customSelect('SELECT balance_paisa FROM party_balances')
                  .getSingle())
              .read<int>('balance_paisa') ==
          200000,
      'AC-LG-01 opening',
    );
    for (final table in ['money_events', 'stock_movements']) {
      check(
        (await db.customSelect('SELECT count(*) n FROM $table').getSingle())
                .read<int>('n') ==
            0,
        'No opening effects in $table',
      );
    }
    check(
      (await db.customSelect('PRAGMA integrity_check').getSingle())
              .data
              .values
              .single ==
          'ok',
      'Integrity',
    );
    stdout.writeln(
      'PASS $assertions Dart/Drift opening integration assertions; synthetic SQLite only',
    );
  } finally {
    await db.close();
    dir.deleteSync(recursive: true);
  }
}
