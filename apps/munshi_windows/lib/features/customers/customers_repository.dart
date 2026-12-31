import 'package:drift/drift.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

/// Customer account summary showing running Udhaar dues and any open refunds.
class CustomerSummary {
  final String id;
  final String name;
  final int duesPaisa;
  final int openRefundPaisa;

  const CustomerSummary({
    required this.id,
    required this.name,
    required this.duesPaisa,
    required this.openRefundPaisa,
  });
}

/// Single immutable entry on a customer's Udhaar ledger.
class CustomerLedgerEntry {
  final String documentId;
  final String date;
  final String role;
  final int amountPaisa;
  final String reason;

  const CustomerLedgerEntry({
    required this.documentId,
    required this.date,
    required this.role,
    required this.amountPaisa,
    required this.reason,
  });
}

/// Receive-enabled money account selectable for customer Udhaar collections.
class CustomerAccountOption {
  final String id;
  final String name;
  final String kind;
  final int balancePaisa;
  final String? openShiftId;

  const CustomerAccountOption({
    required this.id,
    required this.name,
    required this.kind,
    required this.balancePaisa,
    this.openShiftId,
  });
}

class CollectionSubmission {
  final String requestId;
  final String date;
  final String customerId;
  final String accountId;
  final int tenderPaisa;
  final int actualChangePaisa;
  final bool confirmed;
  final String reference;

  const CollectionSubmission({
    required this.requestId,
    required this.date,
    required this.customerId,
    required this.accountId,
    required this.tenderPaisa,
    this.actualChangePaisa = 0,
    this.confirmed = false,
    this.reference = '',
  });
}

class CollectionResult {
  final String documentId;
  final int retainedPaisa;
  final int appliedPaisa;
  final int refundCreatedPaisa;
  final int duesAfterPaisa;

  const CollectionResult({
    required this.documentId,
    required this.retainedPaisa,
    required this.appliedPaisa,
    required this.refundCreatedPaisa,
    required this.duesAfterPaisa,
  });
}

class WaiverSubmission {
  final String requestId;
  final String date;
  final String customerId;
  final int amountPaisa;
  final String reason;

  const WaiverSubmission({
    required this.requestId,
    required this.date,
    required this.customerId,
    required this.amountPaisa,
    required this.reason,
  });
}

class WaiverResult {
  final String documentId;
  final int amountPaisa;
  final int duesAfterPaisa;

  const WaiverResult({
    required this.documentId,
    required this.amountPaisa,
    required this.duesAfterPaisa,
  });
}

/// Feature-scoped repository boundary for Customers & Udhaar Ledger (S50–S53).
abstract interface class CustomersRepository {
  Future<List<CustomerSummary>> loadCustomers({
    required String actorId,
    String search = '',
  });

  Future<List<CustomerLedgerEntry>> loadCustomerLedger({
    required String actorId,
    required String customerId,
  });

  Future<List<CustomerAccountOption>> loadReceivingAccounts({
    required String actorId,
  });

  Future<CollectionResult> postCollection(
    CollectionSubmission submission, {
    required String actorId,
  });

  Future<WaiverResult> postWaiver(
    WaiverSubmission submission, {
    required String actorId,
  });
}

/// SQLite adapter over [ApplicationDatabase] and [PositiveStockWriter] for
/// customer balances, Udhaar ledger reads, collections, and noncash waivers.
class SqliteCustomersRepository implements CustomersRepository {
  final ApplicationDatabase owner;

  SqliteCustomersRepository(this.owner);

  Future<void> _verifyActor(
    MunshiDatabase db,
    String actorId, {
    bool managerOrAdminOnly = false,
  }) async {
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
    final active = rows.single.read<int>('active');
    final role = rows.single.read<String>('role');
    if (active != 1) throw AuthenticationFailure();
    if (managerOrAdminOnly && role != 'admin' && role != 'manager') {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<List<CustomerSummary>> loadCustomers({
    required String actorId,
    String search = '',
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final needle = search.trim();
    final vars = <Variable<Object>>[];
    final searchClause = needle.isEmpty
        ? ''
        : ' AND (instr(lower(p.name), lower(?)) > 0 OR instr(lower(p.id), lower(?)) > 0)';
    if (needle.isNotEmpty) {
      vars.add(Variable<String>(needle));
      vars.add(Variable<String>(needle));
    }
    final rows = await db
        .customSelect(
          "SELECT p.id, p.name, coalesce(b.balance_paisa, 0) AS dues_paisa, "
          "coalesce((SELECT sum(rb.remaining_paisa) FROM refund_balances rb "
          "WHERE rb.customer_id=p.id AND rb.remaining_paisa > 0), 0) AS open_refund_paisa "
          "FROM parties p "
          "LEFT JOIN party_balances b ON b.party_id=p.id "
          "WHERE p.kind='customer'$searchClause "
          "ORDER BY dues_paisa DESC, p.name ASC, p.id ASC",
          variables: vars,
        )
        .get();
    return [
      for (final r in rows)
        CustomerSummary(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          duesPaisa: r.read<int>('dues_paisa'),
          openRefundPaisa: r.read<int>('open_refund_paisa'),
        ),
    ];
  });

  @override
  Future<List<CustomerLedgerEntry>> loadCustomerLedger({
    required String actorId,
    required String customerId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          'SELECT e.document_id, d.effective_at, e.role, e.amount_paisa, d.reason '
          'FROM party_entries e '
          'JOIN documents d ON d.id=e.document_id '
          'WHERE e.party_id=? '
          'ORDER BY d.effective_at DESC, d.entered_at DESC, e.id DESC '
          'LIMIT 50',
          variables: [Variable<String>(customerId)],
        )
        .get();
    return [
      for (final r in rows)
        CustomerLedgerEntry(
          documentId: r.read<String>('document_id'),
          date: r.read<String>('effective_at'),
          role: r.read<String>('role'),
          amountPaisa: r.read<int>('amount_paisa'),
          reason: r.read<String>('reason'),
        ),
    ];
  });

  @override
  Future<List<CustomerAccountOption>> loadReceivingAccounts({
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
        CustomerAccountOption(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: r.read<String>('kind'),
          balancePaisa: r.read<int>('balance_paisa'),
          openShiftId: r.readNullable<String>('open_shift_id'),
        ),
    ];
  });

  @override
  Future<CollectionResult> postCollection(
    CollectionSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final acct = await db
          .customSelect(
            'SELECT kind FROM money_accounts WHERE id=? AND receive_enabled=1',
            variables: [Variable<String>(submission.accountId)],
          )
          .getSingle();

      String? shiftId;
      var confirmed = false;
      var change = 0;
      if (acct.read<String>('kind') == 'cash') {
        final shifts = await db
            .customSelect(
              'SELECT s.document_id FROM shifts s WHERE s.cash_account_id=? '
              'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
              variables: [Variable<String>(submission.accountId)],
            )
            .get();
        if (shifts.length == 1) {
          shiftId = shifts.single.read<String>('document_id');
        }
        change = submission.actualChangePaisa;
      } else {
        confirmed = submission.confirmed;
      }

      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'customer_collection') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });

      final docId = await writer.collect(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        customerId: submission.customerId,
        accountId: submission.accountId,
        tenderPaisa: submission.tenderPaisa,
        actualChangePaisa: change,
        confirmed: confirmed,
        reference: submission.reference,
        shiftId: shiftId,
      );

      final col = await db
          .customSelect(
            'SELECT retained_paisa, applied_paisa FROM customer_collections WHERE document_id=?',
            variables: [Variable<String>(docId)],
          )
          .getSingle();
      final duesRow = await db
          .customSelect(
            'SELECT balance_paisa FROM party_balances WHERE party_id=?',
            variables: [Variable<String>(submission.customerId)],
          )
          .getSingleOrNull();
      final retained = col.read<int>('retained_paisa');
      final applied = col.read<int>('applied_paisa');
      return CollectionResult(
        documentId: docId,
        retainedPaisa: retained,
        appliedPaisa: applied,
        refundCreatedPaisa: retained - applied,
        duesAfterPaisa: duesRow?.read<int>('balance_paisa') ?? 0,
      );
    }),
  );

  @override
  Future<WaiverResult> postWaiver(
    WaiverSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId, managerOrAdminOnly: true);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'customer_waiver') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who, managerOrAdminOnly: true);
      });
      final docId = await writer.waiveCustomerDues(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        customerId: submission.customerId,
        amountPaisa: submission.amountPaisa,
        reason: submission.reason,
      );
      final duesRow = await db
          .customSelect(
            'SELECT balance_paisa FROM party_balances WHERE party_id=?',
            variables: [Variable<String>(submission.customerId)],
          )
          .getSingleOrNull();
      return WaiverResult(
        documentId: docId,
        amountPaisa: submission.amountPaisa,
        duesAfterPaisa: duesRow?.read<int>('balance_paisa') ?? 0,
      );
    }),
  );
}
