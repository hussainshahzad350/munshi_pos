import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'authentication.dart';
import 'credentials.dart';
import 'positive_stock.dart';

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

class StockOpeningCommand {
  final String requestId,
      productId,
      name,
      baseUnit,
      quantityText,
      unit,
      date,
      note;
  final int valuePaisa;
  StockOpeningCommand(
    this.requestId,
    this.productId,
    this.name,
    this.baseUnit,
    this.quantityText,
    this.unit,
    this.valuePaisa,
    this.date,
    String note,
  ) : note = note.trim() {
    final parsed = DateTime.tryParse(date);
    if (!RegExp(r'^stock-opening-[a-f0-9]{32}$').hasMatch(requestId) ||
        productId.isEmpty ||
        name.isEmpty ||
        !['pc', 'g', 'ml'].contains(baseUnit) ||
        !switch (baseUnit) {
          'pc' => ['pc'],
          'g' => ['g', 'kg'],
          _ => ['ml', 'L'],
        }.contains(unit) ||
        quantityBase <= 0 ||
        valuePaisa < 0 ||
        valuePaisa > maxAmount ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != date ||
        this.note.isEmpty ||
        this.note.length > 1000 ||
        this.note.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      throw ArgumentError(
        'Explicit quantity, unit, evidenced cost, date and note required',
      );
    }
  }
  int get quantityBase => quantity(quantityText, unit);
  Map<String, Object> get values => {
    'requestId': requestId,
    'productId': productId,
    'name': name,
    'baseUnit': baseUnit,
    'quantity': quantityText,
    'unit': unit,
    'valuePaisa': valuePaisa,
    'date': date,
    'note': note,
  };
  factory StockOpeningCommand.read(Map<String, dynamic> v) =>
      StockOpeningCommand(
        v['requestId'] as String,
        v['productId'] as String,
        v['name'] as String,
        v['baseUnit'] as String,
        v['quantity'] as String,
        v['unit'] as String,
        v['valuePaisa'] as int,
        v['date'] as String,
        v['note'] as String,
      );
  String payload(String actor) => jsonEncode([actor, values]);
  String financialPayload(String actor) => jsonEncode([
    'stock_opening',
    actor,
    date,
    productId,
    quantityBase,
    valuePaisa,
  ]);
}

class PendingStockOpening {
  final StockOpeningCommand command;
  final bool saved;
  const PendingStockOpening(this.command, this.saved);
}

enum StockOpeningBoundary {
  staged,
  approval,
  document,
  ledger,
  audit,
  request,
  source,
  beforeCommit,
  afterCommit,
}

/// No default caps and no automatic draft replay. Uses existing immutable
/// security request/audit records plus the canonical original-stock source.
class StockOpenings {
  final Authentication auth;
  final void Function(StockOpeningBoundary)? fault;
  StockOpenings(this.auth, {this.fault});
  Future<List<QueryRow>> _rows(String sql, [List<Object> args = const []]) =>
      auth.db
          .customSelect(
            sql,
            variables: [
              for (final v in args)
                if (v is int)
                  Variable<int>(v)
                else
                  Variable<String>(v as String),
            ],
          )
          .get();
  Future<({String id, String name, String role})> _actor(String session) async {
    final user = await auth.current(session);
    if (!['admin', 'manager'].contains(user.role))
      throw AuthenticationFailure();
    return user;
  }

  Future<int> _now() async => (await _rows(
    'SELECT clock_highwater_ms n FROM auth_state',
  )).single.read<int>('n');
  Future<void> _event(
    String actor,
    String action,
    String target,
    Object detail,
  ) async => auth.db.customStatement(
    'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
    [await _now(), actor, action, target, jsonEncode(detail)],
  );
  Future<Map<String, int>> limits(
    String session,
  ) => auth.db.transaction(() async {
    await _actor(session);
    return {
      for (final r in await _rows(
        "SELECT role,max_paisa FROM auth_grants WHERE action='stock_opening' AND role IN ('admin','manager')",
      ))
        r.read<String>('role'): r.read<int>('max_paisa'),
    };
  });
  Future<void> reviewLimit(
    String session,
    String requestId,
    String role,
    int maximumPaisa,
  ) => auth.db.transaction(() async {
    final actor = await _actor(session);
    if (actor.role != 'admin') throw AuthenticationFailure();
    bounded(maximumPaisa, maxAmount);
    if (!['admin', 'manager'].contains(role) ||
        maximumPaisa < 0 ||
        requestId.isEmpty)
      throw ArgumentError('Invalid reviewed limit');
    final fingerprint = _hash(jsonEncode([actor.id, role, maximumPaisa]));
    final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
      requestId,
    ]);
    if (prior.isNotEmpty) {
      if (prior.single.read<String>('action') != 'stock_opening_limit' ||
          prior.single.read<String>('target_id') != actor.id ||
          prior.single.read<String>('fingerprint') != fingerprint)
        throw StateError('Limit request conflict');
      return;
    }
    await auth.db.customStatement(
      "INSERT INTO auth_grants VALUES (?,'stock_opening',?,?,1) ON CONFLICT(role,action) DO UPDATE SET max_paisa=excluded.max_paisa,reviewed_by=excluded.reviewed_by,revision=auth_grants.revision+1",
      [role, maximumPaisa, actor.id],
    );
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [requestId, 'stock_opening_limit', actor.id, fingerprint],
    );
    await _event(actor.id, 'stock_opening_limit', requestId, {
      'role': role,
      'maximumPaisa': maximumPaisa,
    });
  });
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    StockOpeningCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final r = rows.single;
    if (r.read<String>('action') != action ||
        r.read<String>('target_id') != actor ||
        r.read<String>('fingerprint') != _hash(command.payload(actor)))
      throw StateError('Opening request conflict');
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    StockOpeningCommand command,
  ) async {
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [key, action, actor, _hash(command.payload(actor))],
    );
    await _event(actor, action, key, command.values);
  }

  Future<bool> _saved(String actor, StockOpeningCommand c) async {
    if (!await _recorded(
      '${c.requestId}:save',
      'stock_opening_saved',
      actor,
      c,
    ))
      return false;
    final r = (await _rows('SELECT * FROM requests WHERE id=?', [
      c.requestId,
    ])).single;
    if (r.read<String>('result_id') != 'stock_opening:${c.requestId}' ||
        r.read<String>('canonical_payload') != c.financialPayload(actor))
      throw StateError('Opening financial source conflict');
    final a = await _rows(
      "SELECT * FROM auth_approvals WHERE consumed_document_id=? AND action='stock_opening'",
      [r.read<String>('result_id')],
    );
    if (a.length != 1 ||
        a.single.read<String>('actor_id') != actor ||
        a.single.read<String>('approver_id') != actor ||
        a.single.read<String>('payload') != c.payload(actor))
      throw StateError('Opening approval evidence conflict');
    return true;
  }

  Future<PendingStockOpening?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.actor_id=r.target_id AND e.action=r.action WHERE r.action='stock_opening_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='stock_opening_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint)",
      [actor],
    );
    if (rows.isEmpty) return null;
    final c = StockOpeningCommand.read(
      jsonDecode(rows.single.read<String>('detail')) as Map<String, dynamic>,
    );
    if (!await _recorded(c.requestId, 'stock_opening_draft', actor, c))
      throw StateError('Invalid draft');
    return PendingStockOpening(c, await _saved(actor, c));
  }

  Future<PendingStockOpening?> pending(String session) =>
      auth.db.transaction(() async => _pending((await _actor(session)).id));
  Future<void> _effect(String session, StockOpeningCommand c) async {
    final actor = await _actor(session);
    final grant = await _rows(
      "SELECT max_paisa FROM auth_grants WHERE role=? AND action='stock_opening'",
      [actor.role],
    );
    if (grant.isEmpty || c.valuePaisa > grant.single.read<int>('max_paisa'))
      throw AuthenticationFailure(
        'Reviewed opening limit required or exceeded',
      );
    final product = (await _rows('SELECT * FROM products WHERE id=?', [
      c.productId,
    ])).single;
    if (product.read<String>('name') != c.name ||
        product.read<String>('base_unit') != c.baseUnit)
      throw StateError('Product changed since review');
    if ((await _rows(
      'SELECT id FROM stock_movements WHERE product_id=? LIMIT 1',
      [c.productId],
    )).isNotEmpty)
      throw StateError('Original opening must precede movements');
    if ((await _rows('SELECT * FROM stock_reconciliation WHERE product_id=?', [
      c.productId,
    ])).isNotEmpty)
      throw StateError('Stock reconciliation required');
  }

  Future<void> stage(String session, StockOpeningCommand c) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _recorded(c.requestId, 'stock_opening_draft', actor.id, c)) {
        if (await _recorded(
          '${c.requestId}:dismiss',
          'stock_opening_dismiss',
          actor.id,
          c,
        ))
          throw StateError('Closed draft');
        return;
      }
      if (await _pending(actor.id) != null)
        throw StateError('Resolve existing opening first');
      await _effect(session, c);
      await _record(c.requestId, 'stock_opening_draft', actor.id, c);
    });
    fault?.call(StockOpeningBoundary.staged);
  }

  Future<void> _draft(String actor, StockOpeningCommand c) async {
    if (!await _recorded(c.requestId, 'stock_opening_draft', actor, c) ||
        await _recorded(
          '${c.requestId}:dismiss',
          'stock_opening_dismiss',
          actor,
          c,
        ))
      throw StateError('Opening draft unavailable');
  }

  Future<String> approve(
    String session,
    String pin,
    StockOpeningCommand c,
  ) async {
    final actor = await _actor(session);
    final username = (await _rows(
      'SELECT username FROM auth_users WHERE id=?',
      [actor.id],
    )).single.read<String>('username');
    final challenge = await auth.login(username, pin);
    try {
      return await auth.db.transaction(() async {
        final user = await _actor(session), approver = await _actor(challenge);
        if (user.id != approver.id) throw AuthenticationFailure();
        await _draft(user.id, c);
        if (await _saved(user.id, c)) throw StateError('Opening already saved');
        await _effect(session, c);
        final state = (await _rows('SELECT * FROM auth_state')).single;
        final token = secureHex(32);
        await auth.db.customStatement(
          'INSERT INTO auth_approvals VALUES (?,?,?,?,?,?,?,?,?,?,NULL)',
          [
            _hash(token),
            user.id,
            _hash(session),
            user.id,
            c.requestId,
            'stock_opening',
            c.payload(user.id),
            state.read<int>('financial_revision'),
            state.read<int>('security_revision'),
            await _now() + 30000,
          ],
        );
        await _event(user.id, 'approve_stock_opening', c.requestId, c.values);
        return token;
      });
    } finally {
      await auth.logout(challenge);
    }
  }

  Future<String> post(
    String session,
    StockOpeningCommand c, {
    String? approval,
  }) async {
    final result = await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _saved(actor.id, c)) return 'stock_opening:${c.requestId}';
      await _draft(actor.id, c);
      await _effect(session, c);
      if (approval == null)
        throw AuthenticationFailure('Fresh PIN approval required');
      final ticket = (await _rows(
        'SELECT * FROM auth_approvals WHERE token_hash=?',
        [_hash(approval)],
      )).single;
      final id = 'stock_opening:${c.requestId}';
      final writer = PositiveStockWriter(
        auth.db,
        (who, action, payload) async {
          final live = await _actor(session);
          final state = (await _rows('SELECT * FROM auth_state')).single;
          if (live.id != who ||
              who != actor.id ||
              action != 'stock_opening' ||
              payload != c.financialPayload(actor.id) ||
              ticket.readNullable<String>('consumed_document_id') != null ||
              ticket.read<String>('actor_id') != actor.id ||
              ticket.read<String>('approver_id') != actor.id ||
              ticket.read<String>('actor_session_hash') != _hash(session) ||
              ticket.read<String>('request_id') != c.requestId ||
              ticket.read<String>('action') != 'stock_opening' ||
              ticket.read<String>('payload') != c.payload(actor.id) ||
              ticket.read<int>('financial_revision') !=
                  state.read<int>('financial_revision') ||
              ticket.read<int>('security_revision') !=
                  state.read<int>('security_revision') ||
              ticket.read<int>('expires_ms') <= await _now())
            throw AuthenticationFailure(
              'Opening approval stale, expired or consumed',
            );
          await auth.db.customStatement(
            'UPDATE auth_approvals SET consumed_document_id=? WHERE token_hash=?',
            [id, _hash(approval)],
          );
          fault?.call(StockOpeningBoundary.approval);
        },
        fault: (at) {
          final point = switch (at) {
            WriteBoundary.document => StockOpeningBoundary.document,
            WriteBoundary.stock => StockOpeningBoundary.ledger,
            WriteBoundary.audit => StockOpeningBoundary.audit,
            WriteBoundary.request => StockOpeningBoundary.request,
            _ => null,
          };
          if (point != null) fault?.call(point);
        },
      );
      await writer.openingStock(
        requestId: c.requestId,
        actor: actor.id,
        date: c.date,
        productId: c.productId,
        quantityBase: c.quantityBase,
        valuePaisa: c.valuePaisa,
      );
      await _record('${c.requestId}:save', 'stock_opening_saved', actor.id, c);
      final grant = (await _rows(
        "SELECT max_paisa,revision FROM auth_grants WHERE role=? AND action='stock_opening'",
        [actor.role],
      )).single;
      await _event(actor.id, 'stock_opening_policy', id, {
        'role': actor.role,
        'maximumPaisa': grant.read<int>('max_paisa'),
        'revision': grant.read<int>('revision'),
        'approvalHash': _hash(approval),
      });
      fault?.call(StockOpeningBoundary.source);
      if (!await _saved(actor.id, c) ||
          (await _rows(
            'SELECT * FROM stock_reconciliation WHERE product_id=?',
            [c.productId],
          )).isNotEmpty)
        throw StateError('Opening source reconciliation failed');
      fault?.call(StockOpeningBoundary.beforeCommit);
      return id;
    });
    fault?.call(StockOpeningBoundary.afterCommit);
    return result;
  }

  Future<void> dismiss(
    String session,
    StockOpeningCommand c, {
    required bool saved,
  }) => auth.db.transaction(() async {
    final actor = await _actor(session);
    if (await _recorded(
      '${c.requestId}:dismiss',
      'stock_opening_dismiss',
      actor.id,
      c,
    ))
      return;
    await _draft(actor.id, c);
    if (await _saved(actor.id, c) != saved)
      throw StateError('Review the saved result before acknowledgement');
    await _record(
      '${c.requestId}:dismiss',
      'stock_opening_dismiss',
      actor.id,
      c,
    );
  });
}
