import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/settlement.dart';
import 'authentication.dart';
import 'database.dart';

/// Immutable record of an authorized E-02 negative-stock oversell deficit.
class StockDeficitRecord {
  final String id;
  final String productId;
  final String? saleDocumentId;
  final String actorId;
  final String effectiveDate;
  final int deficitQuantityBase;
  final int provisionalValuePaisa;
  final int settledQuantityBase;
  final String costSource;
  final String evidenceNote;

  const StockDeficitRecord({
    required this.id,
    required this.productId,
    required this.saleDocumentId,
    required this.actorId,
    required this.effectiveDate,
    required this.deficitQuantityBase,
    required this.provisionalValuePaisa,
    required this.settledQuantityBase,
    required this.costSource,
    required this.evidenceNote,
  });

  int get remainingQuantityBase => deficitQuantityBase - settledQuantityBase;
}

/// Immutable dated settlement fragment matching an open deficit to arriving stock.
class DeficitSettlementEntry {
  final String id;
  final String deficitId;
  final String receiptDocumentId;
  final String settlementDocumentId;
  final int matchedQuantityBase;
  final int provisionalCostPaisa;
  final int actualCostPaisa;
  final int settlementAdjustmentPaisa;

  const DeficitSettlementEntry({
    required this.id,
    required this.deficitId,
    required this.receiptDocumentId,
    required this.settlementDocumentId,
    required this.matchedQuantityBase,
    required this.provisionalCostPaisa,
    required this.actualCostPaisa,
    required this.settlementAdjustmentPaisa,
  });
}

/// Summary of automatic E-02 FIFO reconciliation performed when positive stock arrives.
class DeficitReconciliationOutcome {
  final List<DeficitSettlementEntry> settlements;
  final int totalMatchedQuantityBase;
  final int totalActualCostMatchedPaisa;
  final int totalSettlementAdjustmentPaisa;
  final int remainingSurplusQuantityBase;
  final int remainingSurplusValuePaisa;

  DeficitReconciliationOutcome({
    required List<DeficitSettlementEntry> settlements,
    required this.totalMatchedQuantityBase,
    required this.totalActualCostMatchedPaisa,
    required this.totalSettlementAdjustmentPaisa,
    required this.remainingSurplusQuantityBase,
    required this.remainingSurplusValuePaisa,
  }) : settlements = List.unmodifiable(settlements);
}

/// Implements approved policy **E-02 (Negative-Stock Provisional Cost)**:
///
/// 1. When overselling beyond available positive stock, last-known cost supplies
///    provisional COGS (`cost_source = 'last_known'`).
/// 2. If no known cost exists for the product, overselling is **blocked** until
///    a Manager/Owner supplies an explicit evidenced provisional cost
///    (`cost_source = 'manager_evidenced'`).
/// 3. Prior sales remain immutable. When positive stock arrives later (e.g., via
///    [AcceptedReceiving.postReceipt]), oldest open deficits settle automatically
///    in FIFO order using [settleDeficit], recording separate dated cost
///    adjustments (`actual - provisional`) and draining the settled units from
///    `stock_balances` so only unconsumed surplus units remain in inventory.
class NegativeStockService {
  final MunshiDatabase db;

  NegativeStockService(this.db);

  static const _schemaStatements = <String>[
    '''
    CREATE TABLE IF NOT EXISTS stock_deficits (
     id TEXT PRIMARY KEY,
     request_id TEXT NOT NULL UNIQUE,
     product_id TEXT NOT NULL REFERENCES products(id),
     sale_document_id TEXT REFERENCES documents(id),
     actor_id TEXT NOT NULL,
     effective_date TEXT NOT NULL,
     entered_at TEXT NOT NULL,
     deficit_quantity_base INTEGER NOT NULL CHECK(deficit_quantity_base BETWEEN 1 AND 1000000000),
     provisional_value_paisa INTEGER NOT NULL CHECK(provisional_value_paisa BETWEEN 0 AND 1000000000000),
     cost_source TEXT NOT NULL CHECK(cost_source IN ('last_known','manager_evidenced')),
     evidence_note TEXT NOT NULL,
     CHECK(cost_source <> 'manager_evidenced' OR length(trim(evidence_note)) > 0)
    ) STRICT
    ''',
    'CREATE INDEX IF NOT EXISTS stock_deficits_fifo ON stock_deficits(product_id, effective_date, entered_at, id)',
    '''
    CREATE TABLE IF NOT EXISTS stock_deficit_settlements (
     id TEXT PRIMARY KEY,
     request_id TEXT NOT NULL UNIQUE,
     deficit_id TEXT NOT NULL REFERENCES stock_deficits(id),
     receipt_document_id TEXT NOT NULL REFERENCES documents(id),
     settlement_document_id TEXT NOT NULL REFERENCES documents(id),
     product_id TEXT NOT NULL REFERENCES products(id),
     actor_id TEXT NOT NULL,
     effective_date TEXT NOT NULL,
     entered_at TEXT NOT NULL,
     matched_quantity_base INTEGER NOT NULL CHECK(matched_quantity_base BETWEEN 1 AND 1000000000),
     provisional_cost_paisa INTEGER NOT NULL CHECK(provisional_cost_paisa BETWEEN 0 AND 1000000000000),
     actual_cost_paisa INTEGER NOT NULL CHECK(actual_cost_paisa BETWEEN 0 AND 1000000000000),
     settlement_adjustment_paisa INTEGER NOT NULL CHECK(abs(settlement_adjustment_paisa) <= 1000000000000),
     CHECK(settlement_adjustment_paisa = actual_cost_paisa - provisional_cost_paisa),
     UNIQUE(deficit_id, receipt_document_id)
    ) STRICT
    ''',
    'CREATE INDEX IF NOT EXISTS stock_deficit_settlements_by_deficit ON stock_deficit_settlements(deficit_id)',
    'CREATE INDEX IF NOT EXISTS stock_deficit_settlements_by_receipt ON stock_deficit_settlements(receipt_document_id)',
    '''
    CREATE TRIGGER IF NOT EXISTS stock_deficit_settlement_qty_guard
     BEFORE INSERT ON stock_deficit_settlements
     WHEN NEW.matched_quantity_base + coalesce((SELECT sum(matched_quantity_base) FROM stock_deficit_settlements WHERE deficit_id=NEW.deficit_id), 0)
     > (SELECT deficit_quantity_base FROM stock_deficits WHERE id=NEW.deficit_id)
     BEGIN SELECT RAISE(ABORT, 'Settlement exceeds deficit quantity'); END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS stock_deficit_settlement_product_guard
     BEFORE INSERT ON stock_deficit_settlements
     WHEN NEW.product_id <> (SELECT product_id FROM stock_deficits WHERE id=NEW.deficit_id)
     BEGIN SELECT RAISE(ABORT, 'Settlement product does not match deficit product'); END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS stock_deficits_no_update
     BEFORE UPDATE ON stock_deficits
     BEGIN SELECT RAISE(ABORT, 'Stock deficit immutable'); END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS stock_deficits_no_delete
     BEFORE DELETE ON stock_deficits
     BEGIN SELECT RAISE(ABORT, 'Stock deficit immutable'); END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS stock_deficit_settlements_no_update
     BEFORE UPDATE ON stock_deficit_settlements
     BEGIN SELECT RAISE(ABORT, 'Stock deficit settlement immutable'); END
    ''',
    '''
    CREATE TRIGGER IF NOT EXISTS stock_deficit_settlements_no_delete
     BEFORE DELETE ON stock_deficit_settlements
     BEGIN SELECT RAISE(ABORT, 'Stock deficit settlement immutable'); END
    ''',
    '''
    CREATE VIEW IF NOT EXISTS open_stock_deficits AS
     SELECT
      d.id,
      d.product_id,
      d.effective_date,
      d.entered_at,
      d.deficit_quantity_base,
      d.provisional_value_paisa,
      coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) AS settled_quantity_base,
      d.deficit_quantity_base - coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) AS remaining_quantity_base
     FROM stock_deficits d
     WHERE d.deficit_quantity_base > coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0)
    ''',
    '''
    CREATE VIEW IF NOT EXISTS negative_stock_reconciliation AS
     SELECT d.id AS deficit_id
     FROM stock_deficits d
     WHERE coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) > d.deficit_quantity_base
     UNION
     SELECT s.deficit_id
     FROM stock_deficit_settlements s
     WHERE s.settlement_adjustment_paisa <> (s.actual_cost_paisa - s.provisional_cost_paisa)
     UNION
     SELECT s.deficit_id
     FROM stock_deficit_settlements s
     JOIN stock_deficits d ON d.id = s.deficit_id
     WHERE s.product_id <> d.product_id
    ''',
    'DROP VIEW IF EXISTS recorded_earnings',
    '''
    CREATE VIEW recorded_earnings AS
     SELECT
      (SELECT coalesce(sum(total_paisa),0) FROM sales)-(SELECT coalesce(sum(credit_paisa),0) FROM sale_returns) AS net_sales_paisa,
      (SELECT coalesce(sum(cogs_paisa),0) FROM sales)-(SELECT coalesce(sum(cogs_paisa),0) FROM sale_returns) AS net_cogs_paisa,
      (SELECT coalesce(sum(cost_paisa),0) FROM stock_losses) AS stock_loss_paisa,
      (SELECT coalesce(sum(amount_paisa),0) FROM paid_expenses) AS paid_expense_paisa,
      (SELECT coalesce(sum(difference_paisa),0) FROM shift_closes) AS cash_variance_paisa,
      (SELECT coalesce(sum(amount_paisa),0) FROM customer_waivers) AS waiver_loss_paisa,
      (SELECT coalesce(sum(settlement_adjustment_paisa),0) FROM stock_deficit_settlements) AS deficit_settlement_adjustment_paisa
    ''',
  ];

  Future<List<QueryRow>> _rows(String sql, [List<Object?> args = const []]) =>
      db
          .customSelect(
            sql,
            variables: [
              for (final arg in args)
                if (arg is int)
                  Variable<int>(arg)
                else
                  Variable<String>(arg as String?),
            ],
          )
          .get();

  /// Idempotently applies the additive `013_negative_stock.sql` schema objects.
  Future<void> ensureSchema() async {
    for (final stmt in _schemaStatements) {
      await db.customStatement(stmt);
    }
  }

  /// Returns `true` if the `stock_deficits` table has been initialized on [db].
  Future<bool> hasSchema() async {
    final rows = await _rows(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='stock_deficits'",
    );
    return rows.isNotEmpty;
  }

  Future<void> _verifyActor(String actorId) async {
    if (actorId.trim().isEmpty) throw AuthenticationFailure();
    if (db.schemaVersion < 8) return;
    final total = (await _rows(
      'SELECT count(*) n FROM auth_users',
    )).single.read<int>('n');
    if (total == 0) return;
    final found = await _rows(
      'SELECT role, active FROM auth_users WHERE id=?',
      [actorId],
    );
    if (found.length != 1) throw AuthenticationFailure();
    final role = found.single.read<String>('role');
    final active = found.single.read<int>('active') == 1;
    if (!active || (role != 'admin' && role != 'manager')) {
      throw AuthenticationFailure();
    }
  }

  void _validateDate(String date) {
    final parsed = DateTime.tryParse(date);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != date) {
      throw ArgumentError('Valid YYYY-MM-DD date required');
    }
  }

  /// Resolves the last-known positive-stock cost ratio `(quantityBase, valuePaisa)`
  /// for [productId]: live positive `stock_balances` first, then most recent
  /// positive incoming movement (`accepted` or `opening`). Returns `null` when
  /// no cost history exists (per E-02: must block until Manager evidences cost).
  Future<({int quantityBase, int valuePaisa})?> resolveLastKnownCost(
    String productId,
  ) async {
    final balRows = await _rows(
      "SELECT quantity_base, value_paisa FROM stock_balances WHERE product_id=? AND bucket='saleable' AND quantity_base > 0",
      [productId],
    );
    if (balRows.length == 1) {
      return (
        quantityBase: balRows.single.read<int>('quantity_base'),
        valuePaisa: balRows.single.read<int>('value_paisa'),
      );
    }
    final histRows = await _rows(
      "SELECT m.quantity_base, m.value_paisa "
      "FROM stock_movements m "
      "JOIN documents d ON d.id=m.document_id "
      "WHERE m.product_id=? AND m.bucket='saleable' "
      "AND m.role IN ('accepted', 'opening') AND m.quantity_base > 0 "
      "ORDER BY d.effective_at DESC, d.entered_at DESC, m.id DESC LIMIT 1",
      [productId],
    );
    if (histRows.length == 1) {
      return (
        quantityBase: histRows.single.read<int>('quantity_base'),
        valuePaisa: histRows.single.read<int>('value_paisa'),
      );
    }
    return null;
  }

  /// Records an immutable E-02 negative-stock oversell deficit with provisional
  /// COGS. Blocks if no last-known cost exists and no explicit Manager-evidenced
  /// provisional value is supplied.
  Future<StockDeficitRecord> recordOversellDeficit({
    required String requestId,
    required String actorId,
    required String date,
    required String productId,
    required int deficitQuantityBase,
    String? saleDocumentId,
    int? managerEvidencedProvisionalValuePaisa,
    String evidenceNote = '',
  }) => db.transaction(() async {
    await ensureSchema();
    await _verifyActor(actorId);
    _validateDate(date);
    if (requestId.trim().isEmpty) {
      throw ArgumentError('Request ID is required');
    }
    bounded(deficitQuantityBase, maxQuantity);
    if (deficitQuantityBase <= 0) {
      throw ArgumentError('Positive deficit quantity required');
    }

    // Idempotent replay check.
    final prior = await _rows(
      'SELECT * FROM stock_deficits WHERE request_id=?',
      [requestId],
    );
    if (prior.isNotEmpty) {
      final row = prior.single;
      if (row.read<String>('product_id') != productId ||
          row.read<int>('deficit_quantity_base') != deficitQuantityBase ||
          row.read<String>('actor_id') != actorId ||
          row.read<String>('effective_date') != date) {
        throw StateError('Deficit request payload conflict');
      }
      final settled = (await _rows(
        'SELECT coalesce(sum(matched_quantity_base),0) q FROM stock_deficit_settlements WHERE deficit_id=?',
        [row.read<String>('id')],
      )).single.read<int>('q');
      return StockDeficitRecord(
        id: row.read<String>('id'),
        productId: productId,
        saleDocumentId: row.readNullable<String>('sale_document_id'),
        actorId: actorId,
        effectiveDate: date,
        deficitQuantityBase: deficitQuantityBase,
        provisionalValuePaisa: row.read<int>('provisional_value_paisa'),
        settledQuantityBase: settled,
        costSource: row.read<String>('cost_source'),
        evidenceNote: row.read<String>('evidence_note'),
      );
    }

    // Verify product exists.
    final prodRows = await _rows('SELECT id FROM products WHERE id=?', [
      productId,
    ]);
    if (prodRows.length != 1) {
      throw StateError('Product not found');
    }

    final lastKnown = await resolveLastKnownCost(productId);
    final int provisionalValue;
    final String costSource;
    final String note;

    if (lastKnown != null) {
      provisionalValue = halfUp(
        BigInt.from(lastKnown.valuePaisa) * BigInt.from(deficitQuantityBase),
        BigInt.from(lastKnown.quantityBase),
      );
      costSource = 'last_known';
      note = evidenceNote.trim().isEmpty
          ? 'Last-known cost (${lastKnown.valuePaisa} paisa / ${lastKnown.quantityBase} base)'
          : evidenceNote.trim();
    } else if (managerEvidencedProvisionalValuePaisa != null) {
      bounded(managerEvidencedProvisionalValuePaisa, maxAmount);
      if (managerEvidencedProvisionalValuePaisa < 0) {
        throw ArgumentError('Nonnegative provisional cost required');
      }
      if (evidenceNote.trim().isEmpty) {
        throw ArgumentError(
          'Evidence note is required for Manager-evidenced provisional cost',
        );
      }
      provisionalValue = managerEvidencedProvisionalValuePaisa;
      costSource = 'manager_evidenced';
      note = evidenceNote.trim();
    } else {
      throw StateError(
        'No known cost for product $productId; block oversell until Manager enters evidenced provisional cost',
      );
    }

    final id = 'deficit:$requestId';
    final enteredAt = DateTime.now().toUtc().toIso8601String();
    await db.customStatement(
      'INSERT INTO stock_deficits VALUES (?,?,?,?,?,?,?,?,?,?,?)',
      [
        id,
        requestId,
        productId,
        saleDocumentId,
        actorId,
        date,
        enteredAt,
        deficitQuantityBase,
        provisionalValue,
        costSource,
        note,
      ],
    );

    return StockDeficitRecord(
      id: id,
      productId: productId,
      saleDocumentId: saleDocumentId,
      actorId: actorId,
      effectiveDate: date,
      deficitQuantityBase: deficitQuantityBase,
      provisionalValuePaisa: provisionalValue,
      settledQuantityBase: 0,
      costSource: costSource,
      evidenceNote: note,
    );
  });

  /// Lists currently open (unsettled or partially settled) deficits for
  /// [productId] in strict FIFO order.
  Future<List<StockDeficitRecord>> listOpenDeficits(String productId) async {
    if (!await hasSchema()) return const [];
    final rows = await _rows(
      'SELECT d.*, '
      'coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) AS settled_q '
      'FROM stock_deficits d '
      'WHERE d.product_id=? '
      'AND d.deficit_quantity_base > coalesce((SELECT sum(s.matched_quantity_base) FROM stock_deficit_settlements s WHERE s.deficit_id=d.id), 0) '
      'ORDER BY d.effective_date ASC, d.entered_at ASC, d.id ASC',
      [productId],
    );
    return [
      for (final r in rows)
        StockDeficitRecord(
          id: r.read<String>('id'),
          productId: r.read<String>('product_id'),
          saleDocumentId: r.readNullable<String>('sale_document_id'),
          actorId: r.read<String>('actor_id'),
          effectiveDate: r.read<String>('effective_date'),
          deficitQuantityBase: r.read<int>('deficit_quantity_base'),
          provisionalValuePaisa: r.read<int>('provisional_value_paisa'),
          settledQuantityBase: r.read<int>('settled_q'),
          costSource: r.read<String>('cost_source'),
          evidenceNote: r.read<String>('evidence_note'),
        ),
    ];
  }

  /// Automatically reconciles oldest open deficits for [productId] in FIFO order
  /// against newly arrived positive stock ([receiptDocumentId], [receiptQuantityBase],
  /// [receiptCostPaisa]).
  ///
  /// Records immutable dated settlement rows in `stock_deficit_settlements`,
  /// drains the matched units and their exact actual cost share from
  /// `stock_movements` + `stock_balances` via a linked `correction` document
  /// stamped with [actorId], and verifies both `stock_reconciliation` and
  /// `negative_stock_reconciliation` remain clean.
  Future<DeficitReconciliationOutcome> reconcileReceiptArrival({
    required String requestId,
    required String actorId,
    required String date,
    required String receiptDocumentId,
    required String productId,
    required int receiptQuantityBase,
    required int receiptCostPaisa,
  }) => db.transaction(() async {
    if (!await hasSchema()) {
      return DeficitReconciliationOutcome(
        settlements: const [],
        totalMatchedQuantityBase: 0,
        totalActualCostMatchedPaisa: 0,
        totalSettlementAdjustmentPaisa: 0,
        remainingSurplusQuantityBase: receiptQuantityBase,
        remainingSurplusValuePaisa: receiptCostPaisa,
      );
    }
    await _verifyActor(actorId);
    _validateDate(date);
    bounded(receiptQuantityBase, maxQuantity);
    bounded(receiptCostPaisa, maxAmount);
    if (receiptQuantityBase <= 0 || receiptCostPaisa < 0) {
      throw ArgumentError('Positive receipt quantity and nonnegative cost required');
    }

    // Idempotent check: if this receipt already reconciled deficits, return saved outcome.
    final existing = await _rows(
      'SELECT * FROM stock_deficit_settlements WHERE receipt_document_id=? ORDER BY id ASC',
      [receiptDocumentId],
    );
    if (existing.isNotEmpty) {
      for (final r in existing) {
        if (r.read<String>('product_id') != productId ||
            r.read<String>('actor_id') != actorId ||
            r.read<String>('effective_date') != date) {
          throw StateError(
            'Conflicting replay for receipt $receiptDocumentId: settlement context does not match persisted rows.',
          );
        }
      }
      final entries = [
        for (final r in existing)
          DeficitSettlementEntry(
            id: r.read<String>('id'),
            deficitId: r.read<String>('deficit_id'),
            receiptDocumentId: r.read<String>('receipt_document_id'),
            settlementDocumentId: r.read<String>('settlement_document_id'),
            matchedQuantityBase: r.read<int>('matched_quantity_base'),
            provisionalCostPaisa: r.read<int>('provisional_cost_paisa'),
            actualCostPaisa: r.read<int>('actual_cost_paisa'),
            settlementAdjustmentPaisa: r.read<int>('settlement_adjustment_paisa'),
          ),
      ];
      final totalMatched = entries.fold<int>(
        0,
        (sum, e) => sum + e.matchedQuantityBase,
      );
      final totalActual = entries.fold<int>(
        0,
        (sum, e) => sum + e.actualCostPaisa,
      );
      if (receiptQuantityBase < totalMatched || receiptCostPaisa < totalActual) {
        throw StateError(
          'Conflicting replay for receipt $receiptDocumentId: receipt totals are below persisted settlements.',
        );
      }
      final totalAdj = entries.fold<int>(
        0,
        (sum, e) => sum + e.settlementAdjustmentPaisa,
      );
      return DeficitReconciliationOutcome(
        settlements: entries,
        totalMatchedQuantityBase: totalMatched,
        totalActualCostMatchedPaisa: totalActual,
        totalSettlementAdjustmentPaisa: totalAdj,
        remainingSurplusQuantityBase: receiptQuantityBase - totalMatched,
        remainingSurplusValuePaisa: receiptCostPaisa - totalActual,
      );
    }

    final openDeficits = await listOpenDeficits(productId);
    if (openDeficits.isEmpty) {
      return DeficitReconciliationOutcome(
        settlements: const [],
        totalMatchedQuantityBase: 0,
        totalActualCostMatchedPaisa: 0,
        totalSettlementAdjustmentPaisa: 0,
        remainingSurplusQuantityBase: receiptQuantityBase,
        remainingSurplusValuePaisa: receiptCostPaisa,
      );
    }

    var receiptMatched = 0;
    var totalActualMatched = 0;
    var totalAdjustment = 0;
    final entries = <DeficitSettlementEntry>[];
    final enteredAt = DateTime.now().toUtc().toIso8601String();
    final settlementDocId = 'deficit_settlement:$requestId';
    final settlementReqId = 'deficit-settlement:$requestId';

    // Compute all FIFO settlement fragments first via pos_core.settleDeficit.
    final planned =
        <
          ({
            StockDeficitRecord deficit,
            int matched,
            int actualCost,
            int provisionalCost,
            int adjustment,
          })
        >[];
    for (final deficit in openDeficits) {
      if (receiptMatched >= receiptQuantityBase) break;
      final step = settleDeficit(
        deficitQuantity: deficit.deficitQuantityBase,
        provisionalValue: deficit.provisionalValuePaisa,
        alreadyMatched: deficit.settledQuantityBase,
        receiptQuantity: receiptQuantityBase,
        receiptValue: receiptCostPaisa,
        receiptAlreadyMatched: receiptMatched,
      );
      final actualCost = cumulativeShare(
        receiptCostPaisa,
        receiptQuantityBase,
        receiptMatched,
        step.matchedQuantity,
      );
      final provisionalCost = cumulativeShare(
        deficit.provisionalValuePaisa,
        deficit.deficitQuantityBase,
        deficit.settledQuantityBase,
        step.matchedQuantity,
      );
      planned.add((
        deficit: deficit,
        matched: step.matchedQuantity,
        actualCost: actualCost,
        provisionalCost: provisionalCost,
        adjustment: step.settlementCost,
      ));
      receiptMatched += step.matchedQuantity;
      totalActualMatched += actualCost;
      totalAdjustment += step.settlementCost;
    }

    if (planned.isEmpty) {
      return DeficitReconciliationOutcome(
        settlements: const [],
        totalMatchedQuantityBase: 0,
        totalActualCostMatchedPaisa: 0,
        totalSettlementAdjustmentPaisa: 0,
        remainingSurplusQuantityBase: receiptQuantityBase,
        remainingSurplusValuePaisa: receiptCostPaisa,
      );
    }

    // Create one linked immutable correction document + audit + request for this receipt's settlements.
    final canonicalPayload = jsonEncode([
      'deficit_settlement',
      actorId,
      date,
      receiptDocumentId,
      productId,
      receiptMatched,
      totalActualMatched,
      totalAdjustment,
    ]);
    await db.customStatement(
      'INSERT INTO documents VALUES (?,?,?,?,?,?,?,?,?)',
      [
        settlementDocId,
        settlementReqId,
        'correction',
        actorId,
        date,
        enteredAt,
        'Asia/Karachi',
        'E-02 negative-stock deficit settlement for $receiptDocumentId',
        null,
      ],
    );

    // Drain settled deficit units and exact actual cost from positive stock_balances & stock_movements.
    final balRows = await _rows(
      "SELECT quantity_base, value_paisa FROM stock_balances WHERE product_id=? AND bucket='saleable'",
      [productId],
    );
    if (balRows.length != 1) {
      throw StateError('Saleable stock balance missing for deficit settlement');
    }
    final curQty = balRows.single.read<int>('quantity_base');
    final curVal = balRows.single.read<int>('value_paisa');
    final nextQty = curQty - receiptMatched;
    final nextVal = curVal - totalActualMatched;
    if (nextQty < 0 || nextVal < 0 || (nextQty == 0 && nextVal != 0)) {
      throw StateError('Inconsistent stock balance during deficit settlement');
    }

    for (var i = 0; i < planned.length; i++) {
      final p = planned[i];
      final settlementId = '$settlementDocId:$i';
      await db.customStatement(
        'INSERT INTO stock_deficit_settlements VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [
          settlementId,
          settlementReqId,
          p.deficit.id,
          receiptDocumentId,
          settlementDocId,
          productId,
          actorId,
          date,
          enteredAt,
          p.matched,
          p.provisionalCost,
          p.actualCost,
          p.adjustment,
        ],
      );
      await db.customStatement(
        'INSERT INTO stock_movements VALUES (?,?,?,?,?,?,?)',
        [
          '$settlementDocId:stock:$i',
          settlementDocId,
          productId,
          'saleable',
          'deficit_settlement:${p.deficit.id}',
          -p.matched,
          -p.actualCost,
        ],
      );
      entries.add(
        DeficitSettlementEntry(
          id: settlementId,
          deficitId: p.deficit.id,
          receiptDocumentId: receiptDocumentId,
          settlementDocumentId: settlementDocId,
          matchedQuantityBase: p.matched,
          provisionalCostPaisa: p.provisionalCost,
          actualCostPaisa: p.actualCost,
          settlementAdjustmentPaisa: p.adjustment,
        ),
      );
    }

    await db.customStatement(
      "UPDATE stock_balances SET quantity_base=?, value_paisa=? WHERE product_id=? AND bucket='saleable'",
      [nextQty, nextVal, productId],
    );
    await db.customStatement('INSERT INTO audit_events VALUES (?,?,?,?,?)', [
      settlementDocId,
      settlementDocId,
      actorId,
      'deficit_settlement',
      canonicalPayload,
    ]);
    await db.customStatement('INSERT INTO requests VALUES (?,?,?)', [
      settlementReqId,
      canonicalPayload,
      settlementDocId,
    ]);

    for (final view in const [
      'stock_reconciliation',
      'negative_stock_reconciliation',
    ]) {
      final bad = await _rows('SELECT * FROM $view');
      if (bad.isNotEmpty) {
        throw StateError('Reconciliation failed in $view');
      }
    }

    return DeficitReconciliationOutcome(
      settlements: entries,
      totalMatchedQuantityBase: receiptMatched,
      totalActualCostMatchedPaisa: totalActualMatched,
      totalSettlementAdjustmentPaisa: totalAdjustment,
      remainingSurplusQuantityBase: receiptQuantityBase - receiptMatched,
      remainingSurplusValuePaisa: receiptCostPaisa - totalActualMatched,
    );
  });
}
