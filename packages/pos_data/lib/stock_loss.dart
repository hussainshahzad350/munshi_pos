import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'authentication.dart';
import 'credentials.dart';
import 'positive_stock.dart';

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

class StockLossInput {
  final String requestId, productId, quantityText, unit, date, reason, note;
  StockLossInput(
    this.requestId,
    this.productId,
    this.quantityText,
    this.unit,
    this.date,
    this.reason,
    String note,
  ) : note = note.trim() {
    final parsed = DateTime.tryParse(date);
    if (!RegExp(r'^stock-loss-[a-f0-9]{32}$').hasMatch(requestId) ||
        productId.isEmpty ||
        quantity(quantityText, unit) <= 0 ||
        !['damaged', 'spoiled', 'missing'].contains(reason) ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != date ||
        this.note.isEmpty ||
        this.note.length > 1000 ||
        this.note.contains(RegExp(r'[\x00-\x1f\x7f]')))
      throw ArgumentError(
        'Exact loss quantity, unit, date, reason and note required',
      );
  }
  Map<String, Object> get values => {
    'requestId': requestId,
    'productId': productId,
    'quantity': quantityText,
    'unit': unit,
    'date': date,
    'reason': reason,
    'note': note,
  };
  factory StockLossInput.read(Map<String, dynamic> v) => StockLossInput(
    v['requestId'] as String,
    v['productId'] as String,
    v['quantity'] as String,
    v['unit'] as String,
    v['date'] as String,
    v['reason'] as String,
    v['note'] as String,
  );
}

class StockLossCommand {
  final StockLossInput input;
  final String name, baseUnit;
  final int expectedQuantityBase, expectedValuePaisa, movementCount;
  StockLossCommand(
    this.input,
    this.name,
    this.baseUnit,
    this.expectedQuantityBase,
    this.expectedValuePaisa,
    this.movementCount,
  ) {
    bounded(expectedQuantityBase, maxQuantity);
    bounded(expectedValuePaisa, maxAmount);
    if (!switch (baseUnit) {
          'pc' => ['pc'],
          'g' => ['g', 'kg'],
          'ml' => ['ml', 'L'],
          _ => <String>[],
        }.contains(unit) ||
        movementCount < 1)
      throw ArgumentError('Invalid loss stock snapshot');
    valuePaisa; // Validate exact supported removal before persisting a review.
  }
  String get requestId => input.requestId;
  String get productId => input.productId;
  String get quantityText => input.quantityText;
  String get unit => input.unit;
  String get date => input.date;
  String get reason => input.reason;
  String get note => input.note;
  int get quantityBase => quantity(quantityText, unit);
  int get valuePaisa =>
      removalCost(expectedQuantityBase, expectedValuePaisa, quantityBase);
  Map<String, Object> get values => {
    'input': input.values,
    'name': name,
    'baseUnit': baseUnit,
    'expectedQuantityBase': expectedQuantityBase,
    'expectedValuePaisa': expectedValuePaisa,
    'movementCount': movementCount,
  };
  factory StockLossCommand.read(Map<String, dynamic> v) => StockLossCommand(
    StockLossInput.read(v['input'] as Map<String, dynamic>),
    v['name'] as String,
    v['baseUnit'] as String,
    v['expectedQuantityBase'] as int,
    v['expectedValuePaisa'] as int,
    v['movementCount'] as int,
  );
  int get remainingQuantityBase => expectedQuantityBase - quantityBase;
  int get remainingValuePaisa => expectedValuePaisa - valuePaisa;
  String payload(String actor) => jsonEncode([actor, values]);
  String financialPayload(String actor) =>
      jsonEncode(['stock_loss', actor, date, productId, quantityBase, reason]);
}

class PendingStockLoss {
  final StockLossCommand command;
  final bool saved;
  const PendingStockLoss(this.command, this.saved);
}

enum StockLossBoundary {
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
/// security request/audit records plus the canonical stock-loss source.
class StockLosses {
  final Authentication auth;
  final void Function(StockLossBoundary)? fault;
  StockLosses(this.auth, {this.fault});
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
        "SELECT role,max_paisa FROM auth_grants WHERE action='stock_loss' AND role IN ('admin','manager')",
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
      if (prior.single.read<String>('action') != 'stock_loss_limit' ||
          prior.single.read<String>('target_id') != actor.id ||
          prior.single.read<String>('fingerprint') != fingerprint)
        throw StateError('Limit request conflict');
      return;
    }
    await auth.db.customStatement(
      "INSERT INTO auth_grants VALUES (?,'stock_loss',?,?,1) ON CONFLICT(role,action) DO UPDATE SET max_paisa=excluded.max_paisa,reviewed_by=excluded.reviewed_by,revision=auth_grants.revision+1",
      [role, maximumPaisa, actor.id],
    );
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [requestId, 'stock_loss_limit', actor.id, fingerprint],
    );
    await _event(actor.id, 'stock_loss_limit', requestId, {
      'role': role,
      'maximumPaisa': maximumPaisa,
    });
  });
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    StockLossCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final r = rows.single;
    if (r.read<String>('action') != action ||
        r.read<String>('target_id') != actor ||
        r.read<String>('fingerprint') != _hash(command.payload(actor)))
      throw StateError('Loss request conflict');
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    StockLossCommand command,
  ) async {
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [key, action, actor, _hash(command.payload(actor))],
    );
    await _event(actor, action, key, command.values);
  }

  Future<bool> _saved(String actor, StockLossCommand c) async {
    if (!await _recorded('${c.requestId}:save', 'stock_loss_saved', actor, c))
      return false;
    final r = (await _rows('SELECT * FROM requests WHERE id=?', [
      c.requestId,
    ])).single;
    if (r.read<String>('result_id') != 'stock_loss:${c.requestId}' ||
        r.read<String>('canonical_payload') != c.financialPayload(actor))
      throw StateError('Loss financial source conflict');
    final a = await _rows(
      "SELECT * FROM auth_approvals WHERE consumed_document_id=? AND action='stock_loss'",
      [r.read<String>('result_id')],
    );
    if (a.length != 1 ||
        a.single.read<String>('actor_id') != actor ||
        a.single.read<String>('approver_id') != actor ||
        a.single.read<String>('payload') != c.payload(actor))
      throw StateError('Loss approval evidence conflict');
    final source = (await _rows(
      'SELECT * FROM stock_losses WHERE document_id=?',
      [r.read<String>('result_id')],
    )).single;
    if (source.read<String>('product_id') != c.productId ||
        source.read<int>('quantity_base') != c.quantityBase ||
        source.read<int>('cost_paisa') != c.valuePaisa ||
        source.read<String>('unit') != c.baseUnit ||
        source.read<String>('reason') != c.reason)
      throw StateError('Loss source mismatch');
    return true;
  }

  Future<PendingStockLoss?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.actor_id=r.target_id AND e.action=r.action WHERE r.action='stock_loss_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='stock_loss_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint)",
      [actor],
    );
    if (rows.isEmpty) return null;
    final c = StockLossCommand.read(
      jsonDecode(rows.single.read<String>('detail')) as Map<String, dynamic>,
    );
    if (!await _recorded(c.requestId, 'stock_loss_draft', actor, c))
      throw StateError('Invalid draft');
    return PendingStockLoss(c, await _saved(actor, c));
  }

  Future<PendingStockLoss?> pending(String session) =>
      auth.db.transaction(() async => _pending((await _actor(session)).id));
  Future<void> _effect(String session, StockLossCommand c) async {
    final actor = await _actor(session);
    final grant = await _rows(
      "SELECT max_paisa FROM auth_grants WHERE role=? AND action='stock_loss'",
      [actor.role],
    );
    if (grant.isEmpty || c.valuePaisa > grant.single.read<int>('max_paisa'))
      throw AuthenticationFailure('Reviewed loss limit required or exceeded');
    final product = (await _rows('SELECT * FROM products WHERE id=?', [
      c.productId,
    ])).single;
    if (product.read<String>('name') != c.name ||
        product.read<String>('base_unit') != c.baseUnit)
      throw StateError('Product changed since review');
    final snapshot = await _stock(c.productId);
    if (snapshot.$1 != c.expectedQuantityBase ||
        snapshot.$2 != c.expectedValuePaisa ||
        snapshot.$3 != c.movementCount)
      throw StateError('Stock changed since loss review');
  }

  Future<(int, int, int)> _stock(String productId) async {
    if ((await _rows('SELECT * FROM stock_reconciliation WHERE product_id=?', [
      productId,
    ])).isNotEmpty)
      throw StateError('Stock reconciliation required');
    final stock = (await _rows(
      "SELECT quantity_base,value_paisa FROM stock_balances WHERE product_id=? AND bucket='saleable'",
      [productId],
    )).single;
    final count = (await _rows(
      'SELECT count(*) n FROM stock_movements WHERE product_id=?',
      [productId],
    )).single.read<int>('n');
    return (
      stock.read<int>('quantity_base'),
      stock.read<int>('value_paisa'),
      count,
    );
  }

  Future<StockLossCommand> prepare(String session, StockLossInput input) async {
    final result = await auth.db.transaction(() async {
      final actor = await _actor(session),
          pending = await _pending((await _actor(session)).id);
      if (pending != null) {
        if (jsonEncode(pending.command.input.values) !=
            jsonEncode(input.values))
          throw StateError('Resolve the existing loss first');
        return pending.command;
      }
      if ((await _rows('SELECT id FROM auth_requests WHERE id=?', [
        input.requestId,
      ])).isNotEmpty)
        throw StateError('Closed or conflicting loss request');
      final product = (await _rows('SELECT * FROM products WHERE id=?', [
        input.productId,
      ])).single;
      final snapshot = await _stock(input.productId);
      final c = StockLossCommand(
        input,
        product.read<String>('name'),
        product.read<String>('base_unit'),
        snapshot.$1,
        snapshot.$2,
        snapshot.$3,
      );
      await _effect(session, c);
      await _record(c.requestId, 'stock_loss_draft', actor.id, c);
      return c;
    });
    fault?.call(StockLossBoundary.staged);
    return result;
  }

  Future<void> _draft(String actor, StockLossCommand c) async {
    if (!await _recorded(c.requestId, 'stock_loss_draft', actor, c) ||
        await _recorded(
          '${c.requestId}:dismiss',
          'stock_loss_dismiss',
          actor,
          c,
        ))
      throw StateError('Loss draft unavailable');
  }

  Future<String> approve(String session, String pin, StockLossCommand c) async {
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
        if (await _saved(user.id, c)) throw StateError('Loss already saved');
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
            'stock_loss',
            c.payload(user.id),
            state.read<int>('financial_revision'),
            state.read<int>('security_revision'),
            await _now() + 30000,
          ],
        );
        await _event(user.id, 'approve_stock_loss', c.requestId, c.values);
        return token;
      });
    } finally {
      await auth.logout(challenge);
    }
  }

  Future<String> post(
    String session,
    StockLossCommand c, {
    String? approval,
  }) async {
    final result = await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _saved(actor.id, c)) return 'stock_loss:${c.requestId}';
      await _draft(actor.id, c);
      await _effect(session, c);
      if (approval == null)
        throw AuthenticationFailure('Fresh PIN approval required');
      final ticket = (await _rows(
        'SELECT * FROM auth_approvals WHERE token_hash=?',
        [_hash(approval)],
      )).single;
      final id = 'stock_loss:${c.requestId}';
      final writer = PositiveStockWriter(
        auth.db,
        (who, action, payload) async {
          final live = await _actor(session);
          final state = (await _rows('SELECT * FROM auth_state')).single;
          if (live.id != who ||
              who != actor.id ||
              action != 'stock_loss' ||
              payload != c.financialPayload(actor.id) ||
              ticket.readNullable<String>('consumed_document_id') != null ||
              ticket.read<String>('actor_id') != actor.id ||
              ticket.read<String>('approver_id') != actor.id ||
              ticket.read<String>('actor_session_hash') != _hash(session) ||
              ticket.read<String>('request_id') != c.requestId ||
              ticket.read<String>('action') != 'stock_loss' ||
              ticket.read<String>('payload') != c.payload(actor.id) ||
              ticket.read<int>('financial_revision') !=
                  state.read<int>('financial_revision') ||
              ticket.read<int>('security_revision') !=
                  state.read<int>('security_revision') ||
              ticket.read<int>('expires_ms') <= await _now())
            throw AuthenticationFailure(
              'Loss approval stale, expired or consumed',
            );
          await auth.db.customStatement(
            'UPDATE auth_approvals SET consumed_document_id=? WHERE token_hash=?',
            [id, _hash(approval)],
          );
          fault?.call(StockLossBoundary.approval);
        },
        fault: (at) {
          final point = switch (at) {
            WriteBoundary.document => StockLossBoundary.document,
            WriteBoundary.stock => StockLossBoundary.ledger,
            WriteBoundary.audit => StockLossBoundary.audit,
            WriteBoundary.request => StockLossBoundary.request,
            _ => null,
          };
          if (point != null) fault?.call(point);
        },
      );
      await writer.loseStock(
        requestId: c.requestId,
        actor: actor.id,
        date: c.date,
        productId: c.productId,
        quantityBase: c.quantityBase,
        reason: c.reason,
      );
      await _record('${c.requestId}:save', 'stock_loss_saved', actor.id, c);
      final grant = (await _rows(
        "SELECT max_paisa,revision FROM auth_grants WHERE role=? AND action='stock_loss'",
        [actor.role],
      )).single;
      await _event(actor.id, 'stock_loss_policy', id, {
        'role': actor.role,
        'maximumPaisa': grant.read<int>('max_paisa'),
        'revision': grant.read<int>('revision'),
        'approvalHash': _hash(approval),
      });
      fault?.call(StockLossBoundary.source);
      if (!await _saved(actor.id, c) ||
          (await _rows(
            'SELECT * FROM stock_reconciliation WHERE product_id=?',
            [c.productId],
          )).isNotEmpty)
        throw StateError('Loss source reconciliation failed');
      fault?.call(StockLossBoundary.beforeCommit);
      return id;
    });
    fault?.call(StockLossBoundary.afterCommit);
    return result;
  }

  Future<void> dismiss(
    String session,
    StockLossCommand c, {
    required bool saved,
  }) => auth.db.transaction(() async {
    final actor = await _actor(session);
    if (await _recorded(
      '${c.requestId}:dismiss',
      'stock_loss_dismiss',
      actor.id,
      c,
    ))
      return;
    await _draft(actor.id, c);
    if (await _saved(actor.id, c) != saved)
      throw StateError('Review the saved result before acknowledgement');
    await _record('${c.requestId}:dismiss', 'stock_loss_dismiss', actor.id, c);
  });
}
