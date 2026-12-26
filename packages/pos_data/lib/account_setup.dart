import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'authentication.dart';
import 'credentials.dart';
import 'positive_stock.dart';

enum AccountSetupBoundary {
  identity,
  approval,
  document,
  opening,
  audit,
  request,
  source,
  beforeCommit,
  afterCommit,
}

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

class AccountOpeningCommand {
  final String requestId, date, accountId, name, kind, provider, note;
  final bool receiveEnabled, create;
  final int amountPaisa;
  AccountOpeningCommand({
    required this.requestId,
    required this.date,
    required this.accountId,
    required String name,
    required this.kind,
    required String provider,
    required String note,
    required this.receiveEnabled,
    required this.create,
    required this.amountPaisa,
  }) : name = name.trim(),
       provider = provider.trim(),
       note = note.trim() {
    bounded(amountPaisa, maxAmount);
    final parsed = DateTime.tryParse(date);
    if (requestId.isEmpty ||
        accountId.isEmpty ||
        this.name.isEmpty ||
        this.name.length > 160 ||
        !['cash', 'bank', 'wallet'].contains(kind) ||
        this.provider.length > 80 ||
        (kind != 'cash' && this.provider.isEmpty) ||
        this.note.isEmpty ||
        this.note.length > 1000 ||
        amountPaisa < 0 ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != date) {
      throw ArgumentError('Invalid original account opening');
    }
  }
  String payload(String actor) => jsonEncode({
    'action': 'account_opening',
    'actorId': actor,
    'requestId': requestId,
    'date': date,
    'account': {
      'id': accountId,
      'name': name,
      'kind': kind,
      'provider': provider,
      'receiveEnabled': receiveEnabled,
    },
    'opening': {'amountPaisa': amountPaisa, 'note': note},
    'create': create,
  });
  String financialPayload(String actor) => jsonEncode([
    'account_opening',
    actor,
    date,
    accountId,
    amountPaisa,
    note,
  ]);
  Map<String, Object> get json => {
    'requestId': requestId,
    'date': date,
    'accountId': accountId,
    'name': name,
    'kind': kind,
    'provider': provider,
    'note': note,
    'receiveEnabled': receiveEnabled,
    'create': create,
    'amountPaisa': amountPaisa,
  };
  factory AccountOpeningCommand.read(Map<String, dynamic> value) =>
      AccountOpeningCommand(
        requestId: value['requestId'] as String,
        date: value['date'] as String,
        accountId: value['accountId'] as String,
        name: value['name'] as String,
        kind: value['kind'] as String,
        provider: value['provider'] as String,
        note: value['note'] as String,
        receiveEnabled: value['receiveEnabled'] as bool,
        create: value['create'] as bool,
        amountPaisa: value['amountPaisa'] as int,
      );
}

class SetupAccount {
  final String id, name, kind;
  final String? provider, openingDate;
  final bool receiveEnabled;
  final int? openingPaisa;
  final int expectedPaisa;
  const SetupAccount(
    this.id,
    this.name,
    this.kind,
    this.provider,
    this.receiveEnabled,
    this.openingPaisa,
    this.expectedPaisa,
    this.openingDate,
  );
}

/// Bounded first-run account management: active Admin, explicitly reviewed cap,
/// fresh self-approval, no implicit zero or fabricated money movement.
class AccountSetup {
  final Authentication auth;
  final void Function(AccountSetupBoundary)? fault;
  AccountSetup(this.auth, {this.fault}) {
    if (auth.db.schemaVersion < 10)
      throw StateError('Account setup schema required');
  }
  Future<List<QueryRow>> _rows(String sql, [List<Object> args = const []]) =>
      auth.db
          .customSelect(
            sql,
            variables: args
                .map(
                  (v) => v is int
                      ? Variable<int>(v)
                      : Variable<String>(v as String),
                )
                .toList(),
          )
          .get();
  Future<({String id, String name, String role})> _admin(String session) async {
    final user = await auth.current(session);
    if (user.role != 'admin') throw AuthenticationFailure();
    return user;
  }

  Future<int> _now() async => (await _rows(
    'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
  )).single.read<int>('clock_highwater_ms');
  Future<void> _event(
    String actor,
    String action,
    String target,
    Object detail,
  ) async => auth.db.customStatement(
    'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
    [await _now(), actor, action, target, jsonEncode(detail)],
  );
  Future<({int maximumPaisa, int revision})?> reviewedLimit(
    String session,
  ) => auth.db.transaction(() async {
    await _admin(session);
    final rows = await _rows(
      "SELECT max_paisa,revision FROM auth_grants WHERE role='admin' AND action='account_opening'",
    );
    return rows.isEmpty
        ? null
        : (
            maximumPaisa: rows.single.read<int>('max_paisa'),
            revision: rows.single.read<int>('revision'),
          );
  });
  Future<List<SetupAccount>> accounts(
    String session,
  ) => auth.db.transaction(() async {
    await _admin(session);
    return [
      for (final row in await _rows(
        'SELECT a.*,m.provider,o.amount_paisa,d.effective_at,e.balance_paisa FROM money_accounts a LEFT JOIN money_account_metadata m ON m.account_id=a.id LEFT JOIN account_openings o ON o.account_id=a.id LEFT JOIN documents d ON d.id=o.document_id JOIN expected_money e ON e.account_id=a.id ORDER BY a.kind,a.id',
      ))
        SetupAccount(
          row.read<String>('id'),
          row.read<String>('name'),
          row.read<String>('kind'),
          row.readNullable<String>('provider'),
          row.read<int>('receive_enabled') == 1,
          row.readNullable<int>('amount_paisa'),
          row.read<int>('balance_paisa'),
          row.readNullable<String>('effective_at'),
        ),
    ];
  });
  Future<void> reviewLimit(
    String session,
    String requestId,
    int maximumPaisa,
  ) => auth.db.transaction(() async {
    bounded(maximumPaisa, maxAmount);
    if (maximumPaisa < 0 || requestId.isEmpty)
      throw ArgumentError('Explicit nonnegative limit required');
    final user = await _admin(session);
    final fingerprint = _hash(
      jsonEncode(['review_opening_limit', user.id, maximumPaisa]),
    );
    final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
      requestId,
    ]);
    if (prior.isNotEmpty) {
      if (prior.single.read<String>('action') != 'review_opening_limit' ||
          prior.single.read<String>('target_id') != user.id ||
          prior.single.read<String>('fingerprint') != fingerprint) {
        throw StateError('Policy review request conflict');
      }
      return;
    }
    await auth.db.customStatement(
      "INSERT INTO auth_grants VALUES ('admin','account_opening',?,?,1) ON CONFLICT(role,action) DO UPDATE SET max_paisa=excluded.max_paisa,reviewed_by=excluded.reviewed_by,revision=auth_grants.revision+1",
      [maximumPaisa, user.id],
    );
    final grant = (await reviewedLimit(session))!;
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [requestId, 'review_opening_limit', user.id, fingerprint],
    );
    await _event(user.id, 'review_opening_limit', requestId, {
      'maximumPaisa': maximumPaisa,
      'revision': grant.revision,
    });
  });
  Future<({int maximumPaisa, int revision})> _effect(
    String session,
    AccountOpeningCommand command,
  ) async {
    if ((await _rows('SELECT id FROM shop_configuration')).isEmpty)
      throw StateError('Shop setup required');
    final grant = await reviewedLimit(session);
    if (grant == null || command.amountPaisa > grant.maximumPaisa)
      throw AuthenticationFailure('Reviewed opening limit exceeded');
    final account = await _rows('SELECT * FROM money_accounts WHERE id=?', [
      command.accountId,
    ]);
    if (command.create) {
      if (account.isNotEmpty)
        throw StateError('Account identity already exists');
    } else {
      if (account.length != 1 ||
          account.single.read<String>('name') != command.name ||
          account.single.read<String>('kind') != command.kind ||
          account.single.read<int>('receive_enabled') !=
              (command.receiveEnabled ? 1 : 0)) {
        throw StateError('Account identity changed');
      }
    }
    if ((await _rows(
          'SELECT account_id FROM account_openings WHERE account_id=?',
          [command.accountId],
        )).isNotEmpty ||
        (await _rows('SELECT id FROM money_events WHERE account_id=?', [
          command.accountId,
        ])).isNotEmpty ||
        (await _rows('SELECT document_id FROM shifts WHERE cash_account_id=?', [
          command.accountId,
        ])).isNotEmpty) {
      throw StateError('Original opening must precede movements and shifts');
    }
    if ((await _rows(
      'SELECT account_id FROM money_account_metadata WHERE account_id=?',
      [command.accountId],
    )).isNotEmpty) {
      throw StateError('Original account metadata already recorded');
    }
    return grant;
  }

  Future<String?> committed(String session, AccountOpeningCommand command) =>
      auth.db.transaction(() async {
        final user = await _admin(session);
        return _committed(user.id, command);
      });
  String _cancelId(AccountOpeningCommand command) =>
      'cancel-opening-${_hash(command.requestId)}';
  Future<String?> _cancelled(
    String actor,
    AccountOpeningCommand command,
  ) async {
    final id = _cancelId(command);
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [id]);
    if (rows.isEmpty) return null;
    final events = await _rows(
      "SELECT detail FROM auth_events WHERE action='cancel_account_opening' AND target_id=?",
      [id],
    );
    if (events.length != 1) throw StateError('Cancellation provenance missing');
    final detail =
        jsonDecode(events.single.read<String>('detail'))
            as Map<String, dynamic>;
    final reason = detail['reason'] as String;
    if (rows.single.read<String>('action') != 'cancel_account_opening' ||
        rows.single.read<String>('target_id') != actor ||
        detail['payload'] != command.payload(actor) ||
        rows.single.read<String>('fingerprint') !=
            _hash(jsonEncode([command.payload(actor), reason]))) {
      throw StateError('Cancelled opening payload conflict');
    }
    return reason;
  }

  Future<bool> cancelled(String session, AccountOpeningCommand command) =>
      auth.db.transaction(() async {
        final user = await _admin(session);
        return await _cancelled(user.id, command) != null;
      });
  Future<void> cancel(
    String session,
    AccountOpeningCommand command,
    String reason,
  ) => auth.db.transaction(() async {
    final user = await _admin(session);
    if (reason.trim().isEmpty || reason.trim().length > 1000)
      throw ArgumentError('Cancellation reason required');
    if (await _committed(user.id, command) != null)
      throw StateError('A saved opening cannot be cancelled as a draft');
    final prior = await _cancelled(user.id, command);
    if (prior != null) {
      if (prior != reason.trim())
        throw StateError('Cancellation reason conflict');
      return;
    }
    final id = _cancelId(command);
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [
        id,
        'cancel_account_opening',
        user.id,
        _hash(jsonEncode([command.payload(user.id), reason.trim()])),
      ],
    );
    await _event(user.id, 'cancel_account_opening', id, {
      'payload': command.payload(user.id),
      'reason': reason.trim(),
    });
  });
  Future<String?> _committed(
    String actor,
    AccountOpeningCommand command,
  ) async {
    final rows = await _rows(
      'SELECT r.*,s.canonical_payload setup_payload FROM requests r LEFT JOIN account_setup_openings s ON s.document_id=r.result_id WHERE r.id=?',
      [command.requestId],
    );
    if (rows.isEmpty) return null;
    if (rows.single.readNullable<String>('setup_payload') !=
            command.payload(actor) ||
        rows.single.read<String>('canonical_payload') !=
            command.financialPayload(actor) ||
        rows.single.read<String>('result_id') !=
            'account_opening:${command.requestId}') {
      throw AuthenticationFailure('Opening request conflict');
    }
    return rows.single.read<String>('result_id');
  }

  Future<String> approve(
    String session,
    String pin,
    AccountOpeningCommand command,
  ) async {
    final actor = await _admin(session);
    final username = (await _rows(
      'SELECT username FROM auth_users WHERE id=?',
      [actor.id],
    )).single.read<String>('username');
    final challenge = await auth.login(username, pin);
    try {
      return await auth.db.transaction(() async {
        final user = await _admin(session);
        final approver = await _admin(challenge);
        if (user.id != approver.id) throw AuthenticationFailure();
        if (await _cancelled(user.id, command) != null)
          throw StateError('Opening draft was cancelled');
        await _effect(session, command);
        final state = (await _rows(
          'SELECT * FROM auth_state WHERE id=1',
        )).single;
        final token = secureHex(32);
        await auth.db.customStatement(
          'INSERT INTO auth_approvals VALUES (?,?,?,?,?,?,?,?,?,?,NULL)',
          [
            _hash(token),
            user.id,
            _hash(session),
            approver.id,
            command.requestId,
            'account_opening',
            command.payload(user.id),
            state.read<int>('financial_revision'),
            state.read<int>('security_revision'),
            await _now() + 30000,
          ],
        );
        await _event(user.id, 'approve_account_opening', command.requestId, {
          'effect': jsonDecode(command.payload(user.id)),
        });
        return token;
      });
    } finally {
      await auth.logout(challenge);
    }
  }

  Future<String> post(
    String session,
    AccountOpeningCommand command, {
    String? approval,
  }) async {
    final result = await auth.db.transaction(() async {
      final user = await _admin(session);
      final prior = await _committed(user.id, command);
      if (prior != null) return prior;
      if (await _cancelled(user.id, command) != null)
        throw StateError('Opening draft was cancelled');
      final grant = await _effect(session, command);
      if (approval == null)
        throw AuthenticationFailure('Fresh exact-effect PIN approval required');
      final hash = _hash(approval);
      final record = await _rows(
        'SELECT * FROM auth_approvals WHERE token_hash=?',
        [hash],
      );
      if (record.length != 1) throw AuthenticationFailure();
      final ticket = record.single;
      final state = (await _rows('SELECT * FROM auth_state WHERE id=1')).single;
      if (ticket.readNullable<String>('consumed_document_id') != null ||
          ticket.read<String>('actor_id') != user.id ||
          ticket.read<String>('approver_id') != user.id ||
          ticket.read<String>('actor_session_hash') != _hash(session) ||
          ticket.read<String>('request_id') != command.requestId ||
          ticket.read<String>('action') != 'account_opening' ||
          ticket.read<String>('payload') != command.payload(user.id) ||
          ticket.read<int>('financial_revision') !=
              state.read<int>('financial_revision') ||
          ticket.read<int>('security_revision') !=
              state.read<int>('security_revision') ||
          ticket.read<int>('expires_ms') <= await _now())
        throw AuthenticationFailure('Approval stale, expired or consumed');
      final id = 'account_opening:${command.requestId}';
      if (command.create) {
        await auth.db.customStatement(
          'INSERT INTO money_accounts VALUES (?,?,?,?)',
          [
            command.accountId,
            command.name,
            command.kind,
            command.receiveEnabled ? 1 : 0,
          ],
        );
      }
      await auth.db.customStatement(
        'INSERT INTO money_account_metadata VALUES (?,?,?,?,?)',
        [
          command.accountId,
          command.provider,
          user.id,
          command.requestId,
          await _now(),
        ],
      );
      fault?.call(AccountSetupBoundary.identity);
      final writer = PositiveStockWriter(
        auth.db,
        (actor, action, payload) async {
          final current = await _admin(session);
          if (actor != current.id ||
              action != 'account_opening' ||
              payload != command.financialPayload(current.id)) {
            throw AuthenticationFailure('Opening effect mismatch');
          }
          final live = (await _rows(
            'SELECT * FROM auth_state WHERE id=1',
          )).single;
          if (ticket.read<int>('expires_ms') <= await _now() ||
              ticket.read<int>('financial_revision') !=
                  live.read<int>('financial_revision') ||
              ticket.read<int>('security_revision') !=
                  live.read<int>('security_revision')) {
            throw AuthenticationFailure(
              'Opening approval expired or changed before consumption',
            );
          }
          await auth.db.customStatement(
            'UPDATE auth_approvals SET consumed_document_id=? WHERE token_hash=?',
            [id, hash],
          );
          fault?.call(AccountSetupBoundary.approval);
        },
        fault: (at) {
          final boundary = switch (at) {
            WriteBoundary.document => AccountSetupBoundary.document,
            WriteBoundary.ledger => AccountSetupBoundary.opening,
            WriteBoundary.audit => AccountSetupBoundary.audit,
            WriteBoundary.request => AccountSetupBoundary.request,
            _ => null,
          };
          if (boundary != null) fault?.call(boundary);
        },
      );
      await writer.accountOpening(
        requestId: command.requestId,
        actor: user.id,
        date: command.date,
        accountId: command.accountId,
        amountPaisa: command.amountPaisa,
        note: command.note,
      );
      await auth.db.customStatement(
        'INSERT INTO account_setup_openings VALUES (?,?,?,?,?,?,?,?,?,?,?)',
        [
          id,
          command.accountId,
          hash,
          command.note,
          command.name,
          command.kind,
          command.provider,
          command.receiveEnabled ? 1 : 0,
          grant.maximumPaisa,
          grant.revision,
          command.payload(user.id),
        ],
      );
      fault?.call(AccountSetupBoundary.source);
      await _event(user.id, 'account_setup_posted', id, {
        'requestId': command.requestId,
        'approvalHash': hash,
      });
      if ((await _rows(
        'SELECT * FROM account_setup_reconciliation',
      )).isNotEmpty)
        throw StateError('Opening reconciliation failed');
      fault?.call(AccountSetupBoundary.beforeCommit);
      return id;
    });
    fault?.call(AccountSetupBoundary.afterCommit);
    return result;
  }
}
