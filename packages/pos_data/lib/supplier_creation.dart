import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';

class SupplierCommand {
  final String requestId, name;
  SupplierCommand(this.requestId, String name) : name = name.trim() {
    if (!RegExp(r'^supplier-[a-f0-9]{32}$').hasMatch(requestId) ||
        this.name.isEmpty ||
        this.name.length > 160 ||
        this.name.contains(RegExp(r'[\x00-\x1f\x7f]')))
      throw ArgumentError('Invalid supplier identity');
  }
  String get supplierId => requestId;
  List<String> get values => [requestId, name];
  factory SupplierCommand.read(List<String> values) {
    if (values.length != 2) throw StateError('Invalid supplier draft');
    return SupplierCommand(values[0], values[1]);
  }
}

/// Creation result is identity only; a current balance requires a ledger read.
class SupplierIdentity {
  final String id, name;
  const SupplierIdentity(this.id, this.name);
}

class PendingSupplier {
  final SupplierCommand command;
  final bool saved;
  const PendingSupplier(this.command, this.saved);
}

enum SupplierBoundary {
  staged,
  supplier,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

/// Supplier identity only. Durable reviewed drafts never post automatically.
/// Owner E-15 permits Admin/Manager identity creation only; no balance/payment grant.
class SupplierCreation {
  final Authentication auth;
  final void Function(SupplierBoundary)? fault;
  SupplierCreation(this.auth, {this.fault});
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
  String _fingerprint(String actor, SupplierCommand command) => sha256
      .convert(utf8.encode(jsonEncode([actor, ...command.values])))
      .toString();
  Future<bool> _recorded(
    String key,
    String action,
    String actor,
    SupplierCommand command,
  ) async {
    final rows = await _rows('SELECT * FROM auth_requests WHERE id=?', [key]);
    if (rows.isEmpty) return false;
    final row = rows.single;
    if (row.read<String>('action') != action ||
        row.read<String>('target_id') != actor ||
        row.read<String>('fingerprint') != _fingerprint(actor, command)) {
      throw StateError('Supplier request conflict');
    }
    return true;
  }

  Future<void> _record(
    String key,
    String action,
    String actor,
    SupplierCommand command,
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

  Future<PendingSupplier?> _pending(String actor) async {
    final rows = await _rows(
      "SELECT e.detail FROM auth_requests r JOIN auth_events e ON e.target_id=r.id AND e.action='supplier_draft' AND e.actor_id=r.target_id "
      "WHERE r.action='supplier_draft' AND r.target_id=? AND NOT EXISTS(SELECT 1 FROM auth_requests d WHERE d.id=r.id||':dismiss' AND d.action='supplier_dismiss' AND d.target_id=r.target_id AND d.fingerprint=r.fingerprint) ORDER BY e.id",
      [actor],
    );
    if (rows.isEmpty) return null;
    if (rows.length != 1) throw StateError('Ambiguous supplier drafts');
    final values = (jsonDecode(rows.single.read<String>('detail')) as List)
        .cast<String>();
    final command = SupplierCommand.read(values);
    await _recorded(command.requestId, 'supplier_draft', actor, command);
    final saved = await _recorded(
      '${command.requestId}:save',
      'supplier_create',
      actor,
      command,
    );
    return PendingSupplier(command, saved);
  }

  Future<PendingSupplier?> pending(String session) =>
      auth.db.transaction(() async => _pending(await _actor(session)));
  Future<void> stage(String session, SupplierCommand command) async {
    await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (await _recorded(
        command.requestId,
        'supplier_draft',
        actor,
        command,
      )) {
        if (await _recorded(
          '${command.requestId}:dismiss',
          'supplier_dismiss',
          actor,
          command,
        )) {
          throw StateError('Supplier draft already closed');
        }
        return;
      }
      if (await _pending(actor) != null)
        throw StateError('Resolve existing supplier draft');
      await _record(command.requestId, 'supplier_draft', actor, command);
    });
    fault?.call(SupplierBoundary.staged);
  }

  Future<SupplierIdentity> post(String session, SupplierCommand command) async {
    final result = await auth.db.transaction(() async {
      final actor = await _actor(session);
      if (!await _recorded(
        command.requestId,
        'supplier_draft',
        actor,
        command,
      )) {
        throw StateError('Review supplier first');
      }
      if (await _recorded(
        '${command.requestId}:save',
        'supplier_create',
        actor,
        command,
      )) {
        return SupplierIdentity(command.supplierId, command.name);
      }
      if (await _recorded(
        '${command.requestId}:dismiss',
        'supplier_dismiss',
        actor,
        command,
      )) {
        throw StateError('Cancelled supplier draft');
      }
      await auth.db.customStatement(
        "INSERT INTO parties(id,kind,name) VALUES (?,'supplier',?)",
        [command.supplierId, command.name],
      );
      fault?.call(SupplierBoundary.supplier);
      await auth.db
          .customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
            '${command.requestId}:save',
            'supplier_create',
            actor,
            _fingerprint(actor, command),
          ]);
      fault?.call(SupplierBoundary.request);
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
          'supplier_create',
          command.requestId,
          jsonEncode(command.values),
        ],
      );
      fault?.call(SupplierBoundary.audit);
      fault?.call(SupplierBoundary.beforeCommit);
      return SupplierIdentity(command.supplierId, command.name);
    });
    fault?.call(SupplierBoundary.afterCommit);
    return result;
  }

  /// Explicitly close a saved result or cancel a draft; never deletes evidence.
  Future<void> dismiss(
    String session,
    SupplierCommand command, {
    required bool saved,
  }) => auth.db.transaction(() async {
    final actor = await _actor(session);
    if (!await _recorded(command.requestId, 'supplier_draft', actor, command))
      throw StateError('Unknown draft');
    if (await _recorded(
      '${command.requestId}:dismiss',
      'supplier_dismiss',
      actor,
      command,
    ))
      return;
    if (await _recorded(
          '${command.requestId}:save',
          'supplier_create',
          actor,
          command,
        ) !=
        saved)
      throw StateError('Review saved supplier before acknowledgement');
    await _record(
      '${command.requestId}:dismiss',
      'supplier_dismiss',
      actor,
      command,
    );
  });
}
