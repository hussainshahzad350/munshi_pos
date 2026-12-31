import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

/// Posted sale line that still has unreturned quantity available.
class ReturnableSaleLine {
  final String saleId;
  final String saleDate;
  final String customerId;
  final String customerName;
  final int lineNumber;
  final String productId;
  final String productName;
  final String baseUnit;
  final String unit;
  final int soldQuantityBase;
  final int returnedQuantityBase;
  final int amountPaisa;
  final int ratePaisa;

  const ReturnableSaleLine({
    required this.saleId,
    required this.saleDate,
    required this.customerId,
    required this.customerName,
    required this.lineNumber,
    required this.productId,
    required this.productName,
    required this.baseUnit,
    required this.unit,
    required this.soldQuantityBase,
    required this.returnedQuantityBase,
    required this.amountPaisa,
    required this.ratePaisa,
  });

  int get remainingQuantityBase => soldQuantityBase - returnedQuantityBase;

  String get selectionKey => '$saleId#$lineNumber';

  int creditForQuantity(int qtyBase) => cumulativeShare(
    amountPaisa,
    soldQuantityBase,
    returnedQuantityBase,
    qtyBase,
  );
}

/// Unsettled refund obligation created by a return or overpayment collection.
class OpenRefundObligation {
  final String obligationId;
  final String date;
  final String customerId;
  final String customerName;
  final int originalAmountPaisa;
  final int remainingPaisa;

  const OpenRefundObligation({
    required this.obligationId,
    required this.date,
    required this.customerId,
    required this.customerName,
    required this.originalAmountPaisa,
    required this.remainingPaisa,
  });
}

/// Bank or wallet account eligible to pay out a customer refund obligation.
class RefundAccountOption {
  final String id;
  final String name;
  final String kind;
  final int balancePaisa;

  const RefundAccountOption({
    required this.id,
    required this.name,
    required this.kind,
    required this.balancePaisa,
  });
}

/// In-stock product eligible as a replacement item in an equal exchange.
class ExchangeProductOption {
  final String id;
  final String name;
  final String baseUnit;
  final int? savedRatePaisa;
  final String? savedUnit;
  final int availableBase;

  const ExchangeProductOption({
    required this.id,
    required this.name,
    required this.baseUnit,
    this.savedRatePaisa,
    this.savedUnit,
    required this.availableBase,
  });

  String get defaultUnit => savedUnit ?? baseUnit;
}

class ReturnSubmission {
  final String requestId;
  final String date;
  final String saleId;
  final int lineNumber;
  final int quantityBase;
  final String bucket;
  final String reason;

  const ReturnSubmission({
    required this.requestId,
    required this.date,
    required this.saleId,
    required this.lineNumber,
    required this.quantityBase,
    required this.bucket,
    required this.reason,
  });
}

class ReturnResult {
  final String documentId;
  final int creditPaisa;
  final int appliedToDuesPaisa;
  final int refundCreatedPaisa;

  const ReturnResult({
    required this.documentId,
    required this.creditPaisa,
    required this.appliedToDuesPaisa,
    required this.refundCreatedPaisa,
  });
}

class EqualExchangeSubmission {
  final String requestId;
  final String date;
  final String saleId;
  final int lineNumber;
  final int returnQuantityBase;
  final String bucket;
  final String reason;
  final String replacementProductId;
  final int replacementQuantityBase;
  final String replacementUnit;
  final int replacementRatePaisa;

  const EqualExchangeSubmission({
    required this.requestId,
    required this.date,
    required this.saleId,
    required this.lineNumber,
    required this.returnQuantityBase,
    required this.bucket,
    required this.reason,
    required this.replacementProductId,
    required this.replacementQuantityBase,
    required this.replacementUnit,
    required this.replacementRatePaisa,
  });
}

class EqualExchangeResult {
  final String documentId;
  final String returnDocumentId;
  final String replacementDocumentId;

  const EqualExchangeResult({
    required this.documentId,
    required this.returnDocumentId,
    required this.replacementDocumentId,
  });
}

class RefundSettlementSubmission {
  final String requestId;
  final String date;
  final String obligationId;
  final int amountPaisa;
  final String accountId;
  final bool confirmed;

  const RefundSettlementSubmission({
    required this.requestId,
    required this.date,
    required this.obligationId,
    required this.amountPaisa,
    required this.accountId,
    required this.confirmed,
  });
}

class RefundSettlementResult {
  final String documentId;
  final int amountPaisa;
  final int remainingAfterPaisa;

  const RefundSettlementResult({
    required this.documentId,
    required this.amountPaisa,
    required this.remainingAfterPaisa,
  });
}

/// Feature-scoped repository boundary for Returns, Equal Exchanges, and Refunds (S15–S16).
abstract interface class ReturnsRepository {
  Future<List<ReturnableSaleLine>> loadReturnableLines({
    required String actorId,
  });

  Future<List<OpenRefundObligation>> loadOpenRefunds({required String actorId});

  Future<List<RefundAccountOption>> loadRefundAccounts({
    required String actorId,
  });

  Future<List<ExchangeProductOption>> loadExchangeProducts({
    required String actorId,
  });

  Future<ReturnResult> postReturn(
    ReturnSubmission submission, {
    required String actorId,
  });

  Future<EqualExchangeResult> postEqualExchange(
    EqualExchangeSubmission submission, {
    required String actorId,
  });

  Future<RefundSettlementResult> settleRefund(
    RefundSettlementSubmission submission, {
    required String actorId,
  });
}

/// SQLite adapter over [ApplicationDatabase] and [PositiveStockWriter] for
/// returns, equal exchanges, and customer refund payouts.
class SqliteReturnsRepository implements ReturnsRepository {
  final ApplicationDatabase owner;

  SqliteReturnsRepository(this.owner);

  Future<void> _verifyActor(MunshiDatabase db, String actorId) async {
    if (actorId.trim().isEmpty) throw AuthenticationFailure();
    final total = (await db
            .customSelect('SELECT count(*) n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) throw AuthenticationFailure();
    final rows = await db
        .customSelect(
          'SELECT role, active FROM auth_users WHERE id=?',
          variables: [Variable<String>(actorId)],
        )
        .get();
    if (rows.length != 1) throw AuthenticationFailure();
    final role = rows.single.read<String>('role');
    final active = rows.single.read<int>('active');
    if (active != 1 || (role != 'admin' && role != 'manager')) {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<List<ReturnableSaleLine>> loadReturnableLines({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          'SELECT l.document_id AS sale_id, d.effective_at AS sale_date, '
          's.customer_id, s.customer_name, l.line_number, l.product_id, '
          'l.product_name, p.base_unit, l.unit, l.quantity_base AS sold_qty, '
          'coalesce((SELECT sum(r.quantity_base) FROM sale_returns r '
          'WHERE r.sale_id=l.document_id AND r.line_number=l.line_number), 0) AS returned_qty, '
          'l.amount_paisa, l.rate_paisa '
          'FROM sale_lines l '
          'JOIN sales s ON s.document_id=l.document_id '
          'JOIN documents d ON d.id=s.document_id '
          'JOIN products p ON p.id=l.product_id '
          'WHERE l.quantity_base > coalesce((SELECT sum(r.quantity_base) FROM sale_returns r '
          'WHERE r.sale_id=l.document_id AND r.line_number=l.line_number), 0) '
          'ORDER BY d.effective_at DESC, d.entered_at DESC, l.document_id DESC, l.line_number ASC '
          'LIMIT 50',
        )
        .get();
    return [
      for (final r in rows)
        ReturnableSaleLine(
          saleId: r.read<String>('sale_id'),
          saleDate: r.read<String>('sale_date'),
          customerId: r.read<String>('customer_id'),
          customerName: r.read<String>('customer_name'),
          lineNumber: r.read<int>('line_number'),
          productId: r.read<String>('product_id'),
          productName: r.read<String>('product_name'),
          baseUnit: r.read<String>('base_unit'),
          unit: r.read<String>('unit'),
          soldQuantityBase: r.read<int>('sold_qty'),
          returnedQuantityBase: r.read<int>('returned_qty'),
          amountPaisa: r.read<int>('amount_paisa'),
          ratePaisa: r.read<int>('rate_paisa'),
        ),
    ];
  });

  @override
  Future<List<OpenRefundObligation>> loadOpenRefunds({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          'SELECT rb.document_id, d.effective_at, rb.customer_id, p.name AS customer_name, '
          'o.amount_paisa AS original_amount, rb.remaining_paisa '
          'FROM refund_balances rb '
          'JOIN refund_obligations o ON o.document_id=rb.document_id '
          'JOIN documents d ON d.id=rb.document_id '
          'JOIN parties p ON p.id=rb.customer_id '
          'WHERE rb.remaining_paisa > 0 '
          'ORDER BY d.effective_at DESC, d.entered_at DESC, rb.document_id DESC',
        )
        .get();
    return [
      for (final r in rows)
        OpenRefundObligation(
          obligationId: r.read<String>('document_id'),
          date: r.read<String>('effective_at'),
          customerId: r.read<String>('customer_id'),
          customerName: r.read<String>('customer_name'),
          originalAmountPaisa: r.read<int>('original_amount'),
          remainingPaisa: r.read<int>('remaining_paisa'),
        ),
    ];
  });

  @override
  Future<List<RefundAccountOption>> loadRefundAccounts({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          "SELECT m.id, m.name, m.kind, coalesce(e.balance_paisa, 0) AS balance_paisa "
          "FROM money_accounts m "
          "LEFT JOIN expected_money e ON e.account_id=m.id "
          "WHERE m.kind IN ('bank', 'wallet') "
          "ORDER BY m.kind, m.name, m.id",
        )
        .get();
    return [
      for (final r in rows)
        RefundAccountOption(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: r.read<String>('kind'),
          balancePaisa: r.read<int>('balance_paisa'),
        ),
    ];
  });

  @override
  Future<List<ExchangeProductOption>> loadExchangeProducts({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          'SELECT p.id, p.name, p.base_unit, '
          'cp.rate_paisa AS saved_rate_paisa, cp.unit AS saved_unit, '
          'coalesce(sb.quantity_base, 0) AS available_base '
          'FROM products p '
          'LEFT JOIN current_product_prices cp ON cp.product_id=p.id '
          "LEFT JOIN stock_balances sb ON sb.product_id=p.id AND sb.bucket='saleable' "
          'WHERE coalesce(sb.quantity_base, 0) > 0 '
          'ORDER BY p.name, p.id',
        )
        .get();
    return [
      for (final r in rows)
        ExchangeProductOption(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          baseUnit: r.read<String>('base_unit'),
          savedRatePaisa: r.readNullable<int>('saved_rate_paisa'),
          savedUnit: r.readNullable<String>('saved_unit'),
          availableBase: r.read<int>('available_base'),
        ),
    ];
  });

  @override
  Future<ReturnResult> postReturn(
    ReturnSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'sale_return') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });
      final docId = await writer.returnLine(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        saleId: submission.saleId,
        lineNumber: submission.lineNumber,
        quantityBase: submission.quantityBase,
        bucket: submission.bucket,
        reason: submission.reason,
      );
      final row = await db
          .customSelect(
            'SELECT credit_paisa, applied_paisa FROM sale_returns WHERE document_id=?',
            variables: [Variable<String>(docId)],
          )
          .getSingle();
      final credit = row.read<int>('credit_paisa');
      final applied = row.read<int>('applied_paisa');
      return ReturnResult(
        documentId: docId,
        creditPaisa: credit,
        appliedToDuesPaisa: applied,
        refundCreatedPaisa: credit - applied,
      );
    }),
  );

  @override
  Future<EqualExchangeResult> postEqualExchange(
    EqualExchangeSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId ||
            (action != 'equal_exchange' &&
                action != 'sale' &&
                action != 'sale_return')) {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });
      final docId = await writer.equalExchange(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        saleId: submission.saleId,
        lineNumber: submission.lineNumber,
        quantityBase: submission.returnQuantityBase,
        bucket: submission.bucket,
        reason: submission.reason,
        replacement: [
          SaleItem(
            submission.replacementProductId,
            submission.replacementQuantityBase,
            submission.replacementUnit,
            submission.replacementRatePaisa,
          ),
        ],
      );
      final row = await db
          .customSelect(
            'SELECT return_id, replacement_id FROM equal_exchanges WHERE document_id=?',
            variables: [Variable<String>(docId)],
          )
          .getSingle();
      return EqualExchangeResult(
        documentId: docId,
        returnDocumentId: row.read<String>('return_id'),
        replacementDocumentId: row.read<String>('replacement_id'),
      );
    }),
  );

  @override
  Future<RefundSettlementResult> settleRefund(
    RefundSettlementSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'customer_refund') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });
      final docId = await writer.refund(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        obligationId: submission.obligationId,
        amountPaisa: submission.amountPaisa,
        accountId: submission.accountId,
        confirmed: submission.confirmed,
      );
      final remRow = await db
          .customSelect(
            'SELECT remaining_paisa FROM refund_balances WHERE document_id=?',
            variables: [Variable<String>(submission.obligationId)],
          )
          .getSingleOrNull();
      return RefundSettlementResult(
        documentId: docId,
        amountPaisa: submission.amountPaisa,
        remainingAfterPaisa: remRow?.read<int>('remaining_paisa') ?? 0,
      );
    }),
  );
}
