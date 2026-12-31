import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

/// Supplier summary with live signed balance (`> 0` payable, `< 0` advance).
class PayableSupplierOption {
  final String id;
  final String name;
  final int signedBalancePaisa;

  const PayableSupplierOption({
    required this.id,
    required this.name,
    required this.signedBalancePaisa,
  });

  bool get isAdvance => signedBalancePaisa < 0;
  int get magnitudePaisa => signedBalancePaisa.abs();
}

/// Money account summary available for supplier payment outflows.
class PaymentAccountOption {
  final String id;
  final String name;
  final String kind;
  final int balancePaisa;
  final String? openShiftId;

  const PaymentAccountOption({
    required this.id,
    required this.name,
    required this.kind,
    required this.balancePaisa,
    this.openShiftId,
  });
}

/// Frozen review draft for a supplier payment before posting.
class SupplierPaymentDraft {
  final String requestId;
  final String supplierId;
  final String supplierName;
  final int supplierBalanceBeforePaisa;
  final String accountId;
  final String accountName;
  final String accountKind;
  final int accountBalanceBeforePaisa;
  final int amountPaisa;
  final String date;
  final String reason;

  SupplierPaymentDraft({
    required this.requestId,
    required this.supplierId,
    required this.supplierName,
    required this.supplierBalanceBeforePaisa,
    required this.accountId,
    required this.accountName,
    required this.accountKind,
    required this.accountBalanceBeforePaisa,
    required this.amountPaisa,
    required this.date,
    required this.reason,
  }) {
    bounded(amountPaisa, maxAmount);
    if (amountPaisa <= 0) {
      throw ArgumentError('Positive payment amount required');
    }
    if (reason.trim().isEmpty) {
      throw ArgumentError('Payment reason required');
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        DateTime.tryParse(date)?.toIso8601String().substring(0, 10) != date) {
      throw ArgumentError('Valid YYYY-MM-DD date required');
    }
  }

  int get supplierBalanceAfterPaisa =>
      bounded(supplierBalanceBeforePaisa - amountPaisa, maxAmount);

  int get accountBalanceAfterPaisa =>
      bounded(accountBalanceBeforePaisa - amountPaisa, maxAmount);
}

/// Committed supplier payment outcome.
class SupplierPaymentResult {
  final String documentId;
  final int amountPaisa;
  final int supplierBalanceAfterPaisa;
  final int accountBalanceAfterPaisa;

  const SupplierPaymentResult({
    required this.documentId,
    required this.amountPaisa,
    required this.supplierBalanceAfterPaisa,
    required this.accountBalanceAfterPaisa,
  });
}

/// Feature-scoped repository boundary for Supplier Payments UI.
abstract interface class SupplierPaymentsRepository {
  Future<List<PayableSupplierOption>> loadSuppliers({required String actorId});

  Future<List<PaymentAccountOption>> loadAccounts({required String actorId});

  Future<SupplierPaymentResult> postPayment(
    SupplierPaymentDraft draft, {
    required String actorId,
  });
}

/// SQLite-backed adapter over [ApplicationDatabase] and existing
/// [PositiveStockWriter.paySupplier] without growing [SqliteAccessRepository].
class SqliteSupplierPaymentsRepository implements SupplierPaymentsRepository {
  final ApplicationDatabase owner;

  SqliteSupplierPaymentsRepository(this.owner);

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
    final row = rows.single;
    final role = row.read<String>('role');
    final active = row.read<int>('active') == 1;
    if (!active || (role != 'admin' && role != 'manager')) {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<List<PayableSupplierOption>> loadSuppliers({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          "SELECT p.id, p.name, coalesce(b.balance_paisa, 0) AS balance_paisa "
          "FROM parties p "
          "LEFT JOIN party_balances b ON b.party_id=p.id "
          "WHERE p.kind='supplier' "
          "ORDER BY b.balance_paisa DESC, p.name, p.id",
        )
        .get();
    return [
      for (final r in rows)
        PayableSupplierOption(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          signedBalancePaisa: r.read<int>('balance_paisa'),
        ),
    ];
  });

  @override
  Future<List<PaymentAccountOption>> loadAccounts({required String actorId}) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);
        final rows = await db
            .customSelect(
              'SELECT m.id, m.name, m.kind, '
              'coalesce(e.balance_paisa, 0) AS balance_paisa, '
              '(SELECT s.document_id FROM shifts s WHERE s.cash_account_id=m.id '
              'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id) LIMIT 1) AS open_shift_id '
              'FROM money_accounts m '
              'LEFT JOIN expected_money e ON e.account_id=m.id '
              'ORDER BY m.kind, m.name, m.id',
            )
            .get();
        return [
          for (final r in rows)
            PaymentAccountOption(
              id: r.read<String>('id'),
              name: r.read<String>('name'),
              kind: r.read<String>('kind'),
              balancePaisa: r.read<int>('balance_paisa'),
              openShiftId: r.readNullable<String>('open_shift_id'),
            ),
        ];
      });

  @override
  Future<SupplierPaymentResult> postPayment(
    SupplierPaymentDraft draft, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);

      String? shiftId;
      final acct = await db
          .customSelect(
            'SELECT m.kind, coalesce(e.balance_paisa, 0) AS balance_paisa '
            'FROM money_accounts m '
            'LEFT JOIN expected_money e ON e.account_id=m.id '
            'WHERE m.id=?',
            variables: [Variable<String>(draft.accountId)],
          )
          .getSingle();
      final availableBalance = acct.read<int>('balance_paisa');
      if (draft.amountPaisa > availableBalance) {
        throw StateError(
          'Insufficient balance in selected account '
          '(available: $availableBalance paisa, requested: ${draft.amountPaisa} paisa).',
        );
      }
      if (acct.read<String>('kind') == 'cash') {
        final shifts = await db
            .customSelect(
              'SELECT s.document_id FROM shifts s WHERE s.cash_account_id=? '
              'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
              variables: [Variable<String>(draft.accountId)],
            )
            .get();
        if (shifts.length == 1) {
          shiftId = shifts.single.read<String>('document_id');
        }
      }

      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'supplier_payment') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });

      final docId = await writer.paySupplier(
        requestId: draft.requestId,
        actor: actorId,
        date: draft.date,
        supplierId: draft.supplierId,
        accountId: draft.accountId,
        amountPaisa: draft.amountPaisa,
        reason: draft.reason.trim(),
        shiftId: shiftId,
      );

      final supplierAfter = (await db
              .customSelect(
                'SELECT balance_paisa FROM party_balances WHERE party_id=?',
                variables: [Variable<String>(draft.supplierId)],
              )
              .getSingle())
          .read<int>('balance_paisa');
      final accountAfter = (await db
              .customSelect(
                'SELECT balance_paisa FROM expected_money WHERE account_id=?',
                variables: [Variable<String>(draft.accountId)],
              )
              .getSingle())
          .read<int>('balance_paisa');

      return SupplierPaymentResult(
        documentId: docId,
        amountPaisa: draft.amountPaisa,
        supplierBalanceAfterPaisa: supplierAfter,
        accountBalanceAfterPaisa: accountAfter,
      );
    }),
  );
}
