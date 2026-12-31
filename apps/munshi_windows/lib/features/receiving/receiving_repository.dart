import 'package:drift/drift.dart';
import 'package:pos_data/accepted_receiving.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/database.dart';

/// Money account summary selectable for separate E-03 paid freight expenses.
class ReceivingAccountOption {
  final String id;
  final String name;
  final String kind;
  final int balancePaisa;

  const ReceivingAccountOption({
    required this.id,
    required this.name,
    required this.kind,
    required this.balancePaisa,
  });
}

/// Feature-scoped repository boundary for Slice 42 Protected Accepted Receiving.
abstract interface class ReceivingRepository {
  Future<List<OpenPurchaseSource>> loadOpenSources({required String actorId});

  Future<List<ReceivingAccountOption>> loadAccounts({required String actorId});

  Future<AcceptedReceiptReview> prepareReview({
    required String actorId,
    required String requestId,
    required String sourceId,
    required int acceptingBase,
    required String date,
    String note = '',
    int freightPaisa = 0,
    String? freightAccountId,
    String freightDescription = '',
  });

  Future<AcceptedReceiptResult> postReceipt(
    AcceptedReceiptReview review, {
    required String actorId,
  });
}

/// SQLite-backed adapter wired directly to [ApplicationDatabase] and
/// [AcceptedReceiving] without growing [SqliteAccessRepository].
class SqliteReceivingRepository implements ReceivingRepository {
  final ApplicationDatabase owner;

  SqliteReceivingRepository(this.owner);

  Future<void> _verifyActor(MunshiDatabase db, String actorId) async {
    final trimmed = actorId.trim();
    if (trimmed.isEmpty) throw AuthenticationFailure();
    final total = (await db
            .customSelect('SELECT count(*) AS n FROM auth_users')
            .getSingle())
        .read<int>('n');
    if (total == 0) throw AuthenticationFailure();
    final rows = await db
        .customSelect(
          'SELECT role, active FROM auth_users WHERE id=?',
          variables: [Variable<String>(trimmed)],
        )
        .get();
    if (rows.length != 1) throw AuthenticationFailure();
    final role = rows.single.read<String>('role');
    final active = rows.single.read<int>('active') == 1;
    if (!active || (role != 'admin' && role != 'manager')) {
      throw AuthenticationFailure();
    }
  }

  @override
  Future<List<OpenPurchaseSource>> loadOpenSources({required String actorId}) =>
      owner.use((db) async {
        await _verifyActor(db, actorId);
        return AcceptedReceiving(db).listOpenSources(actorId: actorId);
      });

  @override
  Future<List<ReceivingAccountOption>> loadAccounts({
    required String actorId,
  }) => owner.use((db) async {
    await _verifyActor(db, actorId);
    final rows = await db
        .customSelect(
          'SELECT m.id, m.name, m.kind, coalesce(e.balance_paisa, 0) AS balance_paisa '
          'FROM money_accounts m '
          'LEFT JOIN expected_money e ON e.account_id=m.id '
          'ORDER BY m.kind, m.name, m.id',
        )
        .get();
    return [
      for (final r in rows)
        ReceivingAccountOption(
          id: r.read<String>('id'),
          name: r.read<String>('name'),
          kind: r.read<String>('kind'),
          balancePaisa: r.read<int>('balance_paisa'),
        ),
    ];
  });

  @override
  Future<AcceptedReceiptReview> prepareReview({
    required String actorId,
    required String requestId,
    required String sourceId,
    required int acceptingBase,
    required String date,
    String note = '',
    int freightPaisa = 0,
    String? freightAccountId,
    String freightDescription = '',
  }) => owner.use(
    (db) => AcceptedReceiving(db).prepareReview(
      actorId: actorId,
      requestId: requestId,
      sourceId: sourceId,
      acceptingBase: acceptingBase,
      date: date,
      note: note,
      freightPaisa: freightPaisa,
      freightAccountId: freightAccountId,
      freightDescription: freightDescription,
    ),
  );

  @override
  Future<AcceptedReceiptResult> postReceipt(
    AcceptedReceiptReview review, {
    required String actorId,
  }) => owner.use(
    (db) => AcceptedReceiving(db).postReceipt(review, actorId: actorId),
  );
}
