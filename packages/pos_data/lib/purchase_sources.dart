import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';
import 'positive_stock.dart';
import 'purchase_source_command.dart';
import 'package:pos_core/posting.dart';

class PendingPurchaseSource {
  final PurchaseSourceCommand command;
  final bool saved;
  const PendingPurchaseSource(this.command, this.saved);
}

enum PurchaseSourceBoundary {
  staged,
  source,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

/// E-17 purchase-source review. Receipt posting has its own authority.
class PurchaseSources {
  final Authentication auth;
  final void Function(PurchaseSourceBoundary)? fault;
  PurchaseSources(this.auth, {this.fault});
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
  String _fingerprint(String actor, PurchaseSourceCommand command) => sha256
      .convert(utf8.encode(jsonEncode([actor, command.values])))
      .toString();
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    PurchaseSourceCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final row = rows.single;
    if (row.read<String>('action') != action ||
        row.read<String>('target_id') != actor ||
        row.read<String>('fingerprint') != _fingerprint(actor, command)) {
      throw StateError('Purchase source request conflict');
    }
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    PurchaseSourceCommand command,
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

  Future<PendingPurchaseSource?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action='purchase_source_draft' AND e.actor_id=r.target_id "
      "WHERE r.action='purchase_source_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='purchase_source_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint) ORDER BY e.id",
      [actor],
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Ambiguous purchase source drafts');
    final command = PurchaseSourceCommand.read(
      jsonDecode(rows.single.read<String>('detail')) as Map<String, dynamic>,
    );
    if (!await _recorded(
      command.requestId,
      'purchase_source_draft',
      actor,
      command,
    )) {
      throw StateError('Purchase source draft evidence is missing');
    }
    final saved = await _saved(actor, command);
    return PendingPurchaseSource(command, saved);
  }

  Future<PendingPurchaseSource?> pending(String session) =>
      auth.db.transaction(() async => _pending(await _actor(session)));
  Future<void> stage(String session, PurchaseSourceCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _recorded(
        command.requestId,
        'purchase_source_draft',
        actor,
        command,
      )) {
        if (await _recorded(
          '${command.requestId}:dismiss',
          'purchase_source_dismiss',
          actor,
          command,
        )) {
          throw StateError('Purchase source draft already closed');
        }
        return;
      }
      if (await _pending(actor) != null)
        throw StateError('Resolve existing purchase source draft');
      await _checkIdentities(command);
      await _record(command.requestId, 'purchase_source_draft', actor, command);
    });
    fault?.call(PurchaseSourceBoundary.staged);
  }

  Future<void> _checkIdentities(PurchaseSourceCommand command) async {
    final supplier = await _rows(
      "SELECT name FROM parties WHERE id=? AND kind='supplier'",
      [command.supplierId],
    );
    final product = await _rows(
      'SELECT name,base_unit FROM products WHERE id=?',
      [command.productId],
    );
    if (supplier.length != 1 ||
        product.length != 1 ||
        supplier.single.read<String>('name') != command.supplierName ||
        product.single.read<String>('name') != command.productName ||
        product.single.read<String>('base_unit') != command.baseUnit) {
      throw StateError('Supplier or product changed. Review the source again.');
    }
  }

  String _payload(String actor, PurchaseSourceCommand command) => jsonEncode([
    'purchase_source',
    actor,
    command.date,
    ...command.financialValues,
  ]);

  Future<bool> _saved(String actor, PurchaseSourceCommand command) async {
    if (!await _recorded(
      '${command.requestId}:save',
      'purchase_source_saved',
      actor,
      command,
    )) {
      return false;
    }
    final rows = await _rows(
      '''
      SELECT p.* FROM requests r JOIN purchase_sources p ON p.document_id=r.result_id
      JOIN audit_events a ON a.document_id=p.document_id AND a.action='purchase_source'
      WHERE r.id=? AND r.canonical_payload=? AND a.actor_id=? AND a.reason=r.canonical_payload
    ''',
      [command.requestId, _payload(actor, command), actor],
    );
    if (rows.length != 1 ||
        rows.single.read<String>('supplier_id') != command.supplierId ||
        rows.single.read<String>('product_id') != command.productId ||
        rows.single.read<int>('quantity_base') != command.quantityBase ||
        rows.single.read<int>('total_cost_paisa') != command.totalCostPaisa) {
      throw StateError('Purchase source evidence is inconsistent');
    }
    return true;
  }

  Future<String> post(String session, PurchaseSourceCommand command) async {
    final result = await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _saved(actor, command))
        return 'purchase_source:${command.requestId}';
      if (!await _recorded(
            command.requestId,
            'purchase_source_draft',
            actor,
            command,
          ) ||
          await _recorded(
            '${command.requestId}:dismiss',
            'purchase_source_dismiss',
            actor,
            command,
          )) {
        throw StateError('Review the purchase source first');
      }
      await _checkIdentities(command);
      final writer = PositiveStockWriter(
        auth.db,
        (who, action, payload) async {
          if (who != await _actor(session) ||
              action != 'purchase_source' ||
              payload != _payload(actor, command))
            throw AuthenticationFailure();
        },
        fault: (boundary) {
          final point = switch (boundary) {
            WriteBoundary.ledger => PurchaseSourceBoundary.source,
            WriteBoundary.request => PurchaseSourceBoundary.request,
            WriteBoundary.audit => PurchaseSourceBoundary.audit,
            _ => null,
          };
          if (point != null) fault?.call(point);
        },
      );
      final id = await writer.savePurchase(
        requestId: command.requestId,
        actor: actor,
        date: command.date,
        supplierId: command.supplierId,
        productId: command.productId,
        quantityBase: command.quantityBase,
        totalCostPaisa: command.totalCostPaisa,
        review: command,
      );
      await _record(
        '${command.requestId}:save',
        'purchase_source_saved',
        actor,
        command,
      );
      if (!await _saved(actor, command))
        throw StateError('Source evidence is missing');
      fault?.call(PurchaseSourceBoundary.beforeCommit);
      return id;
    });
    fault?.call(PurchaseSourceBoundary.afterCommit);
    return result;
  }

  /// Explicitly close a saved result or cancel a draft; never deletes evidence.
  Future<void> dismiss(
    String session,
    PurchaseSourceCommand command, {
    required bool saved,
  }) => auth.db.transaction(() async {
    final actor = await _actor(session);
    if (!await _recorded(
      command.requestId,
      'purchase_source_draft',
      actor,
      command,
    ))
      throw StateError('Unknown draft');
    if (await _recorded(
      '${command.requestId}:dismiss',
      'purchase_source_dismiss',
      actor,
      command,
    ))
      return;
    if (await _saved(actor, command) != saved) {
      throw StateError(
        'Review the saved purchase source before acknowledgement',
      );
    }
    await _record(
      '${command.requestId}:dismiss',
      'purchase_source_dismiss',
      actor,
      command,
    );
  });
}
