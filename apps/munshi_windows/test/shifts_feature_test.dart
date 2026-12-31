import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:munshi_pos/access_cubit.dart';
import 'package:munshi_pos/access_repository.dart';
import 'package:munshi_pos/app.dart';
import 'package:munshi_pos/features/shifts/shifts_repository.dart';
import 'package:munshi_pos/strings.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/positive_stock.dart';
import 'package:pos_data/shop_setup.dart';
import 'access_widget_test.dart' show UiRepository;

class _FakeShiftsRepository implements ShiftsRepository {
  ActiveShiftSummary? activeShift;
  int cashBal = 100000; // Rs 1,000
  int bankBal = 500000; // Rs 5,000
  final List<PaidExpenseEntry> expenses = [];
  final List<ShiftHistoryEntry> history = [];
  PaidExpenseSubmission? lastExpense;
  CloseShiftSubmission? lastClose;
  OwnerWithdrawalSubmission? lastWithdrawal;
  TransferSubmission? lastTransfer;

  @override
  Future<ShiftsOverview> loadOverview({required String actorId}) async =>
      ShiftsOverview(
        accounts: [
          ShiftAccountSummary(
            id: 'cash',
            name: 'Cash drawer',
            kind: 'cash',
            balancePaisa: cashBal,
            receiveEnabled: true,
            openShiftId: activeShift?.shiftId,
          ),
          ShiftAccountSummary(
            id: 'bank',
            name: 'Meezan Bank',
            kind: 'bank',
            balancePaisa: bankBal,
            receiveEnabled: true,
          ),
        ],
        activeShift: activeShift,
        recentMovements: const [],
        recentExpenses: List.unmodifiable(expenses),
        closedShifts: List.unmodifiable(history),
        closeMismatchCount: 0,
        operationMismatchCount: 0,
      );

  @override
  Future<String> openShift(
    OpenShiftSubmission submission, {
    required String actorId,
  }) async {
    activeShift = ActiveShiftSummary(
      shiftId: 'shift-1',
      registerId: 'register-1',
      cashAccountId: submission.cashAccountId,
      cashAccountName: 'Cash drawer',
      openedDate: submission.date,
      openingCountPaisa: submission.openingCountPaisa,
      expectedPaisa: cashBal,
      inflowsPaisa: 0,
      outflowsPaisa: 0,
    );
    return 'shift-1';
  }

  @override
  Future<CloseShiftResult> closeShift(
    CloseShiftSubmission submission, {
    required String actorId,
  }) async {
    lastClose = submission;
    final expected = cashBal;
    final diff = submission.countedPaisa - expected;
    cashBal = submission.countedPaisa;
    history.insert(
      0,
      ShiftHistoryEntry(
        shiftId: submission.shiftId,
        cashAccountName: 'Cash drawer',
        openedDate: activeShift?.openedDate ?? submission.date,
        closedDate: submission.date,
        openingCountPaisa: activeShift?.openingCountPaisa ?? 0,
        expectedPaisa: expected,
        countedPaisa: submission.countedPaisa,
        differencePaisa: diff,
        reason: submission.reason,
      ),
    );
    activeShift = null;
    return CloseShiftResult(
      documentId: 'close-1',
      expectedPaisa: expected,
      countedPaisa: submission.countedPaisa,
      differencePaisa: diff,
    );
  }

  @override
  Future<String> recordExpense(
    PaidExpenseSubmission submission, {
    required String actorId,
  }) async {
    lastExpense = submission;
    if (submission.accountId == 'cash') {
      cashBal -= submission.amountPaisa;
    } else {
      bankBal -= submission.amountPaisa;
    }
    expenses.insert(
      0,
      PaidExpenseEntry(
        id: 'exp-1',
        documentId: 'exp-doc-1',
        date: submission.date,
        category: submission.category,
        description: submission.description,
        accountName: submission.accountId == 'cash'
            ? 'Cash drawer'
            : 'Meezan Bank',
        amountPaisa: submission.amountPaisa,
      ),
    );
    return 'exp-doc-1';
  }

  @override
  Future<String> recordWithdrawal(
    OwnerWithdrawalSubmission submission, {
    required String actorId,
  }) async {
    lastWithdrawal = submission;
    if (submission.accountId == 'cash') cashBal -= submission.amountPaisa;
    return 'wd-1';
  }

  @override
  Future<String> recordTransfer(
    TransferSubmission submission, {
    required String actorId,
  }) async {
    lastTransfer = submission;
    cashBal -= (submission.amountPaisa + submission.feePaisa);
    bankBal += submission.amountPaisa;
    return 'tr-1';
  }
}

void main() {
  testWidgets(
    'ShiftsView opens shift, records E-03 freight expense, and closes with variance',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final accessRepo = UiRepository(needsSetup: false)
        ..user = const AccessUser(
          'owner-1',
          'Synthetic Owner',
          'admin',
          shop: ShopProfile('Munshi Kiryana', '', 'Main', 'cash'),
        );
      final shiftsRepo = _FakeShiftsRepository();
      final access = AccessCubit(accessRepo, automaticTimer: false);

      await tester.pumpWidget(
        MunshiApp(access: access, shiftsRepository: shiftsRepo),
      );
      await tester.pumpAndSettle();
      await access.login('owner', '468135');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('nav-shifts')));
      await tester.pumpAndSettle();

      expect(find.text(S.shiftsTitle), findsWidgets);
      expect(find.byKey(const ValueKey('shifts-open-submit')), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('shifts-open-count')),
        '1000',
      );
      await tester.tap(find.byKey(const ValueKey('shifts-open-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Cash shift opened.'), findsOneWidget);

      // Switch to Expenses & E-03 Freight tab
      await tester.tap(find.byKey(const ValueKey('shifts-tab-expenses')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shifts-e03-banner')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shifts-freight-preset')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('shifts-expense-amount')),
        '250',
      );
      await tester.enterText(
        find.byKey(const ValueKey('shifts-expense-description')),
        'Supplier van delivery #12',
      );
      await tester.tap(find.byKey(const ValueKey('shifts-expense-submit')));
      await tester.pumpAndSettle();

      expect(shiftsRepo.lastExpense?.category, 'Shop transport');
      expect(
        shiftsRepo.lastExpense?.description,
        'Freight: Supplier van delivery #12',
      );
      expect(shiftsRepo.lastExpense?.amountPaisa, 25000);
      expect(
        find.text('Freight expense recorded separately (E-03).'),
        findsOneWidget,
      );

      // Close shift with Rs 50 shortage (expected Rs 750, counted Rs 700)
      await tester.tap(find.byKey(const ValueKey('shifts-tab-shift')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('shifts-close-count')),
        '700',
      );
      await tester.enterText(
        find.byKey(const ValueKey('shifts-close-reason')),
        'Minor coin shortage',
      );
      await tester.tap(find.byKey(const ValueKey('shifts-close-submit')));
      await tester.pumpAndSettle();

      expect(shiftsRepo.lastClose?.countedPaisa, 70000);
      expect(find.textContaining('Variance -Rs 50'), findsOneWidget);

      // Check Accounts & History tab shows reconciliation OK
      await tester.tap(find.byKey(const ValueKey('shifts-tab-accounts')));
      await tester.pumpAndSettle();
      expect(find.text(S.shiftsReconciliationOk), findsOneWidget);
      expect(find.text('Minor coin shortage'), findsOneWidget);
    },
  );

  test(
    'SqliteShiftsRepository posts shift open, E-03 freight, withdrawal, transfer with fee, and close with zero reconciliation mismatches',
    () async {
      final dir = await Directory.systemTemp.createTemp('munshi_t13_test_');
      final migrations = await bundledMigrations();
      final appDb = ApplicationDatabase(
        dir,
        migrations,
        restoreAuthority: (_) async => throw StateError('No restore'),
      );
      addTearDown(() async {
        await appDb.dispose();
        if (dir.existsSync()) await dir.delete(recursive: true);
      });
      await appDb.start();

      const ownerId = 'owner-1';
      await appDb.use((db) async {
        final auth = Authentication(db, AuthRuntime());
        await auth.bootstrap(
          requestId: 'setup-1',
          id: ownerId,
          username: 'owner',
          name: 'Shop Owner',
          pin: '468135',
        );
        await db.customStatement(
          "INSERT INTO money_accounts (id, name, kind, receive_enabled) VALUES ('cash', 'Cash Drawer', 'cash', 1)",
        );
        await db.customStatement(
          "INSERT INTO money_accounts (id, name, kind, receive_enabled) VALUES ('bank', 'Meezan Bank', 'bank', 1)",
        );
        final writer = PositiveStockWriter(db, (who, _, __) async {
          if (who != ownerId) throw AuthenticationFailure();
        });
        await writer.accountOpening(
          requestId: 'open-cash',
          actor: ownerId,
          date: '2026-12-30',
          accountId: 'cash',
          amountPaisa: 100000, // Rs 1,000
        );
        await writer.accountOpening(
          requestId: 'open-bank',
          actor: ownerId,
          date: '2026-12-30',
          accountId: 'bank',
          amountPaisa: 500000, // Rs 5,000
        );
      });

      final repo = SqliteShiftsRepository(appDb);
      final shiftId = await repo.openShift(
        const OpenShiftSubmission(
          requestId: 'req-open-1',
          date: '2026-12-30',
          cashAccountId: 'cash',
          openingCountPaisa: 100000,
        ),
        actorId: ownerId,
      );

      // E-03 separate freight expense
      await repo.recordExpense(
        const PaidExpenseSubmission(
          requestId: 'req-freight-1',
          date: '2026-12-30',
          accountId: 'cash',
          amountPaisa: 25000, // Rs 250
          category: 'Shop transport',
          description: 'Freight: Supplier van delivery',
        ),
        actorId: ownerId,
      );

      // Owner withdrawal Rs 100
      await repo.recordWithdrawal(
        const OwnerWithdrawalSubmission(
          requestId: 'req-wd-1',
          date: '2026-12-30',
          accountId: 'cash',
          amountPaisa: 10000,
          reason: 'Household draw',
        ),
        actorId: ownerId,
      );

      // Transfer Rs 300 from cash to bank with Rs 20 fee
      await repo.recordTransfer(
        const TransferSubmission(
          requestId: 'req-tr-1',
          date: '2026-12-30',
          sourceId: 'cash',
          destinationId: 'bank',
          amountPaisa: 30000,
          feePaisa: 2000,
          confirmed: true,
          reference: 'DEP-1001',
        ),
        actorId: ownerId,
      );

      // Expected cash = 1000 - 250 - 100 - 300 - 20 = Rs 330 (33000 paisa)
      // Count Rs 320 (32000 paisa) => variance -Rs 10 (-1000 paisa)
      final closeRes = await repo.closeShift(
        CloseShiftSubmission(
          requestId: 'req-close-1',
          date: '2026-12-30',
          shiftId: shiftId,
          countedPaisa: 32000,
          reason: 'Short Rs 10',
        ),
        actorId: ownerId,
      );

      expect(closeRes.expectedPaisa, 33000);
      expect(closeRes.countedPaisa, 32000);
      expect(closeRes.differencePaisa, -1000);

      final ov = await repo.loadOverview(actorId: ownerId);
      expect(ov.activeShift, isNull);
      expect(ov.closeMismatchCount, 0);
      expect(ov.operationMismatchCount, 0);
      expect(ov.closedShifts.length, 1);
      expect(ov.recentExpenses.length, 2); // Freight + Transfer fee

      await appDb.use((db) async {
        for (final view in [
          'close_reconciliation',
          'operation_reconciliation',
          'stock_reconciliation',
        ]) {
          final cnt = (await db
                  .customSelect('SELECT count(*) n FROM $view')
                  .getSingle())
              .read<int>('n');
          expect(cnt, 0, reason: '$view must have 0 rows');
        }
        final auditActors = await db
            .customSelect('SELECT DISTINCT actor_id FROM audit_events')
            .get();
        expect(auditActors.map((r) => r.read<String>('actor_id')), [ownerId]);
      });
    },
  );
}
