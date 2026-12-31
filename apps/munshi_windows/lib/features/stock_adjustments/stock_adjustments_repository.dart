import 'package:drift/drift.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

class StockAdjustmentProduct {
  final String id;
  final String name;
  final String baseUnit;
  final int quantityBase;
  final int valuePaisa;

  const StockAdjustmentProduct({
    required this.id,
    required this.name,
    required this.baseUnit,
    required this.quantityBase,
    required this.valuePaisa,
  });
}

class StockAdjustmentSupplier {
  final String id;
  final String name;
  final int balancePaisa;

  const StockAdjustmentSupplier({
    required this.id,
    required this.name,
    required this.balancePaisa,
  });
}

class StockAdjustmentRecord {
  final String documentId;
  final String productName;
  final int quantityBase;
  final String baseUnit;
  final int costPaisa;
  final String reason;
  final String date;

  const StockAdjustmentRecord({
    required this.documentId,
    required this.productName,
    required this.quantityBase,
    required this.baseUnit,
    required this.costPaisa,
    required this.reason,
    required this.date,
  });
}

class StockAdjustmentsSnapshot {
  final List<StockAdjustmentProduct> products;
  final List<StockAdjustmentSupplier> suppliers;
  final List<StockAdjustmentRecord> recentRecords;

  const StockAdjustmentsSnapshot({
    required this.products,
    required this.suppliers,
    required this.recentRecords,
  });
}

/// Feature-scoped repository contract for physical stock-count adjustments
/// and supplier return/claim write-offs (T18).
abstract interface class StockAdjustmentsRepository {
  Future<StockAdjustmentsSnapshot> loadSnapshot({required String actorId});

  Future<String> postCountShortage({
    required String actorId,
    required String date,
    required String productId,
    required int countedQuantityBase,
    required String note,
  });

  Future<String> postSupplierClaim({
    required String actorId,
    required String date,
    required String supplierId,
    required String productId,
    required int quantityBase,
    required String reason,
    required String claimReference,
  });
}

class SqliteStockAdjustmentsRepository implements StockAdjustmentsRepository {
  final ApplicationDatabase owner;
  int _seq = 0;

  SqliteStockAdjustmentsRepository(this.owner);

  String _reqId(String prefix) =>
      '${prefix}_${DateTime.now().toUtc().microsecondsSinceEpoch}_${++_seq}';

  @override
  Future<StockAdjustmentsSnapshot> loadSnapshot({required String actorId}) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);
        final prodRows = await db
        .customSelect(
          'SELECT p.id, p.name, p.base_unit, '
          'coalesce(b.quantity_base, 0) AS qty, '
          'coalesce(b.value_paisa, 0) AS val '
          'FROM products p '
          "LEFT JOIN stock_balances b ON b.product_id = p.id AND b.bucket = 'saleable' "
          'ORDER BY p.name ASC, p.id ASC',
        )
        .get();
    final products = [
      for (final r in prodRows)
        StockAdjustmentProduct(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          baseUnit: r.read<String>('base_unit'),
          quantityBase: r.read<int>('qty'),
          valuePaisa: r.read<int>('val'),
        ),
    ];

    final supRows = await db
        .customSelect(
          'SELECT p.id, p.name, coalesce(pb.balance_paisa, 0) AS bal '
          'FROM parties p '
          'LEFT JOIN party_balances pb ON pb.party_id = p.id '
          "WHERE p.kind = 'supplier' "
          'ORDER BY p.name ASC, p.id ASC',
        )
        .get();
    final suppliers = [
      for (final r in supRows)
        StockAdjustmentSupplier(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          balancePaisa: r.read<int>('bal'),
        ),
    ];

    final lossRows = await db
        .customSelect(
          'SELECT l.document_id, coalesce(p.name, l.product_id) AS product_name, '
          'l.quantity_base, l.unit AS base_unit, l.cost_paisa, l.reason, d.effective_at '
          'FROM stock_losses l '
          'JOIN documents d ON d.id = l.document_id '
          'LEFT JOIN products p ON p.id = l.product_id '
          'ORDER BY d.effective_at DESC, d.entered_at DESC, l.document_id DESC '
          'LIMIT 25',
        )
        .get();
    final recent = [
      for (final r in lossRows)
        StockAdjustmentRecord(
          documentId: r.read<String>('document_id'),
          productName: r.read<String>('product_name'),
          quantityBase: r.read<int>('quantity_base'),
          baseUnit: r.read<String>('base_unit'),
          costPaisa: r.read<int>('cost_paisa'),
          reason: r.read<String>('reason'),
          date: r.read<String>('effective_at'),
        ),
    ];

    return StockAdjustmentsSnapshot(
      products: products,
      suppliers: suppliers,
      recentRecords: recent,
    );
  });

  Future<void> _verifyActor(MunshiDatabase db, String actorId) async {
    final trimmed = actorId.trim();
    if (trimmed.isEmpty) {
      throw AuthenticationFailure();
    }
    final total = (await db
            .customSelect('SELECT count(*) AS n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) {
      throw AuthenticationFailure();
    }
    final rows = await db
        .customSelect(
          'SELECT role, active FROM auth_users WHERE id = ?',
          variables: [Variable<String>(trimmed)],
        )
        .get();
    if (rows.length != 1) {
      throw AuthenticationFailure();
    }
    final row = rows.single;
    final role = row.read<String>('role');
    final active = row.read<int>('active') == 1;
    if (!active || (role != 'admin' && role != 'manager')) {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<String> postCountShortage({
    required String actorId,
    required String date,
    required String productId,
    required int countedQuantityBase,
    required String note,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      if (countedQuantityBase < 0) {
        throw ArgumentError('Counted quantity cannot be negative.');
      }
      final balRow = await db
          .customSelect(
            'SELECT coalesce(quantity_base, 0) AS qty FROM stock_balances '
            "WHERE product_id = ? AND bucket = 'saleable'",
            variables: [Variable<String>(productId)],
          )
          .getSingleOrNull();
      final recorded = balRow?.read<int>('qty') ?? 0;
      final shortage = recorded - countedQuantityBase;
      if (shortage <= 0) {
        throw ArgumentError(
          'Physical count ($countedQuantityBase) is not below recorded stock ($recorded). '
          'Only shortages can be written off here.',
        );
      }

      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'stock_loss') {
          throw StateError('Unauthorized stock adjustment');
        }
        await _verifyActor(db, who);
      });
      final docId = await writer.loseStock(
        requestId: _reqId('count_shortage'),
        actor: actorId,
        date: date,
        productId: productId,
        quantityBase: shortage,
        reason: 'missing',
      );

      final trimmedNote = note.trim();
      await db.customStatement(
        'INSERT INTO audit_events (id, document_id, actor_id, action, reason) '
        'VALUES (?, ?, ?, ?, ?)',
        [
          '$docId:count_note',
          docId,
          actorId,
          'physical_count_shortage',
          trimmedNote.isEmpty
              ? 'Counted $countedQuantityBase vs recorded $recorded'
              : 'Counted $countedQuantityBase vs recorded $recorded — $trimmedNote',
        ],
      );
      return docId;
    }),
  );

  @override
  Future<String> postSupplierClaim({
    required String actorId,
    required String date,
    required String supplierId,
    required String productId,
    required int quantityBase,
    required String reason,
    required String claimReference,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      if (!const ['expired', 'damaged', 'spoiled'].contains(reason)) {
        throw ArgumentError(
          'Select expired, damaged, or spoiled for supplier claim.',
        );
      }
      final supRows = await db
          .customSelect(
            "SELECT id FROM parties WHERE id = ? AND kind = 'supplier'",
            variables: [Variable<String>(supplierId)],
          )
          .get();
      if (supRows.isEmpty) {
        throw ArgumentError('Selected supplier does not exist.');
      }
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'stock_loss') {
          throw StateError('Unauthorized stock adjustment');
        }
        await _verifyActor(db, who);
      });
      final docId = await writer.loseStock(
        requestId: _reqId('supplier_claim'),
        actor: actorId,
        date: date,
        productId: productId,
        quantityBase: quantityBase,
        reason: reason,
      );

      final lossRow = await db
          .customSelect(
            'SELECT cost_paisa FROM stock_losses WHERE document_id = ?',
            variables: [Variable<String>(docId)],
          )
          .getSingle();
      final costPaisa = lossRow.read<int>('cost_paisa');
      if (costPaisa > 0) {
        await db.customStatement(
          'INSERT INTO party_entries (id, document_id, party_id, role, amount_paisa) '
          "VALUES (?, ?, ?, 'return', ?)",
          ['$docId:supplier_claim_credit', docId, supplierId, -costPaisa],
        );
      }

      final ref = claimReference.trim().isEmpty
          ? 'no-ref'
          : claimReference.trim();
      await db.customStatement(
        'INSERT INTO audit_events (id, document_id, actor_id, action, reason) '
        'VALUES (?, ?, ?, ?, ?)',
        [
          '$docId:supplier_claim',
          docId,
          actorId,
          'supplier_claim_recorded',
          'Supplier $supplierId claim ($reason) ref: $ref (credit: $costPaisa paisa)',
        ],
      );
      return docId;
    }),
  );
}
