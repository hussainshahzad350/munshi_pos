import 'dart:convert';
import 'purchase_source_command.dart';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'authentication.dart';

class SupplierItem {
  final String id, name;
  final int signedPaisa;
  const SupplierItem(this.id, this.name, this.signedPaisa);
  int get amountPaisa => signedPaisa.abs();
  bool get isAdvance => signedPaisa < 0;
}

class SupplierPage {
  final List<SupplierItem> items;
  final String? nextId;
  SupplierPage(List<SupplierItem> items, this.nextId)
    : items = List.unmodifiable(items);
}

class SupplierEntry {
  final String id, documentId, date, enteredAt, actor, role;
  final int amountPaisa;
  const SupplierEntry(
    this.id,
    this.documentId,
    this.date,
    this.enteredAt,
    this.actor,
    this.role,
    this.amountPaisa,
  );
}

class SupplierPurchase {
  final String id,
      supplierId,
      productId,
      productName,
      baseUnit,
      date,
      enteredAt;
  final int orderedBase, acceptedBase, totalCostPaisa, acceptedCostPaisa;
  final PurchaseSourceCommand? snapshot;
  const SupplierPurchase(
    this.id,
    this.supplierId,
    this.productId,
    this.productName,
    this.baseUnit,
    this.date,
    this.enteredAt,
    this.orderedBase,
    this.acceptedBase,
    this.totalCostPaisa,
    this.acceptedCostPaisa, {
    this.snapshot,
  });
  int get notAcceptedBase => orderedBase - acceptedBase;
}

class SupplierReceipt {
  final String id, date, enteredAt, actor;
  final int quantityBase, costPaisa;
  const SupplierReceipt(
    this.id,
    this.date,
    this.enteredAt,
    this.actor,
    this.quantityBase,
    this.costPaisa,
  );
}

class SupplierReview {
  final SupplierItem supplier;
  final List<SupplierEntry> entries;
  final List<SupplierPurchase> purchases;
  final String? entryAfterId, sourceAfterId, nextEntryId, nextSourceId;
  final String checkedAt;
  SupplierReview(
    this.supplier,
    List<SupplierEntry> entries,
    List<SupplierPurchase> purchases,
    this.entryAfterId,
    this.sourceAfterId,
    this.nextEntryId,
    this.nextSourceId,
    this.checkedAt,
  ) : entries = List.unmodifiable(entries),
      purchases = List.unmodifiable(purchases);
}

class SupplierPurchaseReview {
  final SupplierItem supplier;
  final SupplierPurchase purchase;
  final List<SupplierReceipt> receipts;
  final String? nextId;
  final String checkedAt;
  SupplierPurchaseReview(
    this.supplier,
    this.purchase,
    List<SupplierReceipt> receipts,
    this.nextId,
    this.checkedAt,
  ) : receipts = List.unmodifiable(receipts);
}

/// Read-only ordinary supplier sources. No creation/opening/payment permission.
class Suppliers {
  final Authentication auth;
  Suppliers(this.auth);
  Future<List<QueryRow>> _rows(String sql, [List<Object?> args = const []]) =>
      auth.db
          .customSelect(
            sql,
            variables: [
              for (final v in args)
                if (v is int)
                  Variable<int>(v)
                else
                  Variable<String>(v as String?),
            ],
          )
          .get();
  Future<void> _actor(String session) async {
    final actor = await auth.current(session);
    if (!['admin', 'manager'].contains(actor.role))
      throw AuthenticationFailure();
  }

  void _limit(int limit) {
    if (limit < 1 || limit > 100) throw ArgumentError('Unsupported page size');
  }

  SupplierItem _item(QueryRow r) => SupplierItem(
    r.read<String>('id'),
    r.read<String>('name'),
    bounded(r.read<int>('balance_paisa'), maxAmount),
  );
  Future<SupplierItem> _supplier(String id) async => _item(
    (await _rows(
      "SELECT p.id,p.name,b.balance_paisa FROM parties p JOIN party_balances b ON b.party_id=p.id WHERE p.id=? AND p.kind='supplier'",
      [id],
    )).single,
  );
  Future<void> _integrity(String supplierId) async {
    // The implemented ordinary source roles are openings, acceptance charges and
    // on-account payments. Unknown future adjustments need their own mapper.
    final invalid = await _rows(
      """
      SELECT e.id FROM party_entries e JOIN documents d ON d.id=e.document_id
      WHERE e.party_id=? AND (
        NOT EXISTS(SELECT 1 FROM requests r WHERE r.id=d.request_id AND r.result_id=d.id)
        OR (SELECT count(*) FROM audit_events a WHERE a.document_id=d.id AND a.actor_id=d.actor_id)<>1
        OR e.role NOT IN ('opening','charge','receipt')
        OR (e.role='opening' AND d.kind<>'supplier_opening')
        OR (e.role='charge' AND NOT EXISTS(SELECT 1 FROM accepted_receipts r JOIN purchase_sources p ON p.document_id=r.source_id WHERE r.document_id=e.document_id AND p.supplier_id=e.party_id AND r.cost_paisa=e.amount_paisa))
        OR (e.role='receipt' AND NOT EXISTS(SELECT 1 FROM money_operations o WHERE o.document_id=e.document_id AND o.kind='supplier_payment' AND o.party_id=e.party_id AND -o.amount_paisa=e.amount_paisa))) LIMIT 1
      """,
      [supplierId],
    );
    final receipt = await _rows(
      """
      SELECT r.document_id FROM accepted_receipts r JOIN purchase_sources p ON p.document_id=r.source_id JOIN documents d ON d.id=r.document_id
      WHERE p.supplier_id=? AND (
        EXISTS(SELECT 1 FROM receipt_reconciliation x WHERE x.document_id=r.document_id)
        OR NOT EXISTS(SELECT 1 FROM party_entries e WHERE e.document_id=r.document_id AND e.party_id=p.supplier_id AND e.role='charge' AND e.amount_paisa=r.cost_paisa)
        OR NOT EXISTS(SELECT 1 FROM requests x WHERE x.id=d.request_id AND x.result_id=d.id)
        OR (SELECT count(*) FROM audit_events a WHERE a.document_id=d.id AND a.actor_id=d.actor_id)<>1) LIMIT 1
      """,
      [supplierId],
    );
    final payment = await _rows(
      "SELECT o.document_id FROM money_operations o JOIN operation_reconciliation x ON x.document_id=o.document_id WHERE o.kind='supplier_payment' AND o.party_id=? LIMIT 1",
      [supplierId],
    );
    final source = await _rows(
      "SELECT p.document_id FROM purchase_sources p JOIN documents d ON d.id=p.document_id WHERE p.supplier_id=? AND (NOT EXISTS(SELECT 1 FROM requests r WHERE r.id=d.request_id AND r.result_id=d.id) OR (SELECT count(*) FROM audit_events a WHERE a.document_id=d.id AND a.actor_id=d.actor_id)<>1) LIMIT 1",
      [supplierId],
    );
    if (invalid.isNotEmpty ||
        receipt.isNotEmpty ||
        payment.isNotEmpty ||
        source.isNotEmpty)
      throw StateError('Supplier source reconciliation required');
  }

  Future<SupplierPage> list(
    String session, {
    String search = '',
    String? afterId,
    int limit = 50,
  }) async {
    _limit(limit);
    if (search.length > 160) throw ArgumentError('Unsupported search');
    return auth.db.transaction(() async {
      await _actor(session);
      final rows = await _rows(
        "SELECT p.id,p.name,b.balance_paisa FROM parties p JOIN party_balances b ON b.party_id=p.id WHERE p.kind='supplier' AND (? IS NULL OR p.id>?) AND (instr(lower(p.name),lower(?))>0 OR instr(p.id,?)>0) ORDER BY p.id LIMIT ?",
        [afterId, afterId, search.trim(), search.trim(), limit + 1],
      );
      final items = [for (final row in rows.take(limit)) _item(row)];
      for (final item in items) {
        await _integrity(item.id);
      }
      return SupplierPage(items, rows.length > limit ? items.last.id : null);
    });
  }

  SupplierPurchase _purchase(QueryRow row) {
    final payload = jsonDecode(row.read<String>('canonical_payload')) as List;
    final snapshot = payload.length == 8
        ? PurchaseSourceCommand.read(payload.last as Map<String, dynamic>)
        : null;
    return SupplierPurchase(
      row.read<String>('document_id'),
      row.read<String>('supplier_id'),
      row.read<String>('product_id'),
      snapshot?.productName ?? row.read<String>('name'),
      snapshot?.baseUnit ?? row.read<String>('base_unit'),
      row.read<String>('effective_at'),
      row.read<String>('entered_at'),
      row.read<int>('quantity_base'),
      row.read<int>('accepted_base'),
      row.read<int>('total_cost_paisa'),
      row.read<int>('accepted_cost'),
      snapshot: snapshot,
    );
  }

  String get _purchaseSelect =>
      "SELECT p.*,i.name,i.base_unit,d.effective_at,d.entered_at,q.canonical_payload,coalesce((SELECT sum(r.quantity_base) FROM accepted_receipts r WHERE r.source_id=p.document_id),0) accepted_base,coalesce((SELECT sum(r.cost_paisa) FROM accepted_receipts r WHERE r.source_id=p.document_id),0) accepted_cost FROM purchase_sources p JOIN products i ON i.id=p.product_id JOIN documents d ON d.id=p.document_id JOIN requests q ON q.result_id=p.document_id";
  Future<SupplierReview> review(
    String session,
    String supplierId, {
    String? entryAfterId,
    String? sourceAfterId,
    int limit = 50,
  }) async {
    _limit(limit);
    return auth.db.transaction(() async {
      await _actor(session);
      final supplier = await _supplier(supplierId);
      await _integrity(supplierId);
      final entryCursor = entryAfterId == null
          ? null
          : (await _rows(
              'SELECT d.effective_at,d.entered_at,e.id FROM party_entries e JOIN documents d ON d.id=e.document_id WHERE e.party_id=? AND e.id=?',
              [supplierId, entryAfterId],
            )).single;
      final sourceCursor = sourceAfterId == null
          ? null
          : (await _rows(
              'SELECT d.effective_at,d.entered_at,p.document_id FROM purchase_sources p JOIN documents d ON d.id=p.document_id WHERE p.supplier_id=? AND p.document_id=?',
              [supplierId, sourceAfterId],
            )).single;
      final erows = await _rows(
        "SELECT e.*,d.effective_at,d.entered_at,d.actor_id FROM party_entries e JOIN documents d ON d.id=e.document_id WHERE e.party_id=? ${entryCursor == null ? '' : 'AND (d.effective_at,d.entered_at,e.id)<(?,?,?)'} ORDER BY d.effective_at DESC,d.entered_at DESC,e.id DESC LIMIT ?",
        [
          supplierId,
          if (entryCursor != null) ...[
            entryCursor.read<String>('effective_at'),
            entryCursor.read<String>('entered_at'),
            entryAfterId,
          ],
          limit + 1,
        ],
      );
      final prows = await _rows(
        "$_purchaseSelect WHERE p.supplier_id=? ${sourceCursor == null ? '' : 'AND (d.effective_at,d.entered_at,p.document_id)<(?,?,?)'} ORDER BY d.effective_at DESC,d.entered_at DESC,p.document_id DESC LIMIT ?",
        [
          supplierId,
          if (sourceCursor != null) ...[
            sourceCursor.read<String>('effective_at'),
            sourceCursor.read<String>('entered_at'),
            sourceAfterId,
          ],
          limit + 1,
        ],
      );
      final entries = [
        for (final r in erows.take(limit))
          SupplierEntry(
            r.read<String>('id'),
            r.read<String>('document_id'),
            r.read<String>('effective_at'),
            r.read<String>('entered_at'),
            r.read<String>('actor_id'),
            r.read<String>('role'),
            r.read<int>('amount_paisa'),
          ),
      ];
      final purchases = [for (final r in prows.take(limit)) _purchase(r)];
      return SupplierReview(
        supplier,
        entries,
        purchases,
        entryAfterId,
        sourceAfterId,
        erows.length > limit ? entries.last.id : null,
        prows.length > limit ? purchases.last.id : null,
        DateTime.now().toUtc().toIso8601String(),
      );
    });
  }

  Future<SupplierPurchaseReview> purchase(
    String session,
    String supplierId,
    String sourceId, {
    String? afterId,
    int limit = 50,
  }) async {
    _limit(limit);
    return auth.db.transaction(() async {
      await _actor(session);
      final supplier = await _supplier(supplierId);
      await _integrity(supplierId);
      final source = _purchase(
        (await _rows(
          '$_purchaseSelect WHERE p.supplier_id=? AND p.document_id=?',
          [supplierId, sourceId],
        )).single,
      );
      final cursor = afterId == null
          ? null
          : (await _rows(
              'SELECT d.effective_at,d.entered_at,r.document_id FROM accepted_receipts r JOIN documents d ON d.id=r.document_id WHERE r.source_id=? AND r.document_id=?',
              [sourceId, afterId],
            )).single;
      final rows = await _rows(
        "SELECT r.*,d.effective_at,d.entered_at,d.actor_id FROM accepted_receipts r JOIN documents d ON d.id=r.document_id WHERE r.source_id=? ${cursor == null ? '' : 'AND (d.effective_at,d.entered_at,r.document_id)<(?,?,?)'} ORDER BY d.effective_at DESC,d.entered_at DESC,r.document_id DESC LIMIT ?",
        [
          sourceId,
          if (cursor != null) ...[
            cursor.read<String>('effective_at'),
            cursor.read<String>('entered_at'),
            afterId,
          ],
          limit + 1,
        ],
      );
      final receipts = [
        for (final r in rows.take(limit))
          SupplierReceipt(
            r.read<String>('document_id'),
            r.read<String>('effective_at'),
            r.read<String>('entered_at'),
            r.read<String>('actor_id'),
            r.read<int>('quantity_base'),
            r.read<int>('cost_paisa'),
          ),
      ];
      return SupplierPurchaseReview(
        supplier,
        source,
        receipts,
        rows.length > limit ? receipts.last.id : null,
        DateTime.now().toUtc().toIso8601String(),
      );
    });
  }
}
