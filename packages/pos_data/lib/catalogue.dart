import 'package:drift/drift.dart';
import 'authentication.dart';

/// Existing product identities only. Prices, costs and quantities are not
/// inferred from names, templates, or a missing stock cache.
class CatalogueItem {
  final String id, name, baseUnit;
  const CatalogueItem(this.id, this.name, this.baseUnit);
}

class CataloguePage {
  final List<CatalogueItem> items;
  final String? nextId;
  CataloguePage(List<CatalogueItem> items, this.nextId)
    : items = List.unmodifiable(items);
}

class Catalogue {
  final Authentication auth;
  Catalogue(this.auth);

  Future<CatalogueItem?> resolveBarcode(
    String session,
    String barcode,
  ) => auth.db.transaction(() async {
    await auth.current(session);
    if (auth.db.schemaVersion < 11)
      throw StateError('Catalogue schema required');
    final rows = await auth.db
        .customSelect(
          'SELECT p.id,p.name,p.base_unit FROM product_barcodes b JOIN products p ON p.id=b.product_id WHERE b.barcode=?',
          variables: [Variable<String>(barcode)],
        )
        .get();
    if (rows.isEmpty) return null;
    final row = rows.single;
    return CatalogueItem(
      row.read<String>('id'),
      row.read<String>('name'),
      row.read<String>('base_unit'),
    );
  });

  /// Stable identity pagination; literal search deliberately treats scanner-like
  /// %, _ and quotes as text. Authentication and rows share one DB transaction.
  Future<CataloguePage> read(
    String session, {
    String search = '',
    String? afterId,
    int limit = 50,
  }) async {
    if (limit < 1 || limit > 100 || search.length > 160) {
      throw ArgumentError('Unsupported catalogue query');
    }
    return auth.db.transaction(() async {
      await auth.current(session);
      final rows = await auth.db
          .customSelect(
            'SELECT id,name,base_unit FROM products '
            'WHERE (? IS NULL OR id > ?) '
            'AND (instr(lower(name),lower(?)) > 0 OR instr(id,?) > 0 '
            '${auth.db.schemaVersion >= 11 ? 'OR EXISTS(SELECT 1 FROM product_barcodes b WHERE b.product_id=products.id AND b.barcode=?)' : ''}) '
            'ORDER BY id LIMIT ?',
            variables: [
              Variable<String>(afterId),
              Variable<String>(afterId),
              Variable<String>(search.trim()),
              Variable<String>(search.trim()),
              if (auth.db.schemaVersion >= 11) Variable<String>(search),
              Variable<int>(limit + 1),
            ],
          )
          .get();
      final more = rows.length > limit;
      final items = [
        for (final row in rows.take(limit))
          CatalogueItem(
            row.read<String>('id'),
            row.read<String>('name'),
            row.read<String>('base_unit'),
          ),
      ];
      return CataloguePage(items, more ? items.last.id : null);
    });
  }
}
