import 'purchase_source_command.dart';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'package:pos_core/settlement.dart';
import 'database.dart';

/// Mandatory live authority callback, evaluated in the posting transaction.
/// Full login/caps/approval implementation remains a separate foundation gate.
typedef StockAuthority =
    Future<void> Function(String actor, String action, String payload);

class SaleItem {
  final String productId, unit;
  final int quantityBase, ratePaisa;
  const SaleItem(this.productId, this.quantityBase, this.unit, this.ratePaisa);
  List<Object> get payload => [productId, quantityBase, unit, ratePaisa];
}

/// Restricted ordinary-stock prototype. No expiry, negative stock, discounts,
/// walk-in or split tender is silently approximated by this writer.
class PositiveStockWriter {
  final MunshiDatabase db;
  final StockAuthority authority;
  final FaultInjector? fault;
  PositiveStockWriter(this.db, this.authority, {this.fault});

  Future<List<QueryRow>> rows(String sql, List<Object> args) => db
      .customSelect(
        sql,
        variables: args
            .map(
              (v) =>
                  v is int ? Variable<int>(v) : Variable<String>(v as String),
            )
            .toList(),
      )
      .get();

  Future<String> _post(
    String key,
    String actor,
    String date,
    String action,
    List<Object?> input,
    Future<void> Function(String id) effects, {
    String? reversesId,
    String? reason,
  }) async {
    final parsed = DateTime.tryParse(date);
    if (key.isEmpty ||
        actor.isEmpty ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != date)
      throw ArgumentError('Invalid posting identity/date');
    final payload = jsonEncode([action, actor, date, ...input]);
    final result = await db.transaction(() async {
      await authority(actor, action, payload);
      final prior = await rows(
        'SELECT canonical_payload,result_id FROM requests WHERE id=?',
        [key],
      );
      if (prior.isNotEmpty) {
        if (prior.single.read<String>('canonical_payload') != payload)
          throw StateError('Request payload conflict');
        return prior.single.read<String>('result_id');
      }
      final id = '$action:$key';
      // Detailed source type is immutable audit action; v1 document kind stays compatible.
      await db
          .customStatement('INSERT INTO documents VALUES (?,?,?,?,?,?,?,?,?)', [
            id,
            key,
            action == 'stock_opening'
                ? 'stock_opening'
                : action == 'supplier_opening'
                ? 'supplier_opening'
                : action == 'collection_reattribution'
                ? 'correction'
                : action == 'sale'
                ? 'sale'
                : action == 'account_opening'
                ? 'account_opening'
                : 'receipt',
            actor,
            date,
            DateTime.now().toUtc().toIso8601String(),
            'Asia/Karachi',
            reason ?? action,
            reversesId,
          ]);
      fault?.call(WriteBoundary.document);
      await effects(id);
      final view = switch (action) {
        'sale' => 'sale_reconciliation',
        'accepted_receipt' => 'receipt_reconciliation',
        'sale_return' => 'return_reconciliation',
        'equal_exchange' => 'exchange_reconciliation',
        'collection_reattribution' => 'collection_correction_reconciliation',
        'customer_waiver' => 'waiver_reconciliation',
        'customer_refund' => 'refund_reconciliation',
        'customer_collection' => 'collection_reconciliation',
        'shift_close' => 'close_reconciliation',
        'supplier_payment' ||
        'owner_withdrawal' ||
        'paid_expense' ||
        'transfer' ||
        'stock_loss' => 'operation_reconciliation',
        _ => null,
      };
      if (view != null) {
        if ((await rows('SELECT * FROM $view WHERE document_id=?', [
          id,
        ])).isNotEmpty) {
          throw StateError('Posting reconciliation failed');
        }
      }
      await db.customStatement('INSERT INTO audit_events VALUES (?,?,?,?,?)', [
        id,
        id,
        actor,
        action,
        payload,
      ]);
      fault?.call(WriteBoundary.audit);
      await db.customStatement('INSERT INTO requests VALUES (?,?,?)', [
        key,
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

  Future<String> savePurchase({
    required String requestId,
    required String actor,
    required String date,
    required String supplierId,
    required String productId,
    required int quantityBase,
    required int totalCostPaisa,
    PurchaseSourceCommand? review,
  }) {
    if (review != null &&
        (review.requestId != requestId ||
            review.date != date ||
            review.supplierId != supplierId ||
            review.productId != productId ||
            review.quantityBase != quantityBase ||
            review.totalCostPaisa != totalCostPaisa)) {
      throw ArgumentError('Purchase review differs from source');
    }
    bounded(quantityBase, maxQuantity);
    bounded(totalCostPaisa, maxAmount);
    if (quantityBase <= 0 || totalCostPaisa < 0)
      throw ArgumentError('Invalid purchase');
    return _post(
      requestId,
      actor,
      date,
      'purchase_source',
      review?.financialValues ??
          [supplierId, productId, quantityBase, totalCostPaisa],
      (id) async {
        await db.customStatement(
          'INSERT INTO purchase_sources VALUES (?,?,?,?,?)',
          [id, supplierId, productId, quantityBase, totalCostPaisa],
        );
        fault?.call(WriteBoundary.ledger);
      },
    );
  }

  Future<(int, int)> _stock(
    String product, {
    String bucket = 'saleable',
  }) async {
    final mismatch = await rows(
      'SELECT * FROM stock_reconciliation WHERE product_id=?',
      [product],
    );
    if (mismatch.isNotEmpty) throw StateError('Stock reconciliation required');
    final balances = await rows(
      'SELECT quantity_base,value_paisa FROM stock_balances WHERE product_id=? AND bucket=?',
      [product, bucket],
    );
    return balances.isEmpty
        ? (0, 0)
        : (
            balances.single.read<int>('quantity_base'),
            balances.single.read<int>('value_paisa'),
          );
  }

  Future<void> _move(
    String id,
    String product,
    String role,
    int qty,
    int value, {
    String bucket = 'saleable',
  }) async {
    final before = await _stock(product, bucket: bucket);
    final q = bounded(before.$1 + qty, maxQuantity),
        v = bounded(before.$2 + value, maxAmount);
    if (q < 0 || v < 0 || (q == 0 && v != 0))
      throw StateError('Invalid resulting inventory');
    await db.customStatement(
      'INSERT INTO stock_movements VALUES (?,?,?,?,?,?,?)',
      ["$id:$role", id, product, bucket, role, qty, value],
    );
    await db.customStatement(
      'INSERT INTO stock_balances VALUES (?,?,?,?) ON CONFLICT(product_id,bucket) DO UPDATE SET quantity_base=excluded.quantity_base,value_paisa=excluded.value_paisa',
      [product, bucket, q, v],
    );
    fault?.call(WriteBoundary.stock);
  }

  Future<void> _entry(
    String id,
    String party,
    String role,
    int value, {
    String? entrySuffix,
  }) async {
    final balance = (await rows(
      'SELECT balance_paisa FROM party_balances WHERE party_id=?',
      [party],
    )).single.read<int>('balance_paisa');
    bounded(balance + value, maxAmount);
    await db.customStatement('INSERT INTO party_entries VALUES (?,?,?,?,?)', [
      '$id:${entrySuffix ?? role}',
      id,
      party,
      role,
      value,
    ]);
    fault?.call(WriteBoundary.ledger);
  }

  Future<String> accept({
    required String requestId,
    required String actor,
    required String date,
    required String sourceId,
    required int quantityBase,
  }) {
    bounded(quantityBase, maxQuantity);
    if (quantityBase <= 0)
      throw ArgumentError('Positive accepted quantity required');
    return _post(
      requestId,
      actor,
      date,
      'accepted_receipt',
      [sourceId, quantityBase],
      (id) async {
        final source = (await rows(
          'SELECT * FROM purchase_sources WHERE document_id=?',
          [sourceId],
        )).single;
        final saved = (await rows(
          'SELECT canonical_payload FROM requests WHERE result_id=?',
          [sourceId],
        )).single;
        final payload =
            jsonDecode(saved.read<String>('canonical_payload')) as List;
        if (payload.length == 8) {
          final review = PurchaseSourceCommand.read(
            payload.last as Map<String, dynamic>,
          );
          final product = (await rows(
            'SELECT base_unit FROM products WHERE id=?',
            [review.productId],
          )).single;
          if (product.read<String>('base_unit') != review.baseUnit) {
            throw StateError(
              'Product measurement changed since the purchase source was recorded',
            );
          }
        }
        final accepted = (await rows(
          'SELECT coalesce(sum(quantity_base),0) q FROM accepted_receipts WHERE source_id=?',
          [sourceId],
        )).single.read<int>('q');
        final cost = cumulativeShare(
          source.read<int>('total_cost_paisa'),
          source.read<int>('quantity_base'),
          accepted,
          quantityBase,
        );
        await db.customStatement(
          'INSERT INTO accepted_receipts VALUES (?,?,?,?)',
          [id, sourceId, quantityBase, cost],
        );
        await _move(
          id,
          source.read<String>('product_id'),
          'accepted',
          quantityBase,
          cost,
        );
        await _entry(id, source.read<String>('supplier_id'), 'charge', cost);
      },
    );
  }

  Future<String> accountOpening({
    required String requestId,
    required String actor,
    required String date,
    required String accountId,
    required int amountPaisa,
    String? note,
  }) {
    bounded(amountPaisa, maxAmount);
    if (amountPaisa < 0 || (note != null && note.trim().isEmpty))
      throw ArgumentError('Nonnegative opening and valid note required');
    return _post(
      requestId,
      actor,
      date,
      'account_opening',
      [accountId, amountPaisa, if (note != null) note],
      (id) async {
        if ((await rows('SELECT id FROM money_accounts WHERE id=?', [
          accountId,
        ])).isEmpty)
          throw StateError('Account missing');
        if ((await rows('SELECT id FROM money_events WHERE account_id=?', [
          accountId,
        ])).isNotEmpty)
          throw StateError('Opening must precede movements');
        await db.customStatement(
          'INSERT INTO account_openings VALUES (?,?,?)',
          [accountId, id, amountPaisa],
        );
        fault?.call(WriteBoundary.ledger);
      },
      reason: note,
    );
  }

  Future<String> openShift({
    required String requestId,
    required String actor,
    required String date,
    required String accountId,
    required int countedPaisa,
  }) {
    bounded(countedPaisa, maxAmount);
    if (countedPaisa < 0) throw ArgumentError('Invalid count');
    return _post(
      requestId,
      actor,
      date,
      'shift_open',
      [accountId, countedPaisa],
      (id) async {
        await db.customStatement('INSERT INTO shifts VALUES (?,?,?,?)', [
          id,
          'register-1',
          accountId,
          countedPaisa,
        ]);
      },
    );
  }

  Future<String> _money(
    String id,
    String role,
    String accountId,
    int amount, {
    String? shiftId,
    String eventSuffix = 'money',
  }) async {
    final account = (await rows('SELECT * FROM money_accounts WHERE id=?', [
      accountId,
    ])).single;
    if (account.read<String>('kind') == 'cash') {
      if (shiftId == null ||
          (await rows(
            'SELECT s.document_id FROM shifts s WHERE s.document_id=? AND s.cash_account_id=? AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
            [shiftId, accountId],
          )).isEmpty)
        throw StateError('Matching open shift required');
    } else if (shiftId != null) {
      throw ArgumentError('Electronic movement has no drawer shift');
    }
    final balance = (await rows(
      'SELECT balance_paisa FROM expected_money WHERE account_id=?',
      [accountId],
    )).single.read<int>('balance_paisa');
    if (bounded(balance + amount, maxAmount) < 0)
      throw StateError('Insufficient recorded funds');
    await db.customStatement(
      'INSERT INTO money_events (id,document_id,role,account_id,amount_paisa,shift_id) VALUES (?,?,?,?,?,?)',
      ['$id:$eventSuffix', id, role, accountId, amount, shiftId],
    );
    await db.customStatement('INSERT INTO money_event_snapshots VALUES (?,?)', [
      '$id:$eventSuffix',
      account.read<String>('name'),
    ]);
    fault?.call(WriteBoundary.money);
    return account.read<String>('name');
  }

  Future<String> collect({
    required String requestId,
    required String actor,
    required String date,
    required String customerId,
    required String accountId,
    required int tenderPaisa,
    int actualChangePaisa = 0,
    bool confirmed = false,
    String reference = '',
    String? shiftId,
  }) {
    bounded(tenderPaisa, maxAmount);
    bounded(actualChangePaisa, maxAmount);
    if (tenderPaisa <= 0 ||
        actualChangePaisa < 0 ||
        actualChangePaisa >= tenderPaisa)
      throw ArgumentError('Positive retained payment required');
    return _post(
      requestId,
      actor,
      date,
      'customer_collection',
      [
        customerId,
        accountId,
        tenderPaisa,
        actualChangePaisa,
        confirmed,
        reference,
        shiftId,
      ],
      (id) async {
        if ((await rows(
          "SELECT id FROM parties WHERE id=? AND kind='customer'",
          [customerId],
        )).isEmpty)
          throw StateError('Customer required');
        final account = (await rows(
          'SELECT * FROM money_accounts WHERE id=? AND receive_enabled=1',
          [accountId],
        )).single;
        if (account.read<String>('kind') != 'cash' &&
            (!confirmed || actualChangePaisa != 0))
          throw StateError(
            'Confirmed electronic receipt required; no fictional change',
          );
        final dues = (await rows(
          'SELECT balance_paisa FROM party_balances WHERE party_id=?',
          [customerId],
        )).single.read<int>('balance_paisa');
        final retained = tenderPaisa - actualChangePaisa;
        final settlement = settleDues(dues, retained);
        final name = await _money(
          id,
          'customer_collection',
          accountId,
          retained,
          shiftId: shiftId,
        );
        await _entry(id, customerId, 'receipt', -settlement.applied);
        if (settlement.refundDue > 0)
          await db.customStatement(
            'INSERT INTO refund_obligations VALUES (?,?,?)',
            [id, customerId, settlement.refundDue],
          );
        await db.customStatement(
          'INSERT INTO customer_collections VALUES (?,?,?,?,?,?,?,?,?)',
          [
            id,
            customerId,
            '$id:money',
            tenderPaisa,
            actualChangePaisa,
            retained,
            settlement.applied,
            name,
            reference,
          ],
        );
      },
    );
  }

  /// Reattributes a fully applied standalone collection, without physical money.
  /// Excess/refund cases and corrections of a correction are not supported yet.
  Future<String> correctCollectionCustomer({
    required String requestId,
    required String actor,
    required String date,
    required String collectionId,
    required String customerId,
    required String reason,
  }) {
    if (db.schemaVersion < 6) throw StateError('Correction migration required');
    if (reason.trim().isEmpty)
      throw ArgumentError('Correction reason required');
    return _post(
      requestId,
      actor,
      date,
      'collection_reattribution',
      [collectionId, customerId, reason],
      (id) async {
        final source = (await rows(
          'SELECT c.*,m.account_id,m.shift_id FROM customer_collections c JOIN money_events m ON m.id=c.money_event_id WHERE c.document_id=?',
          [collectionId],
        )).single;
        final from = source.read<String>('customer_id');
        final amount = source.read<int>('retained_paisa');
        if (from == customerId ||
            amount != source.read<int>('applied_paisa') ||
            (await rows(
              'SELECT document_id FROM refund_obligations WHERE document_id=?',
              [collectionId],
            )).isNotEmpty)
          throw StateError(
            'Distinct customer and fully applied collection required',
          );
        final target = (await rows(
          "SELECT p.name,b.balance_paisa FROM parties p JOIN party_balances b ON b.party_id=p.id WHERE p.id=? AND p.kind='customer'",
          [customerId],
        )).single;
        if (target.read<int>('balance_paisa') < amount)
          throw StateError(
            'Target dues cannot absorb this correction; excess settlement unsupported',
          );
        final fromName = (await rows('SELECT name FROM parties WHERE id=?', [
          from,
        ])).single.read<String>('name');
        final shift = source.readNullable<String>('shift_id');
        String? closedId;
        if (shift != null) {
          final closed = await rows(
            'SELECT document_id FROM shift_closes WHERE shift_id=?',
            [shift],
          );
          if (closed.isNotEmpty) {
            closedId = closed.single.read<String>('document_id');
            await authority(
              actor,
              'closed_shift_correction',
              jsonEncode([
                collectionId,
                source.read<String>('money_event_id'),
                source.read<String>('account_id'),
                shift,
                closedId,
                from,
                customerId,
                amount,
                date,
                reason,
              ]),
            );
          }
        }
        await _entry(id, from, 'correction', amount, entrySuffix: 'restore');
        await _entry(
          id,
          customerId,
          'correction',
          -amount,
          entrySuffix: 'reattribute',
        );
        await db.customStatement(
          'INSERT INTO collection_reattributions VALUES (?,?,?,?,?,?,?,?,?,?)',
          [
            id,
            collectionId,
            from,
            customerId,
            amount,
            source.read<String>('money_event_id'),
            reason,
            fromName,
            target.read<String>('name'),
            closedId,
          ],
        );
        fault?.call(WriteBoundary.ledger);
      },
      reversesId: collectionId,
      reason: reason,
    );
  }

  /// A distinct noncash write-off of current running dues, never a receipt.
  Future<String> waiveCustomerDues({
    required String requestId,
    required String actor,
    required String date,
    required String customerId,
    required int amountPaisa,
    required String reason,
  }) {
    if (db.schemaVersion < 7) throw StateError('Waiver migration required');
    bounded(amountPaisa, maxAmount);
    if (amountPaisa <= 0 || reason.trim().isEmpty)
      throw ArgumentError('Positive waiver and reviewed reason required');
    return _post(
      requestId,
      actor,
      date,
      'customer_waiver',
      [customerId, amountPaisa, reason],
      (id) async {
        final customer = (await rows(
          "SELECT p.name,b.balance_paisa FROM parties p JOIN party_balances b ON b.party_id=p.id WHERE p.id=? AND p.kind='customer'",
          [customerId],
        )).single;
        if (customer.read<int>('balance_paisa') < amountPaisa)
          throw StateError('Waiver exceeds current dues');
        await _entry(id, customerId, 'waiver', -amountPaisa);
        await db.customStatement(
          'INSERT INTO customer_waivers VALUES (?,?,?,?,?)',
          [id, customerId, amountPaisa, reason, customer.read<String>('name')],
        );
        fault?.call(WriteBoundary.ledger);
      },
      reason: reason,
    );
  }

  Future<String> closeShift({
    required String requestId,
    required String actor,
    required String date,
    required String shiftId,
    required int countedPaisa,
    required String reason,
  }) {
    bounded(countedPaisa, maxAmount);
    if (countedPaisa < 0 || reason.trim().isEmpty)
      throw ArgumentError('Count and reason required');
    return _post(
      requestId,
      actor,
      date,
      'shift_close',
      [shiftId, countedPaisa, reason],
      (id) async {
        final shift = (await rows(
          'SELECT s.cash_account_id FROM shifts s WHERE s.document_id=? AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
          [shiftId],
        )).single;
        final account = shift.read<String>('cash_account_id');
        final expected = (await rows(
          'SELECT balance_paisa FROM expected_money WHERE account_id=?',
          [account],
        )).single.read<int>('balance_paisa');
        final difference = bounded(countedPaisa - expected, maxAmount);
        // Authority callback covers this exact close/count and must approve variance.
        if (difference != 0) {
          await authority(
            actor,
            'cash_variance',
            jsonEncode([shiftId, expected, countedPaisa, difference, reason]),
          );
          await _money(
            id,
            'cash_variance',
            account,
            difference,
            shiftId: shiftId,
          );
        }
        await db.customStatement(
          'INSERT INTO shift_closes VALUES (?,?,?,?,?,?)',
          [id, shiftId, expected, countedPaisa, difference, reason],
        );
        fault?.call(WriteBoundary.ledger);
      },
    );
  }

  /// Original signed supplier position; authority remains mandatory and live.
  Future<String> supplierOpening({
    required String requestId,
    required String actor,
    required String date,
    required String supplierId,
    required int amountPaisa,
    required String note,
  }) {
    bounded(amountPaisa, maxAmount);
    if (note.trim().isEmpty) throw ArgumentError('Opening evidence required');
    return _post(
      requestId,
      actor,
      date,
      'supplier_opening',
      [supplierId, amountPaisa, note],
      (id) async {
        if ((await rows(
          "SELECT id FROM parties WHERE id=? AND kind='supplier'",
          [supplierId],
        )).isEmpty)
          throw StateError('Supplier not found');
        await _entry(id, supplierId, 'opening', amountPaisa);
      },
      reason: note,
    );
  }

  Future<String> openingStock({
    required String requestId,
    required String actor,
    required String date,
    required String productId,
    required int quantityBase,
    required int valuePaisa,
  }) {
    bounded(quantityBase, maxQuantity);
    bounded(valuePaisa, maxAmount);
    if (quantityBase <= 0 || valuePaisa < 0)
      throw ArgumentError('Opening quantity and evidenced value required');
    return _post(
      requestId,
      actor,
      date,
      'stock_opening',
      [productId, quantityBase, valuePaisa],
      (id) async {
        if ((await rows('SELECT id FROM stock_movements WHERE product_id=?', [
          productId,
        ])).isNotEmpty)
          throw StateError('Stock opening must precede movements');
        await db.customStatement(
          'INSERT INTO stock_openings VALUES (?,?,?,?)',
          [productId, id, quantityBase, valuePaisa],
        );
        await _move(id, productId, 'opening', quantityBase, valuePaisa);
      },
    );
  }

  Future<String> loseStock({
    required String requestId,
    required String actor,
    required String date,
    required String productId,
    required int quantityBase,
    required String reason,
  }) {
    bounded(quantityBase, maxQuantity);
    if (quantityBase <= 0 ||
        !['expired', 'damaged', 'spoiled', 'missing'].contains(reason))
      throw ArgumentError('Loss quantity/reason required');
    return _post(
      requestId,
      actor,
      date,
      'stock_loss',
      [productId, quantityBase, reason],
      (id) async {
        final before = await _stock(productId);
        final cost = removalCost(before.$1, before.$2, quantityBase);
        final unit = (await rows('SELECT base_unit FROM products WHERE id=?', [
          productId,
        ])).single.read<String>('base_unit');
        await _move(id, productId, 'loss', -quantityBase, -cost);
        await db.customStatement(
          'INSERT INTO stock_losses VALUES (?,?,?,?,?,?)',
          [id, productId, quantityBase, unit, cost, reason],
        );
      },
    );
  }

  Future<String> _outflow(
    String request,
    String actor,
    String date,
    String action,
    String account,
    int amount,
    String description,
    String? supplier,
    String? shift,
  ) {
    bounded(amount, maxAmount);
    if (amount <= 0 || description.trim().isEmpty)
      throw ArgumentError('Amount/reason required');
    return _post(
      request,
      actor,
      date,
      action,
      [account, amount, description, supplier, shift],
      (id) async {
        if (supplier != null &&
            (await rows(
              "SELECT id FROM parties WHERE id=? AND kind='supplier'",
              [supplier],
            )).isEmpty)
          throw StateError('Supplier required');
        await _money(id, action, account, -amount, shiftId: shift);
        if (supplier != null) await _entry(id, supplier, 'receipt', -amount);
        await db.customStatement(
          'INSERT INTO money_operations VALUES (?,?,?,?,?,?)',
          [id, action, supplier, amount, '$id:money', description],
        );
      },
    );
  }

  Future<String> paySupplier({
    required String requestId,
    required String actor,
    required String date,
    required String supplierId,
    required String accountId,
    required int amountPaisa,
    required String reason,
    String? shiftId,
  }) => _outflow(
    requestId,
    actor,
    date,
    'supplier_payment',
    accountId,
    amountPaisa,
    reason,
    supplierId,
    shiftId,
  );
  Future<String> ownerWithdrawal({
    required String requestId,
    required String actor,
    required String date,
    required String accountId,
    required int amountPaisa,
    required String reason,
    String? shiftId,
  }) => _outflow(
    requestId,
    actor,
    date,
    'owner_withdrawal',
    accountId,
    amountPaisa,
    reason,
    null,
    shiftId,
  );

  Future<String> payExpense({
    required String requestId,
    required String actor,
    required String date,
    required String accountId,
    required int amountPaisa,
    required String category,
    required String description,
    String? shiftId,
  }) {
    bounded(amountPaisa, maxAmount);
    if (amountPaisa <= 0) throw ArgumentError('Positive paid expense required');
    return _post(
      requestId,
      actor,
      date,
      'paid_expense',
      [accountId, amountPaisa, category, description, shiftId],
      (id) async {
        await _money(
          id,
          'paid_expense',
          accountId,
          -amountPaisa,
          shiftId: shiftId,
        );
        await db.customStatement(
          'INSERT INTO paid_expenses VALUES (?,?,?,?,?,?)',
          [id, id, amountPaisa, category, description, '$id:money'],
        );
      },
    );
  }

  Future<String> transfer({
    required String requestId,
    required String actor,
    required String date,
    required String sourceId,
    required String destinationId,
    required int amountPaisa,
    int feePaisa = 0,
    required bool confirmed,
    required String reference,
    String? sourceShiftId,
    String? destinationShiftId,
  }) {
    completedTransfer(amountPaisa, feePaisa);
    if (sourceId == destinationId || !confirmed || reference.trim().isEmpty)
      throw ArgumentError(
        'Distinct accounts and completed transfer evidence required',
      );
    return _post(
      requestId,
      actor,
      date,
      'transfer',
      [
        sourceId,
        destinationId,
        amountPaisa,
        feePaisa,
        confirmed,
        reference,
        sourceShiftId,
        destinationShiftId,
      ],
      (id) async {
        await _money(
          id,
          'transfer_out',
          sourceId,
          -amountPaisa,
          shiftId: sourceShiftId,
          eventSuffix: 'out',
        );
        await _money(
          id,
          'transfer_in',
          destinationId,
          amountPaisa,
          shiftId: destinationShiftId,
          eventSuffix: 'in',
        );
        if (feePaisa > 0) {
          await _money(
            id,
            'transfer_fee',
            sourceId,
            -feePaisa,
            shiftId: sourceShiftId,
            eventSuffix: 'fee',
          );
          await db.customStatement(
            'INSERT INTO paid_expenses VALUES (?,?,?,?,?,?)',
            [
              '$id:fee',
              id,
              feePaisa,
              'Other',
              'Transfer fee: $reference',
              '$id:fee',
            ],
          );
        }
        await db.customStatement('INSERT INTO transfers VALUES (?,?,?,?,?)', [
          id,
          sourceId,
          destinationId,
          amountPaisa,
          feePaisa,
        ]);
      },
    );
  }

  /// First exchange slice: equal net price, different products, no actual money.
  /// The outer transaction owns durability; child savepoints are not commits.
  Future<String> equalExchange({
    required String requestId,
    required String actor,
    required String date,
    required String saleId,
    required int lineNumber,
    required int quantityBase,
    required String bucket,
    required String reason,
    required List<SaleItem> replacement,
  }) {
    final frozen = List<SaleItem>.unmodifiable(replacement);
    if (db.schemaVersion < 5) throw StateError('Exchange migration required');
    return _post(
      requestId,
      actor,
      date,
      'equal_exchange',
      [
        saleId,
        lineNumber,
        quantityBase,
        bucket,
        reason,
        frozen.map((e) => e.payload).toList(),
      ],
      (id) async {
        // A new composite must not adopt a separately posted child whose
        // request key happens to collide with this internal namespace.
        if ((await rows('SELECT id FROM documents WHERE request_id IN (?,?)', [
          '$id:replacement',
          '$id:return',
        ])).isNotEmpty) {
          throw StateError('Exchange child request identity already exists');
        }
        final original = (await rows(
          'SELECT s.customer_id,l.product_id FROM sales s JOIN sale_lines l ON l.document_id=s.document_id WHERE s.document_id=? AND l.line_number=?',
          [saleId, lineNumber],
        )).single;
        if (frozen.any(
          (e) => e.productId == original.read<String>('product_id'),
        ))
          throw ArgumentError('Same-product exchange is not supported yet');
        final child = PositiveStockWriter(
          db,
          authority,
          fault: (at) {
            // A released nested savepoint has not committed the enclosing exchange.
            if (at != WriteBoundary.afterCommit) fault?.call(at);
          },
        );
        // Charge replacement first so this explicitly linked return offsets it;
        // it cannot create a temporary spendable advance or consume an old refund.
        final replacementId = await child.sell(
          requestId: '$id:replacement',
          actor: actor,
          date: date,
          customerId: original.read<String>('customer_id'),
          items: frozen,
        );
        final returnId = await child.returnLine(
          requestId: '$id:return',
          actor: actor,
          date: date,
          saleId: saleId,
          lineNumber: lineNumber,
          quantityBase: quantityBase,
          bucket: bucket,
          reason: reason,
        );
        await db.customStatement(
          'INSERT INTO equal_exchanges VALUES (?,?,?,?,?)',
          [id, returnId, replacementId, 0, reason],
        );
        fault?.call(WriteBoundary.ledger);
      },
    );
  }

  Future<String> returnLine({
    required String requestId,
    required String actor,
    required String date,
    required String saleId,
    required int lineNumber,
    required int quantityBase,
    required String bucket,
    required String reason,
  }) {
    bounded(quantityBase, maxQuantity);
    if (quantityBase <= 0 ||
        !['saleable', 'quarantine'].contains(bucket) ||
        reason.trim().isEmpty)
      throw ArgumentError('Invalid return');
    return _post(
      requestId,
      actor,
      date,
      'sale_return',
      [saleId, lineNumber, quantityBase, bucket, reason],
      (id) async {
        final line = (await rows(
          'SELECT l.*,s.customer_id FROM sale_lines l JOIN sales s ON s.document_id=l.document_id WHERE l.document_id=? AND l.line_number=?',
          [saleId, lineNumber],
        )).single;
        final returned = (await rows(
          'SELECT coalesce(sum(quantity_base),0) q FROM sale_returns WHERE sale_id=? AND line_number=?',
          [saleId, lineNumber],
        )).single.read<int>('q');
        final credit = cumulativeShare(
          line.read<int>('amount_paisa'),
          line.read<int>('quantity_base'),
          returned,
          quantityBase,
        );
        final cost = cumulativeShare(
          line.read<int>('cogs_paisa'),
          line.read<int>('quantity_base'),
          returned,
          quantityBase,
        );
        final customer = line.read<String>('customer_id');
        final dues = (await rows(
          'SELECT balance_paisa FROM party_balances WHERE party_id=?',
          [customer],
        )).single.read<int>('balance_paisa');
        final settlement = settleDues(dues, credit);
        await db.customStatement(
          'INSERT INTO sale_returns VALUES (?,?,?,?,?,?,?,?,?)',
          [
            id,
            saleId,
            lineNumber,
            quantityBase,
            bucket,
            credit,
            cost,
            settlement.applied,
            reason,
          ],
        );
        await _move(
          id,
          line.read<String>('product_id'),
          'return',
          quantityBase,
          cost,
          bucket: bucket,
        );
        await _entry(id, customer, 'return', -settlement.applied);
        if (settlement.refundDue > 0)
          await db.customStatement(
            'INSERT INTO refund_obligations VALUES (?,?,?)',
            [id, customer, settlement.refundDue],
          );
      },
    );
  }

  Future<String> refund({
    required String requestId,
    required String actor,
    required String date,
    required String obligationId,
    required int amountPaisa,
    required String accountId,
    required bool confirmed,
  }) {
    bounded(amountPaisa, maxAmount);
    if (amountPaisa <= 0 || !confirmed)
      throw ArgumentError('Confirmed positive actual refund required');
    return _post(
      requestId,
      actor,
      date,
      'customer_refund',
      [obligationId, amountPaisa, accountId, confirmed],
      (id) async {
        final remaining = (await rows(
          'SELECT remaining_paisa FROM refund_balances WHERE document_id=?',
          [obligationId],
        )).single.read<int>('remaining_paisa');
        if (amountPaisa > remaining)
          throw StateError('Refund exceeds remaining obligation');
        final account = (await rows(
          "SELECT name FROM money_accounts WHERE id=? AND kind IN ('bank','wallet')",
          [accountId],
        )).single;
        final balance = (await rows(
          'SELECT balance_paisa FROM expected_money WHERE account_id=?',
          [accountId],
        )).single.read<int>('balance_paisa');
        if (balance < amountPaisa)
          throw StateError('Insufficient recorded funds');
        final event = '$id:refund';
        await db.customStatement(
          'INSERT INTO money_events (id,document_id,role,account_id,amount_paisa) VALUES (?,?,?,?,?)',
          [event, id, 'customer_refund', accountId, -amountPaisa],
        );
        if (db.schemaVersion >= 4)
          await db.customStatement(
            'INSERT INTO money_event_snapshots VALUES (?,?)',
            [event, account.read<String>('name')],
          );
        await db.customStatement(
          'INSERT INTO refund_payments VALUES (?,?,?,?,?)',
          [id, obligationId, event, amountPaisa, account.read<String>('name')],
        );
        fault?.call(WriteBoundary.money);
      },
    );
  }

  Future<String> sell({
    required String requestId,
    required String actor,
    required String date,
    required String customerId,
    required List<SaleItem> items,
    int paidPaisa = 0,
    String? accountId,
    bool confirmed = false,
    int? cashTenderPaisa,
    int actualChangePaisa = 0,
    String? shiftId,
  }) {
    // Freeze the cart before the first await: effects must match the payload
    // even if a caller edits its draft while submission is in flight.
    final lines = List<SaleItem>.unmodifiable(items);
    bounded(paidPaisa, maxAmount);
    if (lines.isEmpty ||
        paidPaisa < 0 ||
        (paidPaisa == 0 &&
            (accountId != null ||
                cashTenderPaisa != null ||
                actualChangePaisa != 0 ||
                shiftId != null)))
      throw ArgumentError('Invalid sale/payment');
    return _post(
      requestId,
      actor,
      date,
      'sale',
      [
        customerId,
        lines.map((i) => i.payload).toList(),
        paidPaisa,
        accountId,
        confirmed,
        if (cashTenderPaisa != null ||
            shiftId != null ||
            actualChangePaisa != 0)
          [cashTenderPaisa, actualChangePaisa, shiftId],
      ],
      (id) async {
        final customer = (await rows(
          "SELECT name FROM parties WHERE id=? AND kind='customer'",
          [customerId],
        )).single.read<String>('name');
        final snapshots = <List<Object>>[];
        var total = 0, cogs = 0;
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          bounded(line.quantityBase, maxQuantity);
          bounded(line.ratePaisa, maxAmount);
          if (line.quantityBase <= 0 || line.ratePaisa < 0)
            throw ArgumentError('Invalid line');
          final product = (await rows('SELECT * FROM products WHERE id=?', [
            line.productId,
          ])).single;
          final base = product.read<String>('base_unit');
          final valid = switch (base) {
            'pc' => line.unit == 'pc',
            'g' => ['g', 'kg'].contains(line.unit),
            'ml' => ['ml', 'L'].contains(line.unit),
            _ => false,
          };
          if (!valid) throw ArgumentError('Unit does not match product');
          final scale = ['kg', 'L'].contains(line.unit) ? 1000 : 1;
          final amount = halfUp(
            BigInt.from(line.quantityBase) * BigInt.from(line.ratePaisa),
            BigInt.from(scale),
          );
          final stock = await _stock(line.productId);
          final cost = removalCost(stock.$1, stock.$2, line.quantityBase);
          if (amount < cost)
            throw StateError('Below-cost exception unavailable in this slice');
          total = bounded(total + amount, maxAmount);
          cogs = bounded(cogs + cost, maxAmount);
          snapshots.add([
            id,
            i,
            line.productId,
            product.read<String>('name'),
            line.quantityBase,
            line.unit,
            scale,
            line.ratePaisa,
            amount,
            cost,
          ]);
          await _move(id, line.productId, 'sale:$i', -line.quantityBase, -cost);
        }
        if (paidPaisa > total)
          throw StateError(
            'Excess tender/refund workflow unavailable in this slice',
          );
        await db.customStatement('INSERT INTO sales VALUES (?,?,?,?,?,?)', [
          id,
          customerId,
          customer,
          total,
          paidPaisa,
          cogs,
        ]);
        for (final snapshot in snapshots) {
          await db.customStatement(
            'INSERT INTO sale_lines VALUES (?,?,?,?,?,?,?,?,?,?)',
            snapshot,
          );
        }
        await _entry(id, customerId, 'charge', total);
        if (paidPaisa > 0) {
          if (accountId == null) throw StateError('Named account required');
          final account = (await rows(
            'SELECT * FROM money_accounts WHERE id=? AND receive_enabled=1',
            [accountId],
          )).single;
          final balance = (await rows(
            'SELECT balance_paisa FROM expected_money WHERE account_id=?',
            [accountId],
          )).single.read<int>('balance_paisa');
          bounded(balance + paidPaisa, maxAmount);
          final isCash = account.read<String>('kind') == 'cash';
          final event = isCash ? '$id:money' : '$id:payment';
          if (isCash) {
            if (cashTenderPaisa == null ||
                actualChangePaisa < 0 ||
                cashTenderPaisa - actualChangePaisa != paidPaisa)
              throw StateError('Actual cash tender/change required');
            bounded(cashTenderPaisa, maxAmount);
            await _money(
              id,
              'checkout_receipt',
              accountId,
              paidPaisa,
              shiftId: shiftId,
            );
            await db.customStatement(
              'INSERT INTO sale_cash_tenders VALUES (?,?,?,?)',
              [id, cashTenderPaisa, actualChangePaisa, paidPaisa],
            );
          } else {
            if (!confirmed ||
                cashTenderPaisa != null ||
                actualChangePaisa != 0 ||
                shiftId != null)
              throw StateError('Confirmed electronic payment required');
            await db.customStatement(
              'INSERT INTO money_events (id,document_id,role,account_id,amount_paisa) VALUES (?,?,?,?,?)',
              [event, id, 'checkout_receipt', accountId, paidPaisa],
            );
            if (db.schemaVersion >= 4)
              await db.customStatement(
                'INSERT INTO money_event_snapshots VALUES (?,?)',
                [event, account.read<String>('name')],
              );
          }
          await db.customStatement(
            'INSERT INTO sale_payments VALUES (?,?,?,?)',
            [id, event, account.read<String>('name'), 1],
          );
          fault?.call(WriteBoundary.money);
          await _entry(id, customerId, 'receipt', -paidPaisa);
        }
      },
    );
  }
}
