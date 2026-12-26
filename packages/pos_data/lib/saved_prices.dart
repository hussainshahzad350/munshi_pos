import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:pos_core/saved_price.dart';
import 'authentication.dart';

class PriceCommand {
  final String requestId, productId, unit, reason;
  final int ratePaisa, expectedRevision;
  PriceCommand(
    this.requestId,
    this.productId,
    this.ratePaisa,
    this.unit,
    String reason,
    this.expectedRevision,
  ) : reason = reason.trim() {
    if (!RegExp(r'^price-[a-f0-9]{32}$').hasMatch(requestId) ||
        productId.isEmpty ||
        expectedRevision < 0 ||
        this.reason.isEmpty ||
        this.reason.length > 500 ||
        this.reason.contains(RegExp(r'[\x00-\x1f\x7f]')))
      throw ArgumentError('Invalid price review');
    SavedPriceRate(ratePaisa, unit);
  }
  Map<String, Object> get json => {
    'requestId': requestId,
    'productId': productId,
    'ratePaisa': ratePaisa,
    'unit': unit,
    'reason': reason,
    'expectedRevision': expectedRevision,
  };
  factory PriceCommand.read(Map<String, dynamic> json) => PriceCommand(
    json['requestId'] as String,
    json['productId'] as String,
    json['ratePaisa'] as int,
    json['unit'] as String,
    json['reason'] as String,
    json['expectedRevision'] as int,
  );
}

class PriceEntry {
  final String requestId,
      productId,
      productName,
      baseUnit,
      unit,
      actorId,
      reason;
  final String? oldUnit;
  final int revision, ratePaisa, enteredMs;
  final int? oldRatePaisa;
  const PriceEntry(
    this.requestId,
    this.productId,
    this.productName,
    this.baseUnit,
    this.revision,
    this.oldRatePaisa,
    this.oldUnit,
    this.ratePaisa,
    this.unit,
    this.actorId,
    this.reason,
    this.enteredMs,
  );
  factory PriceEntry.row(QueryRow row) => PriceEntry(
    row.read<String>('request_id'),
    row.read<String>('product_id'),
    row.read<String>('product_name'),
    row.read<String>('product_base_unit'),
    row.read<int>('revision'),
    row.readNullable<int>('old_rate_paisa'),
    row.readNullable<String>('old_unit'),
    row.read<int>('rate_paisa'),
    row.read<String>('unit'),
    row.read<String>('actor_id'),
    row.read<String>('reason'),
    row.read<int>('entered_ms'),
  );
}

class PriceReview {
  final PriceCommand command;
  final String productName, baseUnit;
  final PriceEntry? previous;
  final bool saved;
  const PriceReview(
    this.command,
    this.productName,
    this.baseUnit,
    this.previous,
    this.saved,
  );
}

enum PriceBoundary {
  staged,
  history,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

/// E-14: future saved selling prices only; never posts money or changes COGS.
class SavedPrices {
  final Authentication auth;
  final void Function(PriceBoundary)? fault;
  SavedPrices(this.auth, {this.fault}) {
    if (auth.db.schemaVersion < 12)
      throw StateError('Saved-price schema required');
  }
  Future<List<QueryRow>> _rows(String sql, [List<Object?> args = const []]) =>
      auth.db
          .customSelect(
            sql,
            variables: [
              for (final arg in args)
                arg is int
                    ? Variable<int>(arg)
                    : Variable<String>(arg as String?),
            ],
          )
          .get();
  Future<String> _actor(String session) async {
    final actor = await auth.current(session);
    if (!['admin', 'manager'].contains(actor.role))
      throw AuthenticationFailure();
    return actor.id;
  }

  String _hash(String actor, PriceCommand command) =>
      sha256.convert(utf8.encode(jsonEncode([actor, command.json]))).toString();
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    PriceCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final row = rows.single;
    if (row.read<String>('action') != action ||
        row.read<String>('target_id') != actor ||
        row.read<String>('fingerprint') != _hash(actor, command))
      throw StateError('Price request conflict');
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    PriceCommand command,
    Object detail,
  ) async {
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [key, action, actor, _hash(actor, command)],
    );
    fault?.call(PriceBoundary.request);
    final now = (await _rows(
      'SELECT clock_highwater_ms n FROM auth_state',
    )).single.read<int>('n');
    await auth.db.customStatement(
      'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
      [now, actor, action, key, jsonEncode(detail)],
    );
    fault?.call(PriceBoundary.audit);
  }

  Future<PriceEntry?> _current(String productId) async {
    final rows = await _rows(
      'SELECT * FROM current_product_prices WHERE product_id=?',
      [productId],
    );
    return rows.isEmpty ? null : PriceEntry.row(rows.single);
  }

  Future<PriceEntry?> current(String session, String productId) =>
      auth.db.transaction(() async {
        await auth.current(session);
        return _current(productId);
      });
  Future<({String name, String baseUnit})> identity(
    String session,
    String productId,
  ) => auth.db.transaction(() async {
    await auth.current(session);
    final product = (await _rows(
      'SELECT name,base_unit FROM products WHERE id=?',
      [productId],
    )).single;
    return (
      name: product.read<String>('name'),
      baseUnit: product.read<String>('base_unit'),
    );
  });
  Future<List<PriceEntry>> history(
    String session,
    String productId,
  ) => auth.db.transaction(() async {
    await _actor(session);
    return List.unmodifiable([
      for (final row in await _rows(
        'SELECT * FROM product_price_changes WHERE product_id=? ORDER BY revision DESC',
        [productId],
      ))
        PriceEntry.row(row),
    ]);
  });
  Future<PriceReview?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action='price_draft' AND e.actor_id=r.target_id "
      "WHERE r.action='price_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='price_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint)",
      [actor],
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Ambiguous price review');
    final data =
        jsonDecode(rows.single.read<String>('detail')) as Map<String, dynamic>;
    final command = PriceCommand.read(data['command'] as Map<String, dynamic>);
    await _recorded(command.requestId, 'price_draft', actor, command);
    final oldId = data['previousRequestId'] as String?;
    final previous = oldId == null
        ? null
        : PriceEntry.row(
            (await _rows(
              'SELECT * FROM product_price_changes WHERE request_id=?',
              [oldId],
            )).single,
          );
    return PriceReview(
      command,
      data['productName'] as String,
      data['baseUnit'] as String,
      previous,
      await _recorded(
        '${command.requestId}:save',
        'saved_price',
        actor,
        command,
      ),
    );
  }

  Future<PriceReview?> pending(String session) =>
      auth.db.transaction(() async => _pending(await _actor(session)));
  Future<void> stage(String session, PriceCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _recorded(command.requestId, 'price_draft', actor, command)) {
        if (await _recorded(
          '${command.requestId}:dismiss',
          'price_dismiss',
          actor,
          command,
        ))
          throw StateError('Review closed');
        return;
      }
      if (await _pending(actor) != null)
        throw StateError('Resolve previous price review');
      final product = (await _rows(
        'SELECT name,base_unit FROM products WHERE id=?',
        [command.productId],
      )).single;
      SavedPriceRate(
        command.ratePaisa,
        command.unit,
      ).requireBase(product.read<String>('base_unit'));
      final previous = await _current(command.productId);
      if ((previous?.revision ?? 0) != command.expectedRevision)
        throw StateError('Price changed; review again');
      if (previous?.ratePaisa == command.ratePaisa &&
          previous?.unit == command.unit)
        throw ArgumentError('No price change');
      await _record(command.requestId, 'price_draft', actor, command, {
        'command': command.json,
        'productName': product.read<String>('name'),
        'baseUnit': product.read<String>('base_unit'),
        'previousRequestId': previous?.requestId,
      });
    });
    fault?.call(PriceBoundary.staged);
  }

  Future<void> apply(String session, PriceCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (!await _recorded(command.requestId, 'price_draft', actor, command))
        throw StateError('Review required');
      if (await _recorded(
        '${command.requestId}:save',
        'saved_price',
        actor,
        command,
      ))
        return;
      if (await _recorded(
        '${command.requestId}:dismiss',
        'price_dismiss',
        actor,
        command,
      ))
        throw StateError('Cancelled review');
      final review = (await _pending(actor))!,
          previous = await _current(command.productId);
      final product = (await _rows(
        'SELECT name,base_unit FROM products WHERE id=?',
        [command.productId],
      )).single;
      if (product.read<String>('name') != review.productName ||
          product.read<String>('base_unit') != review.baseUnit ||
          (previous?.revision ?? 0) != command.expectedRevision ||
          previous?.requestId != review.previous?.requestId)
        throw StateError('Price/product changed; review again');
      SavedPriceRate(
        command.ratePaisa,
        command.unit,
      ).requireBase(review.baseUnit);
      final now = (await _rows(
        'SELECT clock_highwater_ms n FROM auth_state',
      )).single.read<int>('n');
      await auth.db.customStatement(
        'INSERT INTO product_price_changes VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [
          '${command.requestId}:save',
          command.productId,
          command.expectedRevision + 1,
          previous?.requestId,
          review.productName,
          review.baseUnit,
          previous?.ratePaisa,
          previous?.unit,
          command.ratePaisa,
          command.unit,
          SavedPriceRate(command.ratePaisa, command.unit).basePerUnit,
          actor,
          command.reason,
          now,
        ],
      );
      fault?.call(PriceBoundary.history);
      await _record(
        '${command.requestId}:save',
        'saved_price',
        actor,
        command,
        command.json,
      );
      if ((await _rows('SELECT * FROM saved_price_reconciliation')).isNotEmpty)
        throw StateError('Price reconciliation failed');
      fault?.call(PriceBoundary.beforeCommit);
    });
    fault?.call(PriceBoundary.afterCommit);
  }

  Future<void> dismiss(String session, PriceCommand command) =>
      auth.db.transaction(() async {
        final actor = await _actor(session);
        if (!await _recorded(command.requestId, 'price_draft', actor, command))
          throw StateError('Unknown price review');
        if (await _recorded(
          '${command.requestId}:dismiss',
          'price_dismiss',
          actor,
          command,
        ))
          return;
        await _record(
          '${command.requestId}:dismiss',
          'price_dismiss',
          actor,
          command,
          command.json,
        );
      });
}
