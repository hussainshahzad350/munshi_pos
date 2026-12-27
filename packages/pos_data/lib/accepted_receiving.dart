import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'authentication.dart';
import 'database.dart';
import 'negative_stock.dart';
import 'positive_stock.dart';
import 'purchase_source_command.dart';

/// Saved purchase source that still has unaccepted residual quantity.
class OpenPurchaseSource {
  final String sourceId;
  final String supplierId;
  final String supplierName;
  final String productId;
  final String productName;
  final String baseUnit;
  final String displayUnit;
  final int orderedBase;
  final int acceptedBase;
  final int totalCostPaisa;
  final int acceptedCostPaisa;
  final String date;
  final String reference;

  const OpenPurchaseSource({
    required this.sourceId,
    required this.supplierId,
    required this.supplierName,
    required this.productId,
    required this.productName,
    required this.baseUnit,
    required this.displayUnit,
    required this.orderedBase,
    required this.acceptedBase,
    required this.totalCostPaisa,
    required this.acceptedCostPaisa,
    required this.date,
    required this.reference,
  });

  int get remainingBase => orderedBase - acceptedBase;
  int get remainingCostPaisa => totalCostPaisa - acceptedCostPaisa;
}

/// Frozen review snapshot for Slice 42 Protected Accepted Receiving.
///
/// Revalidated atomically inside the commit transaction before posting so stale
/// previews, concurrent partial receipts, unit changes, or supplier balance
/// changes are rejected.
///
/// Per locked decision E-03, optional third-party freight ([freightPaisa]) is
/// recorded separately in `paid_expenses` and NEVER allocated into inventory
/// cost or supplier payable.
class AcceptedReceiptReview {
  final String requestId;
  final String sourceId;
  final String supplierId;
  final String supplierName;
  final String productId;
  final String productName;
  final String baseUnit;
  final int orderedBase;
  final int previouslyAcceptedBase;
  final int acceptingBase;
  final int sourceTotalCostPaisa;
  final int expectedCostPaisa;
  final int supplierBalanceBeforePaisa;
  final String date;
  final String note;
  final int freightPaisa;
  final String? freightAccountId;
  final String freightDescription;

  AcceptedReceiptReview({
    required this.requestId,
    required this.sourceId,
    required this.supplierId,
    required this.supplierName,
    required this.productId,
    required this.productName,
    required this.baseUnit,
    required this.orderedBase,
    required this.previouslyAcceptedBase,
    required this.acceptingBase,
    required this.sourceTotalCostPaisa,
    required this.expectedCostPaisa,
    required this.supplierBalanceBeforePaisa,
    required this.date,
    this.note = '',
    this.freightPaisa = 0,
    this.freightAccountId,
    this.freightDescription = '',
  }) {
    if (requestId.trim().isEmpty || sourceId.trim().isEmpty) {
      throw ArgumentError('Request ID and source ID are required');
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        DateTime.tryParse(date)?.toIso8601String().substring(0, 10) != date) {
      throw ArgumentError('Valid YYYY-MM-DD receipt date required');
    }
    bounded(orderedBase, maxQuantity);
    bounded(previouslyAcceptedBase, maxQuantity);
    bounded(acceptingBase, maxQuantity);
    bounded(sourceTotalCostPaisa, maxAmount);
    bounded(expectedCostPaisa, maxAmount);
    bounded(supplierBalanceBeforePaisa, maxAmount);
    bounded(freightPaisa, maxAmount);
    if (orderedBase <= 0 ||
        previouslyAcceptedBase < 0 ||
        acceptingBase <= 0 ||
        previouslyAcceptedBase + acceptingBase > orderedBase) {
      throw ArgumentError('Accepted quantity exceeds remaining source quantity');
    }
    if (sourceTotalCostPaisa < 0 || expectedCostPaisa < 0) {
      throw ArgumentError('Nonnegative cost required');
    }
    if (freightPaisa < 0) {
      throw ArgumentError('Freight expense cannot be negative');
    }
    if (freightPaisa > 0 &&
        (freightAccountId == null || freightAccountId!.trim().isEmpty)) {
      throw ArgumentError('Money account is required for paid freight expense');
    }
  }

  int get remainingAfterBase =>
      orderedBase - previouslyAcceptedBase - acceptingBase;

  /// Supplier payable increases strictly by goods cost (never freight, per E-03).
  int get supplierBalanceAfterPaisa =>
      bounded(supplierBalanceBeforePaisa + expectedCostPaisa, maxAmount);
}

/// Committed result of an atomic accepted receipt (plus optional E-03 freight).
class AcceptedReceiptResult {
  final String receiptDocumentId;
  final String? freightExpenseDocumentId;
  final int acceptedBase;
  final int acceptedCostPaisa;
  final int supplierBalanceAfterPaisa;
  final int freightPaisa;

  const AcceptedReceiptResult({
    required this.receiptDocumentId,
    required this.freightExpenseDocumentId,
    required this.acceptedBase,
    required this.acceptedCostPaisa,
    required this.supplierBalanceAfterPaisa,
    required this.freightPaisa,
  });
}

/// Slice 42: Protected Accepted Receiving over saved purchase sources.
///
/// Revalidates actor authority, source identity, product base unit, residual
/// quantity, exact cumulative cost share, and supplier balance atomically inside
/// one SQLite transaction. Enforces locked decision E-03 by recording optional
/// third-party freight separately in `paid_expenses` with zero effect on
/// inventory valuation or supplier payable.
class AcceptedReceiving {
  final MunshiDatabase db;
  final FaultInjector? fault;

  AcceptedReceiving(this.db, {this.fault});

  Future<List<QueryRow>> _rows(String sql, [List<Object> args = const []]) => db
      .customSelect(
        sql,
        variables: [
          for (final arg in args)
            arg is int ? Variable<int>(arg) : Variable<String>(arg as String),
        ],
      )
      .get();

  /// Verifies that [actorId] is an active Admin or Manager when `auth_users`
  /// is populated (schema v8+), stamping the active Owner/Manager `user_id`.
  Future<void> _verifyActor(String actorId) async {
    if (actorId.trim().isEmpty) throw AuthenticationFailure();
    if (db.schemaVersion < 8) return;
    final totalUsers = (await _rows(
      'SELECT count(*) n FROM auth_users',
    )).single.read<int>('n');
    if (totalUsers == 0) return;
    final found = await _rows(
      "SELECT role, active FROM auth_users WHERE id=?",
      [actorId],
    );
    if (found.length != 1) throw AuthenticationFailure();
    final row = found.single;
    final role = row.read<String>('role');
    final active = row.read<int>('active') == 1;
    if (!active || (role != 'admin' && role != 'manager')) {
      throw AuthenticationFailure();
    }
  }

  /// Lists saved purchase sources with positive unaccepted residual quantity.
  Future<List<OpenPurchaseSource>> listOpenSources({
    required String actorId,
    String? supplierId,
  }) => db.transaction(() async {
    await _verifyActor(actorId);
    final whereSupplier = supplierId != null ? ' AND ps.supplier_id=?' : '';
    final args = <Object>[if (supplierId != null) supplierId];
    final found = await _rows('''
      SELECT
        ps.document_id,
        ps.supplier_id,
        s.name AS supplier_name,
        ps.product_id,
        p.name AS product_name,
        p.base_unit,
        ps.quantity_base,
        ps.total_cost_paisa,
        d.effective_at,
        r.canonical_payload,
        coalesce((SELECT sum(ar.quantity_base) FROM accepted_receipts ar WHERE ar.source_id=ps.document_id), 0) AS accepted_base,
        coalesce((SELECT sum(ar.cost_paisa) FROM accepted_receipts ar WHERE ar.source_id=ps.document_id), 0) AS accepted_cost_paisa
      FROM purchase_sources ps
      JOIN documents d ON d.id=ps.document_id
      JOIN parties s ON s.id=ps.supplier_id
      JOIN products p ON p.id=ps.product_id
      LEFT JOIN requests r ON r.result_id=ps.document_id
      WHERE ps.quantity_base > coalesce((SELECT sum(ar.quantity_base) FROM accepted_receipts ar WHERE ar.source_id=ps.document_id), 0)$whereSupplier
      ORDER BY d.effective_at DESC, d.entered_at DESC, ps.document_id DESC
      ''', args);

    return [
      for (final row in found) _mapOpenSource(row),
    ];
  });

  OpenPurchaseSource _mapOpenSource(QueryRow row) {
    var supplierName = row.read<String>('supplier_name');
    var productName = row.read<String>('product_name');
    final baseUnit = row.read<String>('base_unit');
    var displayUnit = baseUnit;
    var reference = '';
    final rawPayload = row.readNullable<String>('canonical_payload');
    if (rawPayload != null) {
      final decoded = jsonDecode(rawPayload);
      if (decoded is List && decoded.length == 8 && decoded.last is Map) {
        final snapshot = PurchaseSourceCommand.read(
          Map<String, dynamic>.from(decoded.last as Map),
        );
        supplierName = snapshot.supplierName;
        productName = snapshot.productName;
        displayUnit = snapshot.unit;
        reference = snapshot.reference;
      }
    }
    return OpenPurchaseSource(
      sourceId: row.read<String>('document_id'),
      supplierId: row.read<String>('supplier_id'),
      supplierName: supplierName,
      productId: row.read<String>('product_id'),
      productName: productName,
      baseUnit: baseUnit,
      displayUnit: displayUnit,
      orderedBase: row.read<int>('quantity_base'),
      acceptedBase: row.read<int>('accepted_base'),
      totalCostPaisa: row.read<int>('total_cost_paisa'),
      acceptedCostPaisa: row.read<int>('accepted_cost_paisa'),
      date: row.read<String>('effective_at'),
      reference: reference,
    );
  }

  /// Prepares a frozen [AcceptedReceiptReview] from live database state.
  Future<AcceptedReceiptReview> prepareReview({
    required String actorId,
    required String requestId,
    required String sourceId,
    required int acceptingBase,
    required String date,
    String note = '',
    int freightPaisa = 0,
    String? freightAccountId,
    String freightDescription = '',
  }) => db.transaction(() async {
    await _verifyActor(actorId);
    bounded(acceptingBase, maxQuantity);
    bounded(freightPaisa, maxAmount);
    if (acceptingBase <= 0) {
      throw ArgumentError('Positive accepted quantity required');
    }
    if (freightPaisa < 0) {
      throw ArgumentError('Freight expense cannot be negative');
    }
    final sourceRows = await _rows('''
      SELECT
        ps.document_id,
        ps.supplier_id,
        s.name AS supplier_name,
        ps.product_id,
        p.name AS product_name,
        p.base_unit,
        ps.quantity_base,
        ps.total_cost_paisa,
        d.effective_at,
        r.canonical_payload,
        coalesce((SELECT sum(ar.quantity_base) FROM accepted_receipts ar WHERE ar.source_id=ps.document_id), 0) AS accepted_base,
        coalesce((SELECT sum(ar.cost_paisa) FROM accepted_receipts ar WHERE ar.source_id=ps.document_id), 0) AS accepted_cost_paisa
      FROM purchase_sources ps
      JOIN documents d ON d.id=ps.document_id
      JOIN parties s ON s.id=ps.supplier_id
      JOIN products p ON p.id=ps.product_id
      LEFT JOIN requests r ON r.result_id=ps.document_id
      WHERE ps.document_id=?
      ''', [sourceId]);
    if (sourceRows.length != 1) {
      throw StateError('Purchase source not found');
    }
    final open = _mapOpenSource(sourceRows.single);
    if (acceptingBase > open.remainingBase) {
      throw StateError('Accepted quantity exceeds remaining source quantity');
    }
    if (freightPaisa > 0) {
      if (freightAccountId == null || freightAccountId.trim().isEmpty) {
        throw ArgumentError('Money account required for freight expense');
      }
      final accountRows = await _rows(
        'SELECT id FROM money_accounts WHERE id=?',
        [freightAccountId],
      );
      if (accountRows.length != 1) {
        throw StateError('Freight money account not found');
      }
    }
    final expectedCost = cumulativeShare(
      open.totalCostPaisa,
      open.orderedBase,
      open.acceptedBase,
      acceptingBase,
    );
    final balanceBefore = (await _rows(
      'SELECT balance_paisa FROM party_balances WHERE party_id=?',
      [open.supplierId],
    )).single.read<int>('balance_paisa');

    return AcceptedReceiptReview(
      requestId: requestId,
      sourceId: open.sourceId,
      supplierId: open.supplierId,
      supplierName: open.supplierName,
      productId: open.productId,
      productName: open.productName,
      baseUnit: open.baseUnit,
      orderedBase: open.orderedBase,
      previouslyAcceptedBase: open.acceptedBase,
      acceptingBase: acceptingBase,
      sourceTotalCostPaisa: open.totalCostPaisa,
      expectedCostPaisa: expectedCost,
      supplierBalanceBeforePaisa: balanceBefore,
      date: date,
      note: note.trim(),
      freightPaisa: freightPaisa,
      freightAccountId: freightPaisa > 0 ? freightAccountId : null,
      freightDescription: freightDescription.trim(),
    );
  });

  /// Atomically revalidates [review] against live database state and posts the
  /// accepted receipt (plus an optional separate E-03 `paid_expenses` entry for
  /// third-party freight) in one transaction.
  Future<AcceptedReceiptResult> postReceipt(
    AcceptedReceiptReview review, {
    required String actorId,
    String? shiftId,
  }) => db.transaction(() async {
    await _verifyActor(actorId);

    // Resolve effective shiftId for cash freight expenses (electronic accounts take null).
    String? effectiveShiftId = shiftId;
    if (review.freightPaisa > 0 && effectiveShiftId == null) {
      final acctRows = await _rows(
        'SELECT kind FROM money_accounts WHERE id=?',
        [review.freightAccountId!],
      );
      if (acctRows.length == 1 && acctRows.single.read<String>('kind') == 'cash') {
        final openShifts = await _rows(
          'SELECT s.document_id FROM shifts s WHERE s.cash_account_id=? AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
          [review.freightAccountId!],
        );
        if (openShifts.length == 1) {
          effectiveShiftId = openShifts.single.read<String>('document_id');
        }
      }
    }

    // Check for idempotent replay of an already-committed receipt request.
    final priorReceipt = await _rows(
      'SELECT canonical_payload, result_id FROM requests WHERE id=?',
      [review.requestId],
    );
    final expectedReceiptPayload = jsonEncode([
      'accepted_receipt',
      actorId,
      review.date,
      review.sourceId,
      review.acceptingBase,
    ]);
    final freightRequestId = '${review.requestId}:freight';
    final freightDescription = review.freightDescription.isEmpty
        ? 'Freight for ${review.sourceId}'
        : review.freightDescription;
    final expectedFreightPayload = review.freightPaisa > 0
        ? jsonEncode([
            'paid_expense',
            actorId,
            review.date,
            review.freightAccountId,
            review.freightPaisa,
            'Shop transport',
            freightDescription,
            effectiveShiftId,
          ])
        : null;

    if (priorReceipt.isNotEmpty) {
      if (priorReceipt.single.read<String>('canonical_payload') !=
          expectedReceiptPayload) {
        throw StateError('Receipt request payload conflict');
      }
      final receiptId = priorReceipt.single.read<String>('result_id');
      final recordedReceipt = (await _rows(
        'SELECT quantity_base, cost_paisa FROM accepted_receipts WHERE document_id=?',
        [receiptId],
      )).single;
      if (recordedReceipt.read<int>('quantity_base') != review.acceptingBase ||
          recordedReceipt.read<int>('cost_paisa') != review.expectedCostPaisa) {
        throw StateError('Recorded receipt does not match review');
      }
      String? freightId;
      final priorFreight = await _rows(
        'SELECT canonical_payload, result_id FROM requests WHERE id=?',
        [freightRequestId],
      );
      if (review.freightPaisa > 0) {
        if (priorFreight.length != 1 ||
            priorFreight.single.read<String>('canonical_payload') !=
                expectedFreightPayload) {
          throw StateError('Freight request payload conflict');
        }
        freightId = priorFreight.single.read<String>('result_id');
      } else if (priorFreight.isNotEmpty) {
        throw StateError('Freight request payload conflict');
      }
      final currentBalance = (await _rows(
        'SELECT balance_paisa FROM party_balances WHERE party_id=?',
        [review.supplierId],
      )).single.read<int>('balance_paisa');
      return AcceptedReceiptResult(
        receiptDocumentId: receiptId,
        freightExpenseDocumentId: freightId,
        acceptedBase: recordedReceipt.read<int>('quantity_base'),
        acceptedCostPaisa: recordedReceipt.read<int>('cost_paisa'),
        supplierBalanceAfterPaisa: currentBalance,
        freightPaisa: review.freightPaisa,
      );
    }

    // Live transaction-time revalidation of source, unit, residual qty, unit cost, and supplier payable.
    final sourceRows = await _rows(
      'SELECT supplier_id, product_id, quantity_base, total_cost_paisa FROM purchase_sources WHERE document_id=?',
      [review.sourceId],
    );
    if (sourceRows.length != 1) {
      throw StateError('Purchase source not found');
    }
    final source = sourceRows.single;
    if (source.read<String>('supplier_id') != review.supplierId ||
        source.read<String>('product_id') != review.productId ||
        source.read<int>('quantity_base') != review.orderedBase ||
        source.read<int>('total_cost_paisa') != review.sourceTotalCostPaisa) {
      throw StateError('Purchase source changed; review again');
    }
    final productRows = await _rows(
      'SELECT base_unit FROM products WHERE id=?',
      [review.productId],
    );
    if (productRows.length != 1 ||
        productRows.single.read<String>('base_unit') != review.baseUnit) {
      throw StateError('Product measurement changed; review again');
    }
    final liveAccepted = (await _rows(
      'SELECT coalesce(sum(quantity_base),0) q FROM accepted_receipts WHERE source_id=?',
      [review.sourceId],
    )).single.read<int>('q');
    if (liveAccepted != review.previouslyAcceptedBase) {
      throw StateError(
        'Purchase source residual quantity changed; review again',
      );
    }
    if (review.acceptingBase > review.orderedBase - liveAccepted) {
      throw StateError('Accepted quantity exceeds remaining source quantity');
    }
    final liveCost = cumulativeShare(
      review.sourceTotalCostPaisa,
      review.orderedBase,
      liveAccepted,
      review.acceptingBase,
    );
    if (liveCost != review.expectedCostPaisa) {
      throw StateError('Accepted unit cost changed; review again');
    }
    final liveBalance = (await _rows(
      'SELECT balance_paisa FROM party_balances WHERE party_id=?',
      [review.supplierId],
    )).single.read<int>('balance_paisa');
    if (liveBalance != review.supplierBalanceBeforePaisa) {
      throw StateError('Supplier balance changed; review again');
    }

    final writer = PositiveStockWriter(
      db,
      (who, action, _) async {
        if (who != actorId ||
            (action != 'accepted_receipt' && action != 'paid_expense')) {
          throw AuthenticationFailure();
        }
        await _verifyActor(who);
      },
      fault: fault,
    );

    final receiptId = await writer.accept(
      requestId: review.requestId,
      actor: actorId,
      date: review.date,
      sourceId: review.sourceId,
      quantityBase: review.acceptingBase,
    );

    // E-02: Automatically reconcile open negative-stock deficits in FIFO order
    // when positive stock arrives, inside the same commit transaction.
    await NegativeStockService(db).reconcileReceiptArrival(
      requestId: review.requestId,
      actorId: actorId,
      date: review.date,
      receiptDocumentId: receiptId,
      productId: review.productId,
      receiptQuantityBase: review.acceptingBase,
      receiptCostPaisa: liveCost,
    );

    // E-03: Third-party freight is recorded separately in paid_expenses and
    // never allocated into per-item inventory cost or supplier payable.
    String? freightId;
    if (review.freightPaisa > 0) {
      freightId = await writer.payExpense(
        requestId: freightRequestId,
        actor: actorId,
        date: review.date,
        accountId: review.freightAccountId!,
        amountPaisa: review.freightPaisa,
        category: 'Shop transport',
        description: freightDescription,
        shiftId: effectiveShiftId,
      );
    }

    // Verify canonical reconciliation views remain clean inside commit.
    for (final view in const [
      'receipt_reconciliation',
      'stock_reconciliation',
      'operation_reconciliation',
    ]) {
      final discrepancies = await _rows('SELECT * FROM $view');
      if (discrepancies.isNotEmpty) {
        throw StateError('Reconciliation failed in $view');
      }
    }

    final balanceAfter = (await _rows(
      'SELECT balance_paisa FROM party_balances WHERE party_id=?',
      [review.supplierId],
    )).single.read<int>('balance_paisa');

    return AcceptedReceiptResult(
      receiptDocumentId: receiptId,
      freightExpenseDocumentId: freightId,
      acceptedBase: review.acceptingBase,
      acceptedCostPaisa: liveCost,
      supplierBalanceAfterPaisa: balanceAfter,
      freightPaisa: review.freightPaisa,
    );
  });
}
