import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';
import 'catalogue.dart';
import 'package:pos_core/product_templates.dart';

class ProductCommand {
  final String requestId, name, baseUnit;
  final String? templateId;
  final int? templateRevision;
  ProductCommand(
    this.requestId,
    String name,
    this.baseUnit, {
    this.templateId,
    this.templateRevision,
  }) : name = name.trim() {
    if (!RegExp(r'^product-[a-f0-9]{32}$').hasMatch(requestId) ||
        this.name.isEmpty ||
        this.name.length > 160 ||
        this.name.contains(RegExp(r'[\x00-\x1f\x7f]')) ||
        !['pc', 'g', 'ml'].contains(baseUnit)) {
      throw ArgumentError('Invalid product identity');
    }
    if ((templateId == null) != (templateRevision == null))
      throw ArgumentError('Incomplete template reference');
    if (templateId != null)
      ProductTemplate.find(templateId!, templateRevision!);
  }
  String get productId => requestId;
  List<String> get values => [
    requestId,
    name,
    baseUnit,
    if (templateId != null) ...[templateId!, templateRevision.toString()],
  ];
  factory ProductCommand.read(List<String> values) {
    if (values.length != 3 && values.length != 5)
      throw StateError('Invalid product draft');
    return ProductCommand(
      values[0],
      values[1],
      values[2],
      templateId: values.length == 5 ? values[3] : null,
      templateRevision: values.length == 5 ? int.parse(values[4]) : null,
    );
  }
}

class PendingProduct {
  final ProductCommand command;
  final bool saved;
  const PendingProduct(this.command, this.saved);
}

enum ProductBoundary {
  staged,
  product,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

/// Product identity only. Durable reviewed drafts never post automatically.
/// Owner E-12 permits Admin/Manager; creation grants no stock/price capability.
class ProductCreation {
  final Authentication auth;
  final void Function(ProductBoundary)? fault;
  ProductCreation(this.auth, {this.fault});
  Future<String> _actor(String session) async {
    final user = await auth.current(session);
    if (!['admin', 'manager'].contains(user.role))
      throw AuthenticationFailure();
    return user.id;
  }

  Future<List<QueryRow>> _rows(String sql, List<String> args) => auth.db
      .customSelect(
        sql,
        variables: [for (final arg in args) Variable<String>(arg)],
      )
      .get();
  String _fingerprint(String actor, ProductCommand command) => sha256
      .convert(utf8.encode(jsonEncode([actor, ...command.values])))
      .toString();
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    ProductCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final row = rows.single;
    if (row.read<String>('action') != action ||
        row.read<String>('target_id') != actor ||
        row.read<String>('fingerprint') != _fingerprint(actor, command)) {
      throw StateError('Product request conflict');
    }
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    ProductCommand command,
  ) async {
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [key, action, actor, _fingerprint(actor, command)],
    );
    final now =
        (await auth.db
                .customSelect('SELECT clock_highwater_ms n FROM auth_state')
                .getSingle())
            .read<int>('n');
    await auth.db.customStatement(
      'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
      [now, actor, action, command.requestId, jsonEncode(command.values)],
    );
  }

  Future<PendingProduct?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action='product_draft' AND e.actor_id=r.target_id "
      "WHERE r.action='product_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='product_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint) ORDER BY e.id",
      [actor],
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Ambiguous product drafts');
    final values = (jsonDecode(rows.single.read<String>('detail')) as List)
        .cast<String>();
    final command = ProductCommand.read(values);
    await _recorded(command.requestId, 'product_draft', actor, command);
    final saved = await _recorded(
      '${command.requestId}:save',
      'product_create',
      actor,
      command,
    );
    return PendingProduct(command, saved);
  }

  Future<PendingProduct?> pending(String session) =>
      auth.db.transaction(() async => _pending(await _actor(session)));
  Future<void> stage(String session, ProductCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _recorded(command.requestId, 'product_draft', actor, command)) {
        if (await _recorded(
          '${command.requestId}:dismiss',
          'product_dismiss',
          actor,
          command,
        )) {
          throw StateError('Product draft already closed');
        }
        return;
      }
      if (await _pending(actor) != null)
        throw StateError('Resolve existing product draft');
      await _record(command.requestId, 'product_draft', actor, command);
    });
    fault?.call(ProductBoundary.staged);
  }

  Future<CatalogueItem> post(String session, ProductCommand command) async {
    final result = await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (!await _recorded(
        command.requestId,
        'product_draft',
        actor,
        command,
      )) {
        throw StateError('Review product first');
      }
      if (await _recorded(
        '${command.requestId}:save',
        'product_create',
        actor,
        command,
      )) {
        return CatalogueItem(command.productId, command.name, command.baseUnit);
      }
      if (await _recorded(
        '${command.requestId}:dismiss',
        'product_dismiss',
        actor,
        command,
      )) {
        throw StateError('Cancelled product draft');
      }
      await auth.db.customStatement(
        'INSERT INTO products(id,name,base_unit) VALUES (?,?,?)',
        [command.productId, command.name, command.baseUnit],
      );
      fault?.call(ProductBoundary.product);
      await auth.db
          .customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
            '${command.requestId}:save',
            'product_create',
            actor,
            _fingerprint(actor, command),
          ]);
      fault?.call(ProductBoundary.request);
      final now =
          (await auth.db
                  .customSelect('SELECT clock_highwater_ms n FROM auth_state')
                  .getSingle())
              .read<int>('n');
      await auth.db.customStatement(
        'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
        [
          now,
          actor,
          'product_create',
          command.requestId,
          jsonEncode(command.values),
        ],
      );
      fault?.call(ProductBoundary.audit);
      fault?.call(ProductBoundary.beforeCommit);
      return CatalogueItem(command.productId, command.name, command.baseUnit);
    });
    fault?.call(ProductBoundary.afterCommit);
    return result;
  }

  /// Explicitly close a saved result or cancel a draft; never deletes evidence.
  Future<void> dismiss(String session, ProductCommand command) =>
      auth.db.transaction(() async {
        final actor = await _actor(session);
        if (!await _recorded(
          command.requestId,
          'product_draft',
          actor,
          command,
        ))
          throw StateError('Unknown draft');
        if (await _recorded(
          '${command.requestId}:dismiss',
          'product_dismiss',
          actor,
          command,
        ))
          return;
        await _record(
          '${command.requestId}:dismiss',
          'product_dismiss',
          actor,
          command,
        );
      });
}
