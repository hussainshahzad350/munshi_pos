import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'database.dart';

typedef OpeningAuthority =
    Future<void> Function(String actorId, String customerId, int amountPaisa);

/// Caller supplies a live authority verifier. No permissive production default.
/// One instance owns serial posting; native SQLite transaction also enforces writes.
class CustomerOpeningWriter {
  final MunshiDatabase _db;
  final OpeningAuthority _verifyAuthority;
  final FaultInjector? fault;
  CustomerOpeningWriter(this._db, this._verifyAuthority, {this.fault});

  Future<String?> recover(String requestId) async {
    final rows = await _db
        .customSelect(
          'SELECT result_id FROM requests WHERE id=?',
          variables: [Variable(requestId)],
        )
        .get();
    return rows.isEmpty ? null : rows.single.read<String>('result_id');
  }

  Future<String> post({
    required String requestId,
    required String actorId,
    required String customerId,
    required int amountPaisa,
    required String effectiveDate,
    required String note,
  }) async {
    bounded(amountPaisa, maxAmount);
    if (amountPaisa < 0 ||
        requestId.isEmpty ||
        actorId.isEmpty ||
        note.trim().isEmpty) {
      throw ArgumentError(
        'Opening requires identity, nonnegative amount and reason',
      );
    }
    final date = DateTime.tryParse(effectiveDate);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(effectiveDate) ||
        date == null ||
        date.toIso8601String().substring(0, 10) != effectiveDate)
      throw ArgumentError('Invalid effective date');
    final payload = jsonEncode([
      'customer_opening',
      actorId,
      customerId,
      amountPaisa,
      effectiveDate,
      note,
    ]);
    final result = await _db.transaction(() async {
      await _verifyAuthority(actorId, customerId, amountPaisa);
      final prior = await _db
          .customSelect(
            'SELECT canonical_payload,result_id FROM requests WHERE id=?',
            variables: [Variable(requestId)],
          )
          .get();
      if (prior.isNotEmpty) {
        if (prior.single.read<String>('canonical_payload') != payload)
          throw StateError('Request payload conflict');
        return prior.single.read<String>('result_id');
      }
      final parties = await _db
          .customSelect(
            "SELECT id FROM parties WHERE id=? AND kind='customer'",
            variables: [Variable(customerId)],
          )
          .get();
      if (parties.isEmpty) throw StateError('Customer not found');
      final id = 'opening:$requestId';
      await _db
          .customStatement('INSERT INTO documents VALUES (?,?,?,?,?,?,?,?,?)', [
            id,
            requestId,
            'customer_opening',
            actorId,
            effectiveDate,
            DateTime.now().toUtc().toIso8601String(),
            'Asia/Karachi',
            note,
            null,
          ]);
      fault?.call(WriteBoundary.document);
      await _db.customStatement(
        'INSERT INTO party_entries VALUES (?,?,?,?,?)',
        [id, id, customerId, 'opening', amountPaisa],
      );
      fault?.call(WriteBoundary.ledger);
      await _db.customStatement('INSERT INTO audit_events VALUES (?,?,?,?,?)', [
        id,
        id,
        actorId,
        'customer_opening',
        note,
      ]);
      fault?.call(WriteBoundary.audit);
      await _db.customStatement('INSERT INTO requests VALUES (?,?,?)', [
        requestId,
        payload,
        id,
      ]);
      fault?.call(WriteBoundary.request);
      fault?.call(WriteBoundary.beforeCommit);
      return id;
    });
    fault?.call(WriteBoundary.afterCommit);
    return result;
  }
}
