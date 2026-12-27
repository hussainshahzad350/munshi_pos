import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

/// Product searchable for POS checkout with saved price, barcodes, and live stock.
class SellableProduct {
  final String id;
  final String name;
  final String baseUnit;
  final List<String> barcodes;
  final int? savedRatePaisa;
  final String? savedUnit;
  final int availableBase;
  final int stockValuePaisa;
  final String? defaultExpiryYearMonth;

  const SellableProduct({
    required this.id,
    required this.name,
    required this.baseUnit,
    this.barcodes = const [],
    this.savedRatePaisa,
    this.savedUnit,
    required this.availableBase,
    required this.stockValuePaisa,
    this.defaultExpiryYearMonth,
  });

  String get defaultSellUnit => savedUnit ?? baseUnit;
}

/// Customer selectable for cash or udhaar checkout.
class SalesCustomerOption {
  final String id;
  final String name;
  final int duesPaisa;

  const SalesCustomerOption({
    required this.id,
    required this.name,
    required this.duesPaisa,
  });
}

/// Receive-enabled money account selectable for checkout payment.
class SalesAccountOption {
  final String id;
  final String name;
  final String kind;
  final int balancePaisa;
  final String? openShiftId;

  const SalesAccountOption({
    required this.id,
    required this.name,
    required this.kind,
    required this.balancePaisa,
    this.openShiftId,
  });
}

/// Single line inside the POS cart.
class SaleCartLine {
  final String productId;
  final String productName;
  final String baseUnit;
  final int quantityBase;
  final String unit;
  final int ratePaisa;
  final String? expiryYearMonth;

  const SaleCartLine({
    required this.productId,
    required this.productName,
    required this.baseUnit,
    required this.quantityBase,
    required this.unit,
    required this.ratePaisa,
    this.expiryYearMonth,
  });

  int get basePerUnit => (unit == 'kg' || unit == 'L') ? 1000 : 1;

  int get amountPaisa => halfUp(
    BigInt.from(quantityBase) * BigInt.from(ratePaisa),
    BigInt.from(basePerUnit),
  );

  SaleItem toSaleItem() => SaleItem(productId, quantityBase, unit, ratePaisa);

  SaleCartLine copyWith({
    int? quantityBase,
    String? unit,
    int? ratePaisa,
    String? expiryYearMonth,
    bool clearExpiry = false,
  }) => SaleCartLine(
    productId: productId,
    productName: productName,
    baseUnit: baseUnit,
    quantityBase: quantityBase ?? this.quantityBase,
    unit: unit ?? this.unit,
    ratePaisa: ratePaisa ?? this.ratePaisa,
    expiryYearMonth: clearExpiry
        ? null
        : (expiryYearMonth ?? this.expiryYearMonth),
  );
}

/// Frozen checkout submission request.
class SaleCheckoutRequest {
  final String requestId;
  final String date;
  final String customerId;
  final List<SaleCartLine> lines;
  final int paidPaisa;
  final String? accountId;
  final bool electronicConfirmed;
  final int? cashTenderPaisa;
  final int actualChangePaisa;
  final String? expiryAuditNote;

  const SaleCheckoutRequest({
    required this.requestId,
    required this.date,
    required this.customerId,
    required this.lines,
    required this.paidPaisa,
    this.accountId,
    this.electronicConfirmed = false,
    this.cashTenderPaisa,
    this.actualChangePaisa = 0,
    this.expiryAuditNote,
  });

  int get totalPaisa =>
      lines.fold<int>(0, (sum, line) => bounded(sum + line.amountPaisa, maxAmount));
}

/// Committed checkout outcome.
class SaleCheckoutResult {
  final String documentId;
  final int totalPaisa;
  final int paidPaisa;
  final int udhaarAddedPaisa;
  final int changePaisa;
  final int customerDuesAfterPaisa;
  final bool expiryAuditRecorded;

  const SaleCheckoutResult({
    required this.documentId,
    required this.totalPaisa,
    required this.paidPaisa,
    required this.udhaarAddedPaisa,
    required this.changePaisa,
    required this.customerDuesAfterPaisa,
    required this.expiryAuditRecorded,
  });
}

/// Summary row for posted sales history (S14).
class RecentSaleSummary {
  final String documentId;
  final String date;
  final String customerName;
  final int totalPaisa;
  final int paidPaisa;

  const RecentSaleSummary({
    required this.documentId,
    required this.date,
    required this.customerName,
    required this.totalPaisa,
    required this.paidPaisa,
  });
}

/// Feature-scoped repository boundary for Sales/POS checkout (S10–S14).
abstract interface class SalesRepository {
  Future<List<SellableProduct>> loadCatalog({
    required String actorId,
    String search = '',
  });

  Future<SellableProduct?> lookupBarcode({
    required String actorId,
    required String barcode,
  });

  Future<List<SalesCustomerOption>> loadCustomers({required String actorId});

  Future<List<SalesAccountOption>> loadReceivingAccounts({
    required String actorId,
  });

  Future<List<RecentSaleSummary>> loadRecentSales({required String actorId});

  Future<SaleCheckoutResult> checkout(
    SaleCheckoutRequest request, {
    required String actorId,
  });
}

/// SQLite-backed Sales/POS adapter over [ApplicationDatabase] and
/// [PositiveStockWriter.sell] without growing [SqliteAccessRepository].
class SqliteSalesRepository implements SalesRepository {
  final ApplicationDatabase owner;

  SqliteSalesRepository(this.owner);

  Future<void> _verifyActor(MunshiDatabase db, String actorId) async {
    if (actorId.trim().isEmpty) throw AuthenticationFailure();
    final total = (await db
            .customSelect('SELECT count(*) n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) return;
    final rows = await db
        .customSelect(
          'SELECT active FROM auth_users WHERE id=?',
          variables: [Variable<String>(actorId)],
        )
        .get();
    if (rows.length != 1 || rows.single.read<int>('active') != 1) {
      throw AuthenticationFailure();
    }
  }

  Future<List<SellableProduct>> _queryProducts(
    MunshiDatabase db, {
    String? search,
    String? exactBarcode,
  }) async {
    final where = <String>[];
    final vars = <Variable<Object>>[];
    if (exactBarcode != null) {
      where.add(
        'EXISTS(SELECT 1 FROM product_barcodes b WHERE b.product_id=p.id AND b.barcode=?)',
      );
      vars.add(Variable<String>(exactBarcode));
    } else if (search != null && search.trim().isNotEmpty) {
      final needle = search.trim();
      where.add(
        '(instr(lower(p.name), lower(?)) > 0 OR instr(lower(p.id), lower(?)) > 0 '
        'OR EXISTS(SELECT 1 FROM product_barcodes b WHERE b.product_id=p.id AND b.barcode=?))',
      );
      vars.add(Variable<String>(needle));
      vars.add(Variable<String>(needle));
      vars.add(Variable<String>(needle));
    }
    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db
        .customSelect(
          'SELECT p.id, p.name, p.base_unit, '
          'cp.rate_paisa AS saved_rate_paisa, cp.unit AS saved_unit, '
          'coalesce(sb.quantity_base, 0) AS available_base, '
          'coalesce(sb.value_paisa, 0) AS stock_value_paisa '
          'FROM products p '
          'LEFT JOIN current_product_prices cp ON cp.product_id=p.id '
          "LEFT JOIN stock_balances sb ON sb.product_id=p.id AND sb.bucket='saleable' "
          '$whereSql '
          'ORDER BY p.name, p.id LIMIT 50',
          variables: vars,
        )
        .get();

    final products = <SellableProduct>[];
    for (final r in rows) {
      final id = r.read<String>('id');
      final barcodeRows = await db
          .customSelect(
            'SELECT barcode FROM product_barcodes WHERE product_id=? ORDER BY barcode',
            variables: [Variable<String>(id)],
          )
          .get();
      products.add(
        SellableProduct(
          id: id,
          name: r.read<String>('name'),
          baseUnit: r.read<String>('base_unit'),
          barcodes: [for (final b in barcodeRows) b.read<String>('barcode')],
          savedRatePaisa: r.readNullable<int>('saved_rate_paisa'),
          savedUnit: r.readNullable<String>('saved_unit'),
          availableBase: r.read<int>('available_base'),
          stockValuePaisa: r.read<int>('stock_value_paisa'),
        ),
      );
    }
    return products;
  }

  @override
  Future<List<SellableProduct>> loadCatalog({
    required String actorId,
    String search = '',
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    return _queryProducts(db, search: search);
  });

  @override
  Future<SellableProduct?> lookupBarcode({
    required String actorId,
    required String barcode,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) return null;
    final found = await _queryProducts(db, exactBarcode: trimmed);
    return found.isEmpty ? null : found.first;
  });

  @override
  Future<List<SalesCustomerOption>> loadCustomers({required String actorId}) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);
        final rows = await db
            .customSelect(
              "SELECT p.id, p.name, coalesce(b.balance_paisa, 0) AS balance_paisa "
              "FROM parties p "
              "LEFT JOIN party_balances b ON b.party_id=p.id "
              "WHERE p.kind='customer' "
              "ORDER BY p.name, p.id",
            )
            .get();
        return [
          for (final r in rows)
            SalesCustomerOption(
              id: r.read<String>('id'),
              name: r.read<String>('name'),
              duesPaisa: r.read<int>('balance_paisa'),
            ),
        ];
      });

  @override
  Future<List<SalesAccountOption>> loadReceivingAccounts({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          'SELECT m.id, m.name, m.kind, '
          'coalesce(e.balance_paisa, 0) AS balance_paisa, '
          '(SELECT s.document_id FROM shifts s WHERE s.cash_account_id=m.id '
          'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id) LIMIT 1) AS open_shift_id '
          'FROM money_accounts m '
          'LEFT JOIN expected_money e ON e.account_id=m.id '
          'WHERE m.receive_enabled=1 '
          'ORDER BY m.kind, m.name, m.id',
        )
        .get();
    return [
      for (final r in rows)
        SalesAccountOption(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: r.read<String>('kind'),
          balancePaisa: r.read<int>('balance_paisa'),
          openShiftId: r.readNullable<String>('open_shift_id'),
        ),
    ];
  });

  @override
  Future<List<RecentSaleSummary>> loadRecentSales({required String actorId}) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);
        final rows = await db
            .customSelect(
              'SELECT s.document_id, d.effective_at, s.customer_name, s.total_paisa, s.paid_paisa '
              'FROM sales s '
              'JOIN documents d ON d.id=s.document_id '
              'ORDER BY d.effective_at DESC, d.entered_at DESC, s.document_id DESC '
              'LIMIT 15',
            )
            .get();
        return [
          for (final r in rows)
            RecentSaleSummary(
              documentId: r.read<String>('document_id'),
              date: r.read<String>('effective_at'),
              customerName: r.read<String>('customer_name'),
              totalPaisa: r.read<int>('total_paisa'),
              paidPaisa: r.read<int>('paid_paisa'),
            ),
        ];
      });

  @override
  Future<SaleCheckoutResult> checkout(
    SaleCheckoutRequest request, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);

      String? shiftId;
      int? cashTender;
      var actualChange = 0;
      var confirmed = false;

      if (request.paidPaisa > 0) {
        if (request.accountId == null || request.accountId!.isEmpty) {
          throw ArgumentError('Named receive-enabled account required');
        }
        final acct = await db
            .customSelect(
              'SELECT kind FROM money_accounts WHERE id=? AND receive_enabled=1',
              variables: [Variable<String>(request.accountId!)],
            )
            .getSingle();
        if (acct.read<String>('kind') == 'cash') {
          final shifts = await db
              .customSelect(
                'SELECT s.document_id FROM shifts s WHERE s.cash_account_id=? '
                'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
                variables: [Variable<String>(request.accountId!)],
              )
              .get();
          if (shifts.length == 1) {
            shiftId = shifts.single.read<String>('document_id');
          }
          cashTender = request.cashTenderPaisa ?? request.paidPaisa;
          actualChange = request.actualChangePaisa;
        } else {
          confirmed = request.electronicConfirmed;
        }
      }

      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'sale') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });

      final saleDocId = await writer.sell(
        requestId: request.requestId,
        actor: actorId,
        date: request.date,
        customerId: request.customerId,
        items: [for (final line in request.lines) line.toSaleItem()],
        paidPaisa: request.paidPaisa,
        accountId: request.paidPaisa > 0 ? request.accountId : null,
        confirmed: confirmed,
        cashTenderPaisa: cashTender,
        actualChangePaisa: actualChange,
        shiftId: shiftId,
      );

      // E-04 Owner Mode automatic audit note when checking out near-expiry/expired items.
      var expiryAuditRecorded = false;
      final note = request.expiryAuditNote?.trim() ?? '';
      if (note.isNotEmpty) {
        final auditId = '$saleDocId:e04_expiry';
        final existing = await db
            .customSelect(
              'SELECT id FROM audit_events WHERE id=?',
              variables: [Variable<String>(auditId)],
            )
            .get();
        if (existing.isEmpty) {
          await db.customStatement(
            'INSERT INTO audit_events VALUES (?,?,?,?,?)',
            [auditId, saleDocId, actorId, 'expiry_owner_override', note],
          );
        }
        expiryAuditRecorded = true;
      }

      final duesRow = await db
          .customSelect(
            'SELECT balance_paisa FROM party_balances WHERE party_id=?',
            variables: [Variable<String>(request.customerId)],
          )
          .getSingleOrNull();
      final duesAfter = duesRow?.read<int>('balance_paisa') ?? 0;

      return SaleCheckoutResult(
        documentId: saleDocId,
        totalPaisa: request.totalPaisa,
        paidPaisa: request.paidPaisa,
        udhaarAddedPaisa: request.totalPaisa - request.paidPaisa,
        changePaisa: actualChange,
        customerDuesAfterPaisa: duesAfter,
        expiryAuditRecorded: expiryAuditRecorded,
      );
    }),
  );
}
