import 'package:drift/drift.dart';
import 'authentication.dart';
import 'catalogue.dart';

class StockPosition {
  final String bucket;
  final int quantityBase, valuePaisa;
  const StockPosition(this.bucket, this.quantityBase, this.valuePaisa);
}

class StockMovement {
  final String id, documentId, date, enteredAt, actor, role, bucket;
  final int quantityBase, valuePaisa;
  const StockMovement(
    this.id,
    this.documentId,
    this.date,
    this.enteredAt,
    this.actor,
    this.role,
    this.bucket,
    this.quantityBase,
    this.valuePaisa,
  );
}

class StockReview {
  final CatalogueItem product;
  final List<StockPosition> positions;
  final List<StockMovement> movements;
  final String? nextId;
  final bool hasMovements;
  final String asOf;
  StockReview(
    this.product,
    List<StockPosition> positions,
    List<StockMovement> movements,
    this.nextId,
    this.hasMovements,
    this.asOf,
  ) : positions = List.unmodifiable(positions),
      movements = List.unmodifiable(movements);
}

/// Sensitive inventory review for the existing Manager/Admin stock workflow.
/// No posting permission, cost inference, cache repair or opening is granted.
class StockReviews {
  final Authentication auth;
  StockReviews(this.auth);

  Future<StockReview> read(
    String session,
    String productId, {
    String? afterId,
    int limit = 50,
  }) async {
    if (limit < 1 || limit > 100) throw ArgumentError('Unsupported page size');
    return auth.db.transaction(() async {
      final actor = await auth.current(session);
      if (!['admin', 'manager'].contains(actor.role)) {
        throw AuthenticationFailure();
      }
      Future<List<QueryRow>> rows(
        String sql, [
        List<Variable> variables = const [],
      ]) => auth.db.customSelect(sql, variables: variables).get();
      final product = (await rows('SELECT * FROM products WHERE id=?', [
        Variable<String>(productId),
      ])).single;
      if ((await rows('SELECT * FROM stock_reconciliation WHERE product_id=?', [
        Variable<String>(productId),
      ])).isNotEmpty) {
        throw StateError('Stock reconciliation required');
      }
      final balances = await rows(
        'SELECT * FROM stock_balances WHERE product_id=? ORDER BY bucket',
        [Variable<String>(productId)],
      );
      final positions = [
        for (final bucket in ['saleable', 'quarantine'])
          StockPosition(
            bucket,
            balances
                    .where((r) => r.read<String>('bucket') == bucket)
                    .firstOrNull
                    ?.read<int>('quantity_base') ??
                0,
            balances
                    .where((r) => r.read<String>('bucket') == bucket)
                    .firstOrNull
                    ?.read<int>('value_paisa') ??
                0,
          ),
      ];
      final hasMovements = (await rows(
        'SELECT id FROM stock_movements WHERE product_id=? LIMIT 1',
        [Variable<String>(productId)],
      )).isNotEmpty;
      final cursor = afterId == null
          ? null
          : (await rows(
              'SELECT d.effective_at,d.entered_at,m.id FROM stock_movements m JOIN documents d ON d.id=m.document_id WHERE m.product_id=? AND m.id=?',
              [Variable<String>(productId), Variable<String>(afterId)],
            )).single;
      final history = await rows(
        'SELECT m.*,d.effective_at,d.entered_at,d.actor_id FROM stock_movements m JOIN documents d ON d.id=m.document_id '
        'WHERE m.product_id=? ${cursor == null ? '' : 'AND (d.effective_at,d.entered_at,m.id) < (?,?,?)'} '
        'ORDER BY d.effective_at DESC,d.entered_at DESC,m.id DESC LIMIT ?',
        [
          Variable<String>(productId),
          if (cursor != null) ...[
            Variable<String>(cursor.read<String>('effective_at')),
            Variable<String>(cursor.read<String>('entered_at')),
            Variable<String>(afterId!),
          ],
          Variable<int>(limit + 1),
        ],
      );
      final movements = [
        for (final row in history.take(limit))
          StockMovement(
            row.read<String>('id'),
            row.read<String>('document_id'),
            row.read<String>('effective_at'),
            row.read<String>('entered_at'),
            row.read<String>('actor_id'),
            row.read<String>('role'),
            row.read<String>('bucket'),
            row.read<int>('quantity_base'),
            row.read<int>('value_paisa'),
          ),
      ];
      return StockReview(
        CatalogueItem(
          productId,
          product.read<String>('name'),
          product.read<String>('base_unit'),
        ),
        positions,
        movements,
        history.length > limit ? movements.last.id : null,
        hasMovements,
        DateTime.now().toUtc().toIso8601String(),
      );
    });
  }
}
