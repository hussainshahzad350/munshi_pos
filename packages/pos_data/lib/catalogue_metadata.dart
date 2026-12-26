import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';

class CatalogueCommand {
  final String requestId, kind, value;
  final String? productId;
  CatalogueCommand(this.requestId, this.kind, this.value, {this.productId}) {
    if (!RegExp(r'^catalogue-[a-f0-9]{32}$').hasMatch(requestId) ||
        !['category', 'group', 'barcode'].contains(kind) ||
        value.isEmpty ||
        (kind != 'category' && (productId == null || productId!.isEmpty))) {
      throw ArgumentError('Invalid catalogue command');
    }
    if (kind == 'category' &&
        (productId != null ||
            value != value.trim() ||
            value.length > 160 ||
            value.contains(RegExp(r'[\x00-\x1f\x7f]')))) {
      throw ArgumentError('Invalid category name');
    }
    if (kind == 'barcode' && !RegExp(r'^[!-~]{1,128}$').hasMatch(value)) {
      throw ArgumentError(
        'Barcode must be 1–128 exact printable ASCII characters without spaces',
      );
    }
  }
  Map<String, Object?> get json => {
    'requestId': requestId,
    'kind': kind,
    'value': value,
    'productId': productId,
  };
  factory CatalogueCommand.read(Map<String, dynamic> json) => CatalogueCommand(
    json['requestId'] as String,
    json['kind'] as String,
    json['value'] as String,
    productId: json['productId'] as String?,
  );
  String get action => 'catalogue_$kind';
}

class CatalogueCategory {
  final String id, name;
  const CatalogueCategory(this.id, this.name);
}

class CatalogueReview {
  final CatalogueCommand command;
  final String? productName, baseUnit;
  final String displayValue;
  final bool saved;
  const CatalogueReview(
    this.command,
    this.displayValue,
    this.productName,
    this.baseUnit,
    this.saved,
  );
}

class CatalogueDetails {
  final String? category;
  final List<String> barcodes;
  CatalogueDetails(this.category, List<String> barcodes)
    : barcodes = List.unmodifiable(barcodes);
}

enum CatalogueBoundary {
  staged,
  metadata,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

/// E-13: initial classification and unused-barcode links only. No reassignment.
class CatalogueMetadata {
  final Authentication auth;
  final void Function(CatalogueBoundary)? fault;
  CatalogueMetadata(this.auth, {this.fault}) {
    if (auth.db.schemaVersion < 11)
      throw StateError('Catalogue schema required');
  }
  Future<List<QueryRow>> _rows(String sql, [List<String> args = const []]) =>
      auth.db
          .customSelect(
            sql,
            variables: [for (final arg in args) Variable<String>(arg)],
          )
          .get();
  Future<String> _actor(String session) async {
    final actor = await auth.current(session);
    if (!['admin', 'manager'].contains(actor.role))
      throw AuthenticationFailure();
    return actor.id;
  }

  String _hash(String actor, CatalogueCommand command) =>
      sha256.convert(utf8.encode(jsonEncode([actor, command.json]))).toString();
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    CatalogueCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final row = rows.single;
    if (row.read<String>('action') != action ||
        row.read<String>('target_id') != actor ||
        row.read<String>('fingerprint') != _hash(actor, command))
      throw StateError('Catalogue request conflict');
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    CatalogueCommand command,
    Object detail,
  ) async {
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [key, action, actor, _hash(actor, command)],
    );
    fault?.call(CatalogueBoundary.request);
    final now = (await _rows(
      'SELECT clock_highwater_ms n FROM auth_state',
    )).single.read<int>('n');
    await auth.db.customStatement(
      'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
      [now, actor, action, key, jsonEncode(detail)],
    );
    fault?.call(CatalogueBoundary.audit);
  }

  Future<List<CatalogueCategory>> categories(String session) =>
      auth.db.transaction(() async {
        await auth.current(session);
        return [
          for (final row in await _rows(
            'SELECT id,name FROM catalogue_categories ORDER BY name,id',
          ))
            CatalogueCategory(row.read<String>('id'), row.read<String>('name')),
        ];
      });
  Future<CatalogueDetails> details(
    String session,
    String productId,
  ) => auth.db.transaction(() async {
    await auth.current(session);
    if ((await _rows('SELECT id FROM products WHERE id=?', [
      productId,
    ])).isEmpty)
      throw StateError('Product unavailable');
    final category = await _rows(
      'SELECT c.name FROM catalogue_categories c JOIN product_categories p ON p.category_id=c.id WHERE p.product_id=?',
      [productId],
    );
    final codes = await _rows(
      'SELECT barcode FROM product_barcodes WHERE product_id=? ORDER BY barcode',
      [productId],
    );
    return CatalogueDetails(
      category.isEmpty ? null : category.single.read<String>('name'),
      [for (final r in codes) r.read<String>('barcode')],
    );
  });
  Future<CatalogueReview?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action='catalogue_draft' AND e.actor_id=r.target_id "
      "WHERE r.action='catalogue_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='catalogue_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint)",
      [actor],
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Ambiguous catalogue review');
    final data =
        jsonDecode(rows.single.read<String>('detail')) as Map<String, dynamic>;
    final command = CatalogueCommand.read(
      data['command'] as Map<String, dynamic>,
    );
    await _recorded(command.requestId, 'catalogue_draft', actor, command);
    final saved = await _recorded(
      '${command.requestId}:save',
      command.action,
      actor,
      command,
    );
    return CatalogueReview(
      command,
      data['displayValue'] as String,
      data['productName'] as String?,
      data['baseUnit'] as String?,
      saved,
    );
  }

  Future<CatalogueReview?> pending(String session) =>
      auth.db.transaction(() async => _pending(await _actor(session)));
  Future<void> stage(String session, CatalogueCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _recorded(
        command.requestId,
        'catalogue_draft',
        actor,
        command,
      )) {
        if (await _recorded(
          '${command.requestId}:dismiss',
          'catalogue_dismiss',
          actor,
          command,
        ))
          throw StateError('Review closed');
        return;
      }
      if (await _pending(actor) != null)
        throw StateError('Resolve previous review');
      QueryRow? product;
      if (command.productId != null)
        product = (await _rows(
          'SELECT name,base_unit FROM products WHERE id=?',
          [command.productId!],
        )).single;
      final display = command.kind == 'group'
          ? (await _rows('SELECT name FROM catalogue_categories WHERE id=?', [
              command.value,
            ])).single.read<String>('name')
          : command.value;
      await _record(command.requestId, 'catalogue_draft', actor, command, {
        'command': command.json,
        'displayValue': display,
        'productName': product?.read<String>('name'),
        'baseUnit': product?.read<String>('base_unit'),
      });
    });
    fault?.call(CatalogueBoundary.staged);
  }

  Future<void> apply(String session, CatalogueCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (!await _recorded(
        command.requestId,
        'catalogue_draft',
        actor,
        command,
      ))
        throw StateError('Review required');
      if (await _recorded(
        '${command.requestId}:save',
        command.action,
        actor,
        command,
      ))
        return;
      if (await _recorded(
        '${command.requestId}:dismiss',
        'catalogue_dismiss',
        actor,
        command,
      ))
        throw StateError('Cancelled review');
      final review = (await _pending(actor))!;
      if (command.productId != null) {
        final product = (await _rows(
          'SELECT name,base_unit FROM products WHERE id=?',
          [command.productId!],
        )).single;
        if (product.read<String>('name') != review.productName ||
            product.read<String>('base_unit') != review.baseUnit)
          throw StateError('Product changed; review again');
      }
      final savedKey = '${command.requestId}:save';
      switch (command.kind) {
        case 'category':
          await auth.db.customStatement(
            'INSERT INTO catalogue_categories VALUES (?,?,?)',
            [command.requestId, command.value, savedKey],
          );
        case 'group':
          final category = (await _rows(
            'SELECT name FROM catalogue_categories WHERE id=?',
            [command.value],
          )).single.read<String>('name');
          if (category != review.displayValue)
            throw StateError('Category changed');
          await auth.db.customStatement(
            'INSERT INTO product_categories VALUES (?,?,?)',
            [command.productId, command.value, savedKey],
          );
        case 'barcode':
          await auth.db.customStatement(
            'INSERT INTO product_barcodes VALUES (?,?,?)',
            [command.value, command.productId, savedKey],
          );
      }
      fault?.call(CatalogueBoundary.metadata);
      await _record(savedKey, command.action, actor, command, command.json);
      if ((await _rows('SELECT * FROM catalogue_reconciliation')).isNotEmpty)
        throw StateError('Catalogue reconciliation failed');
      fault?.call(CatalogueBoundary.beforeCommit);
    });
    fault?.call(CatalogueBoundary.afterCommit);
  }

  Future<void> dismiss(String session, CatalogueCommand command) =>
      auth.db.transaction(() async {
        final actor = await _actor(session);
        if (!await _recorded(
          command.requestId,
          'catalogue_draft',
          actor,
          command,
        ))
          throw StateError('Unknown review');
        if (await _recorded(
          '${command.requestId}:dismiss',
          'catalogue_dismiss',
          actor,
          command,
        ))
          return;
        await _record(
          '${command.requestId}:dismiss',
          'catalogue_dismiss',
          actor,
          command,
          command.json,
        );
      });
}
