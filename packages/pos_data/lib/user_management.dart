import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';

class ManagedUser {
  final String id, username, name, role;
  final bool active;
  final int credentialRevision;
  final int securityRevision;
  const ManagedUser(
    this.id,
    this.username,
    this.name,
    this.role,
    this.active,
    this.credentialRevision, [
    this.securityRevision = 0,
  ]);
}

enum UserChangeBoundary { changed, recorded, afterCommit }

/// Admin configuration only. Role assignment does not grant financial caps.
class UserManagement {
  final Authentication auth;
  final void Function(UserChangeBoundary)? fault;
  UserManagement(this.auth, {this.fault});

  Future<String> _admin(String session) async {
    final actor = await auth.current(session);
    if (actor.role != 'admin') throw AuthenticationFailure();
    return actor.id;
  }

  Future<List<ManagedUser>> list(
    String session,
  ) => auth.db.transaction(() async {
    await _admin(session);
    final rows = await auth.db
        .customSelect(
          'SELECT u.id,username,display_name,role,active,credential_revision,s.security_revision FROM auth_users u CROSS JOIN auth_state s ORDER BY username,u.id',
        )
        .get();
    return [
      for (final r in rows)
        ManagedUser(
          r.read<String>('id'),
          r.read<String>('username'),
          r.read<String>('display_name'),
          r.read<String>('role'),
          r.read<int>('active') == 1,
          r.read<int>('credential_revision'),
          r.read<int>('security_revision'),
        ),
    ];
  });

  Future<void> change({
    required String session,
    required String requestId,
    required ManagedUser expected,
    required String role,
    required bool active,
    required String reason,
  }) async {
    if (requestId.isEmpty ||
        reason.trim().isEmpty ||
        reason.trim().length > 500 ||
        !['admin', 'manager', 'cashier'].contains(role)) {
      throw ArgumentError('Invalid reviewed user change');
    }
    await auth.db.transaction(() async {
      final actor = await _admin(session);
      final payload = jsonEncode([
        actor,
        expected.id,
        expected.role,
        expected.active,
        expected.credentialRevision,
        expected.securityRevision,
        role,
        active,
        reason.trim(),
      ]);
      final fingerprint = sha256.convert(utf8.encode(payload)).toString();
      final prior = await auth.db
          .customSelect(
            'SELECT * FROM auth_requests WHERE id=?',
            variables: [Variable.withString(requestId)],
          )
          .get();
      final matching = prior.where((r) => r.read<String>('id') == requestId);
      if (matching.isNotEmpty) {
        final r = matching.single;
        if (r.read<String>('action') != 'manage_user' ||
            r.read<String>('target_id') != expected.id ||
            r.read<String>('fingerprint') != fingerprint) {
          throw AuthenticationFailure('User request conflict');
        }
        return;
      }
      final current = (await list(
        session,
      )).where((u) => u.id == expected.id).single;
      if (current.role != expected.role ||
          current.active != expected.active ||
          current.securityRevision != expected.securityRevision ||
          current.credentialRevision != expected.credentialRevision) {
        throw AuthenticationFailure('User changed; review again');
      }
      if (current.role == role && current.active == active) {
        throw ArgumentError('No user change');
      }
      await auth.changeUser(session, expected.id, role: role, active: active);
      fault?.call(UserChangeBoundary.changed);
      await auth.db.customStatement(
        'INSERT INTO auth_requests VALUES (?,?,?,?)',
        [requestId, 'manage_user', expected.id, fingerprint],
      );
      // Link the reason and complete before/after review to an immutable event.
      final event = await auth.db
          .customSelect(
            'SELECT id,entered_ms FROM auth_events ORDER BY id DESC LIMIT 1',
          )
          .getSingle();
      await auth.db.customStatement(
        'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
        [
          event.read<int>('entered_ms'),
          actor,
          'manage_user',
          expected.id,
          jsonEncode({
            'requestId': requestId,
            'review': jsonDecode(payload),
            'changeEvent': event.read<int>('id'),
          }),
        ],
      );
      fault?.call(UserChangeBoundary.recorded);
    });
    fault?.call(UserChangeBoundary.afterCommit);
  }
}
