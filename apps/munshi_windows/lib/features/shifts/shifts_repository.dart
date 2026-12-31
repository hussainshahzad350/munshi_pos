import 'package:drift/drift.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';
import 'package:pos_data/positive_stock.dart';

/// Allowed `paid_expenses.category` values matching `004_cash_collections.sql`.
const List<String> kExpenseCategories = [
  'Rent',
  'Electricity',
  'Salaries',
  'Repairs',
  'Cleaning',
  'Shop transport',
  'Other',
];

class ShiftAccountSummary {
  final String id;
  final String name;
  final String kind;
  final int balancePaisa;
  final bool receiveEnabled;
  final String? openShiftId;

  const ShiftAccountSummary({
    required this.id,
    required this.name,
    required this.kind,
    required this.balancePaisa,
    required this.receiveEnabled,
    this.openShiftId,
  });
}

class ActiveShiftSummary {
  final String shiftId;
  final String registerId;
  final String cashAccountId;
  final String cashAccountName;
  final String openedDate;
  final int openingCountPaisa;
  final int expectedPaisa;
  final int inflowsPaisa;
  final int outflowsPaisa;

  const ActiveShiftSummary({
    required this.shiftId,
    required this.registerId,
    required this.cashAccountId,
    required this.cashAccountName,
    required this.openedDate,
    required this.openingCountPaisa,
    required this.expectedPaisa,
    required this.inflowsPaisa,
    required this.outflowsPaisa,
  });
}

class ShiftHistoryEntry {
  final String shiftId;
  final String cashAccountName;
  final String openedDate;
  final String closedDate;
  final int openingCountPaisa;
  final int expectedPaisa;
  final int countedPaisa;
  final int differencePaisa;
  final String reason;

  const ShiftHistoryEntry({
    required this.shiftId,
    required this.cashAccountName,
    required this.openedDate,
    required this.closedDate,
    required this.openingCountPaisa,
    required this.expectedPaisa,
    required this.countedPaisa,
    required this.differencePaisa,
    required this.reason,
  });
}

class ShiftMoneyMovement {
  final String documentId;
  final String date;
  final String role;
  final String accountName;
  final int amountPaisa;
  final String reason;

  const ShiftMoneyMovement({
    required this.documentId,
    required this.date,
    required this.role,
    required this.accountName,
    required this.amountPaisa,
    required this.reason,
  });
}

class PaidExpenseEntry {
  final String id;
  final String documentId;
  final String date;
  final String category;
  final String description;
  final String accountName;
  final int amountPaisa;

  const PaidExpenseEntry({
    required this.id,
    required this.documentId,
    required this.date,
    required this.category,
    required this.description,
    required this.accountName,
    required this.amountPaisa,
  });
}

class ShiftsOverview {
  final List<ShiftAccountSummary> accounts;
  final ActiveShiftSummary? activeShift;
  final List<ShiftMoneyMovement> recentMovements;
  final List<PaidExpenseEntry> recentExpenses;
  final List<ShiftHistoryEntry> closedShifts;
  final int closeMismatchCount;
  final int operationMismatchCount;

  const ShiftsOverview({
    required this.accounts,
    required this.activeShift,
    required this.recentMovements,
    required this.recentExpenses,
    required this.closedShifts,
    required this.closeMismatchCount,
    required this.operationMismatchCount,
  });
}

class OpenShiftSubmission {
  final String requestId;
  final String date;
  final String cashAccountId;
  final int openingCountPaisa;

  const OpenShiftSubmission({
    required this.requestId,
    required this.date,
    required this.cashAccountId,
    required this.openingCountPaisa,
  });
}

class CloseShiftSubmission {
  final String requestId;
  final String date;
  final String shiftId;
  final int countedPaisa;
  final String reason;

  const CloseShiftSubmission({
    required this.requestId,
    required this.date,
    required this.shiftId,
    required this.countedPaisa,
    required this.reason,
  });
}

class CloseShiftResult {
  final String documentId;
  final int expectedPaisa;
  final int countedPaisa;
  final int differencePaisa;

  const CloseShiftResult({
    required this.documentId,
    required this.expectedPaisa,
    required this.countedPaisa,
    required this.differencePaisa,
  });
}

class PaidExpenseSubmission {
  final String requestId;
  final String date;
  final String accountId;
  final int amountPaisa;
  final String category;
  final String description;

  const PaidExpenseSubmission({
    required this.requestId,
    required this.date,
    required this.accountId,
    required this.amountPaisa,
    required this.category,
    required this.description,
  });
}

class OwnerWithdrawalSubmission {
  final String requestId;
  final String date;
  final String accountId;
  final int amountPaisa;
  final String reason;

  const OwnerWithdrawalSubmission({
    required this.requestId,
    required this.date,
    required this.accountId,
    required this.amountPaisa,
    required this.reason,
  });
}

class TransferSubmission {
  final String requestId;
  final String date;
  final String sourceId;
  final String destinationId;
  final int amountPaisa;
  final int feePaisa;
  final bool confirmed;
  final String reference;

  const TransferSubmission({
    required this.requestId,
    required this.date,
    required this.sourceId,
    required this.destinationId,
    required this.amountPaisa,
    this.feePaisa = 0,
    required this.confirmed,
    required this.reference,
  });
}

/// Feature-scoped repository boundary for Cash Shifts, Close, Paid Expenses,
/// Owner Withdrawals, and Account Transfers (S70–S79).
abstract interface class ShiftsRepository {
  Future<ShiftsOverview> loadOverview({required String actorId});

  Future<String> openShift(
    OpenShiftSubmission submission, {
    required String actorId,
  });

  Future<CloseShiftResult> closeShift(
    CloseShiftSubmission submission, {
    required String actorId,
  });

  Future<String> recordExpense(
    PaidExpenseSubmission submission, {
    required String actorId,
  });

  Future<String> recordWithdrawal(
    OwnerWithdrawalSubmission submission, {
    required String actorId,
  });

  Future<String> recordTransfer(
    TransferSubmission submission, {
    required String actorId,
  });
}

/// SQLite adapter over [ApplicationDatabase] and [PositiveStockWriter] for
/// cash shifts, shift closes, paid expenses (including E-03 freight),
/// owner withdrawals, and money account transfers.
class SqliteShiftsRepository implements ShiftsRepository {
  final ApplicationDatabase owner;

  SqliteShiftsRepository(this.owner);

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

  Future<String?> _findOpenShiftId(MunshiDatabase db, String accountId) async {
    final rows = await db
        .customSelect(
          'SELECT s.document_id FROM shifts s '
          'JOIN money_accounts m ON m.id=s.cash_account_id '
          'WHERE s.cash_account_id=? AND m.kind=\'cash\' '
          'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id)',
          variables: [Variable<String>(accountId)],
        )
        .get();
    if (rows.length == 1) return rows.single.read<String>('document_id');
    return null;
  }

  @override
  Future<ShiftsOverview> loadOverview({required String actorId}) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);

        final accountRows = await db
            .customSelect(
              'SELECT m.id, m.name, m.kind, m.receive_enabled, '
              'coalesce(e.balance_paisa, 0) AS balance_paisa, '
              '(SELECT s.document_id FROM shifts s WHERE s.cash_account_id=m.id '
              'AND NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id) LIMIT 1) AS open_shift_id '
              'FROM money_accounts m '
              'LEFT JOIN expected_money e ON e.account_id=m.id '
              'ORDER BY m.kind, m.name, m.id',
            )
            .get();
        final accounts = [
          for (final r in accountRows)
            ShiftAccountSummary(
              id: r.read<String>('id'),
              name: r.read<String>('name'),
              kind: r.read<String>('kind'),
              balancePaisa: r.read<int>('balance_paisa'),
              receiveEnabled: r.read<int>('receive_enabled') == 1,
              openShiftId: r.readNullable<String>('open_shift_id'),
            ),
        ];

        final activeRow = await db
            .customSelect(
              'SELECT s.document_id, s.register_id, s.cash_account_id, '
              'm.name AS cash_account_name, d.effective_at AS opened_date, '
              's.opening_count_paisa, coalesce(e.balance_paisa, 0) AS expected_paisa, '
              'coalesce((SELECT sum(ev.amount_paisa) FROM money_events ev '
              'WHERE ev.shift_id=s.document_id AND ev.amount_paisa > 0), 0) AS inflows_paisa, '
              'coalesce((SELECT sum(-ev.amount_paisa) FROM money_events ev '
              'WHERE ev.shift_id=s.document_id AND ev.amount_paisa < 0), 0) AS outflows_paisa '
              'FROM shifts s '
              'JOIN documents d ON d.id=s.document_id '
              'JOIN money_accounts m ON m.id=s.cash_account_id '
              'LEFT JOIN expected_money e ON e.account_id=s.cash_account_id '
              'WHERE NOT EXISTS(SELECT 1 FROM shift_closes c WHERE c.shift_id=s.document_id) '
              'LIMIT 1',
            )
            .getSingleOrNull();
        final activeShift = activeRow == null
            ? null
            : ActiveShiftSummary(
                shiftId: activeRow.read<String>('document_id'),
                registerId: activeRow.read<String>('register_id'),
                cashAccountId: activeRow.read<String>('cash_account_id'),
                cashAccountName: activeRow.read<String>('cash_account_name'),
                openedDate: activeRow.read<String>('opened_date'),
                openingCountPaisa: activeRow.read<int>('opening_count_paisa'),
                expectedPaisa: activeRow.read<int>('expected_paisa'),
                inflowsPaisa: activeRow.read<int>('inflows_paisa'),
                outflowsPaisa: activeRow.read<int>('outflows_paisa'),
              );

        final moveRows = await db
            .customSelect(
              'SELECT e.document_id, d.effective_at, e.role, '
              'coalesce(ms.account_name, m.name) AS account_name, '
              'e.amount_paisa, d.reason '
              'FROM money_events e '
              'JOIN documents d ON d.id=e.document_id '
              'JOIN money_accounts m ON m.id=e.account_id '
              'LEFT JOIN money_event_snapshots ms ON ms.money_event_id=e.id '
              'ORDER BY d.effective_at DESC, d.entered_at DESC, e.id DESC '
              'LIMIT 40',
            )
            .get();
        final recentMovements = [
          for (final r in moveRows)
            ShiftMoneyMovement(
              documentId: r.read<String>('document_id'),
              date: r.read<String>('effective_at'),
              role: r.read<String>('role'),
              accountName: r.read<String>('account_name'),
              amountPaisa: r.read<int>('amount_paisa'),
              reason: r.read<String>('reason'),
            ),
        ];

        final expenseRows = await db
            .customSelect(
              'SELECT p.id, p.document_id, d.effective_at, p.category, '
              'p.description, coalesce(ms.account_name, m.name) AS account_name, '
              'p.amount_paisa '
              'FROM paid_expenses p '
              'JOIN documents d ON d.id=p.document_id '
              'JOIN money_events e ON e.id=p.money_event_id '
              'JOIN money_accounts m ON m.id=e.account_id '
              'LEFT JOIN money_event_snapshots ms ON ms.money_event_id=e.id '
              'ORDER BY d.effective_at DESC, d.entered_at DESC, p.id DESC '
              'LIMIT 40',
            )
            .get();
        final recentExpenses = [
          for (final r in expenseRows)
            PaidExpenseEntry(
              id: r.read<String>('id'),
              documentId: r.read<String>('document_id'),
              date: r.read<String>('effective_at'),
              category: r.read<String>('category'),
              description: r.read<String>('description'),
              accountName: r.read<String>('account_name'),
              amountPaisa: r.read<int>('amount_paisa'),
            ),
        ];

        final historyRows = await db
            .customSelect(
              'SELECT s.document_id AS shift_id, m.name AS cash_account_name, '
              'do.effective_at AS opened_date, dc.effective_at AS closed_date, '
              's.opening_count_paisa, c.expected_paisa, c.counted_paisa, '
              'c.difference_paisa, c.reason '
              'FROM shift_closes c '
              'JOIN shifts s ON s.document_id=c.shift_id '
              'JOIN documents do ON do.id=s.document_id '
              'JOIN documents dc ON dc.id=c.document_id '
              'JOIN money_accounts m ON m.id=s.cash_account_id '
              'ORDER BY dc.effective_at DESC, dc.entered_at DESC, c.document_id DESC '
              'LIMIT 30',
            )
            .get();
        final closedShifts = [
          for (final r in historyRows)
            ShiftHistoryEntry(
              shiftId: r.read<String>('shift_id'),
              cashAccountName: r.read<String>('cash_account_name'),
              openedDate: r.read<String>('opened_date'),
              closedDate: r.read<String>('closed_date'),
              openingCountPaisa: r.read<int>('opening_count_paisa'),
              expectedPaisa: r.read<int>('expected_paisa'),
              countedPaisa: r.read<int>('counted_paisa'),
              differencePaisa: r.read<int>('difference_paisa'),
              reason: r.read<String>('reason'),
            ),
        ];

        final closeMismatch = (await db
                .customSelect('SELECT count(*) n FROM close_reconciliation')
                .getSingle())
            .read<int>('n');
        final operationMismatch = (await db
                .customSelect('SELECT count(*) n FROM operation_reconciliation')
                .getSingle())
            .read<int>('n');

        return ShiftsOverview(
          accounts: accounts,
          activeShift: activeShift,
          recentMovements: recentMovements,
          recentExpenses: recentExpenses,
          closedShifts: closedShifts,
          closeMismatchCount: closeMismatch,
          operationMismatchCount: operationMismatch,
        );
      });

  @override
  Future<String> openShift(
    OpenShiftSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'shift_open') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });
      return writer.openShift(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        accountId: submission.cashAccountId,
        countedPaisa: submission.openingCountPaisa,
      );
    }),
  );

  @override
  Future<CloseShiftResult> closeShift(
    CloseShiftSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId ||
            (action != 'shift_close' && action != 'cash_variance')) {
          throw AuthenticationFailure();
        }
        await _verifyActor(
          db,
          who,
          managerOrAdminOnly: action == 'cash_variance',
        );
      });
      final docId = await writer.closeShift(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        shiftId: submission.shiftId,
        countedPaisa: submission.countedPaisa,
        reason: submission.reason,
      );
      final row = await db
          .customSelect(
            'SELECT expected_paisa, counted_paisa, difference_paisa '
            'FROM shift_closes WHERE document_id=?',
            variables: [Variable<String>(docId)],
          )
          .getSingle();
      return CloseShiftResult(
        documentId: docId,
        expectedPaisa: row.read<int>('expected_paisa'),
        countedPaisa: row.read<int>('counted_paisa'),
        differencePaisa: row.read<int>('difference_paisa'),
      );
    }),
  );

  @override
  Future<String> recordExpense(
    PaidExpenseSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId);
      final shiftId = await _findOpenShiftId(db, submission.accountId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'paid_expense') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who);
      });
      return writer.payExpense(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        accountId: submission.accountId,
        amountPaisa: submission.amountPaisa,
        category: submission.category,
        description: submission.description,
        shiftId: shiftId,
      );
    }),
  );

  @override
  Future<String> recordWithdrawal(
    OwnerWithdrawalSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId, managerOrAdminOnly: true);
      final shiftId = await _findOpenShiftId(db, submission.accountId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'owner_withdrawal') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who, managerOrAdminOnly: true);
      });
      return writer.ownerWithdrawal(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        accountId: submission.accountId,
        amountPaisa: submission.amountPaisa,
        reason: submission.reason,
        shiftId: shiftId,
      );
    }),
  );

  @override
  Future<String> recordTransfer(
    TransferSubmission submission, {
    required String actorId,
  }) => owner.use(
    (db) => db.transaction(() async {
      await _verifyActor(db, actorId, managerOrAdminOnly: true);
      final sourceShiftId = await _findOpenShiftId(db, submission.sourceId);
      final destShiftId = await _findOpenShiftId(db, submission.destinationId);
      final writer = PositiveStockWriter(db, (who, action, _) async {
        if (who != actorId || action != 'transfer') {
          throw AuthenticationFailure();
        }
        await _verifyActor(db, who, managerOrAdminOnly: true);
      });
      return writer.transfer(
        requestId: submission.requestId,
        actor: actorId,
        date: submission.date,
        sourceId: submission.sourceId,
        destinationId: submission.destinationId,
        amountPaisa: submission.amountPaisa,
        feePaisa: submission.feePaisa,
        confirmed: submission.confirmed,
        reference: submission.reference,
        sourceShiftId: sourceShiftId,
        destinationShiftId: destShiftId,
      );
    }),
  );
}
