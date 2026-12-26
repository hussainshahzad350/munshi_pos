import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';
import 'credentials.dart';

enum AdminRecoveryBoundary {
  credential,
  sessions,
  code,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

/// E-07 owner-approved offline recovery. Only the named active Admin's PIN may
/// change; this path never activates/demotes a user or changes financial policy.
class AdminRecovery {
  final Authentication auth;
  final void Function(AdminRecoveryBoundary)? fault;
  AdminRecovery(this.auth, {this.fault});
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
  Future<int> _now() async {
    final row = (await _rows(
      'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
    )).single;
    final now = auth.runtime.now(row.read<int>('clock_highwater_ms'));
    await auth.db.customStatement(
      'UPDATE auth_state SET clock_highwater_ms=? WHERE id=1',
      [now],
    );
    return now;
  }

  Future<void> _event(
    int now,
    String? actor,
    String action,
    String? target,
    String detail,
  ) => auth.db.customStatement(
    'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
    [now, actor, action, target, detail],
  );
  Future<({int generation, String? code})> rotate(
    String adminSession,
    String requestId, {
    required String pin,
  }) async {
    final admin = await auth.current(adminSession);
    if (admin.role != 'admin') throw AuthenticationFailure();
    final username = (await _rows(
      'SELECT username FROM auth_users WHERE id=?',
      [admin.id],
    )).single.read<String>('username');
    final challenge = await auth.login(username, pin);
    try {
      return await _rotateVerified(adminSession, requestId);
    } finally {
      await auth.logout(challenge);
    }
  }

  Future<({int generation, String? code})> _rotateVerified(
    String adminSession,
    String requestId,
  ) => auth.db.transaction(() async {
    if (requestId.isEmpty)
      throw ArgumentError('Recovery issue request required');
    final admin = await auth.current(adminSession);
    if (admin.role != 'admin') throw AuthenticationFailure();
    final fingerprint = _hash(jsonEncode(['issue_recovery', admin.id]));
    final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
      requestId,
    ]);
    if (prior.isNotEmpty) {
      if (prior.single.read<String>('action') != 'issue_recovery' ||
          prior.single.read<String>('target_id') != admin.id ||
          prior.single.read<String>('fingerprint') != fingerprint)
        throw AuthenticationFailure('Recovery issue request conflict');
      final row = (await _rows(
        'SELECT generation FROM auth_recovery_codes WHERE request_id=?',
        [requestId],
      )).single;
      return (generation: row.read<int>('generation'), code: null);
    }
    final generation = (await _rows(
      'SELECT coalesce(max(generation),0)+1 n FROM auth_recovery_codes WHERE user_id=?',
      [admin.id],
    )).single.read<int>('n');
    final code = newRecoveryCode();
    final now = await _now();
    await auth.db.customStatement(
      'UPDATE auth_recovery_codes SET revoked=1 WHERE user_id=? AND consumed_ms IS NULL AND revoked=0',
      [admin.id],
    );
    await auth.db.customStatement(
      'INSERT INTO auth_recovery_codes VALUES (?,?,?,?,?,?,NULL,0)',
      [
        _hash(code),
        admin.id,
        requestId,
        generation,
        now,
        auth.recoveryGeneration.ensure(),
      ],
    );
    await auth.db.customStatement(
      'INSERT INTO auth_requests VALUES (?,?,?,?)',
      [requestId, 'issue_recovery', admin.id, fingerprint],
    );
    await _event(
      now,
      admin.id,
      'recovery_code_issued',
      admin.id,
      'Offline code rotated; prior unused code revoked',
    );
    return (generation: generation, code: code);
  });
  Future<String> recover({
    required String requestId,
    required String username,
    required String code,
    required String newPin,
  }) async {
    if (FileSystemEntity.typeSync(
          '${auth.recoveryGeneration.home.path}/restore-pending',
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound)
      throw AuthenticationFailure(
        'Finish database recovery before Admin recovery',
      );
    if (requestId.isEmpty) throw ArgumentError('Recovery request required');
    auth.hasher.validatePin(newPin);
    final digest = _hash(normalizedRecoveryCode(code));
    final result = await auth.db.transaction(() async {
      final now = await _now();
      final found = await _rows(
        'SELECT r.*,u.username,u.role,u.active,u.salt,u.verifier,u.credential_revision FROM auth_recovery_codes r JOIN auth_users u ON u.id=r.user_id WHERE r.code_hash=? AND u.username=? COLLATE NOCASE',
        [digest, username.toLowerCase()],
      );
      if (found.isEmpty) {
        await _event(
          now,
          null,
          'admin_recovery_failed',
          null,
          'Recovery material rejected',
        );
        return null;
      }
      final row = found.single;
      final id = row.read<String>('user_id');
      String? generation;
      try {
        generation = auth.recoveryGeneration.stamp();
      } catch (_) {
        /* Missing/corrupt fence cannot revive a code. */
      }
      final fingerprint = _hash(
        jsonEncode(['recover_admin', id, username.toLowerCase(), digest]),
      );
      final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
        requestId,
      ]);
      if (row.read<int>('active') != 1 ||
          row.read<String>('role') != 'admin' ||
          row.read<int>('revoked') != 0 ||
          row.read<String>('security_generation') != generation) {
        await _event(
          now,
          null,
          'admin_recovery_failed',
          id,
          'Recovery unavailable',
        );
        return null;
      }
      if (row.readNullable<int>('consumed_ms') != null) {
        if (prior.isNotEmpty &&
            prior.single.read<String>('action') == 'recover_admin' &&
            prior.single.read<String>('fingerprint') == fingerprint &&
            await auth.hasher.verify(
              newPin,
              row.read<String>('salt'),
              row.read<String>('verifier'),
            ))
          return id;
        await _event(
          now,
          null,
          'admin_recovery_failed',
          id,
          'Recovery code already consumed',
        );
        return null;
      }
      if (prior.isNotEmpty) {
        await _event(
          now,
          null,
          'admin_recovery_failed',
          id,
          'Recovery request conflict',
        );
        return null;
      }
      final credential = await auth.hasher.create(newPin);
      await auth.db.customStatement(
        'UPDATE auth_users SET salt=?,verifier=?,credential_revision=credential_revision+1,failed_attempts=0,locked_until_ms=0 WHERE id=?',
        [credential.salt, credential.verifier, id],
      );
      fault?.call(AdminRecoveryBoundary.credential);
      await auth.db.customStatement('UPDATE auth_sessions SET revoked=1');
      fault?.call(AdminRecoveryBoundary.sessions);
      await auth.db.customStatement(
        'UPDATE auth_recovery_codes SET consumed_ms=? WHERE code_hash=?',
        [await _now(), digest],
      );
      fault?.call(AdminRecoveryBoundary.code);
      await auth.db.customStatement(
        'INSERT INTO auth_requests VALUES (?,?,?,?)',
        [requestId, 'recover_admin', id, fingerprint],
      );
      fault?.call(AdminRecoveryBoundary.request);
      await _event(
        await _now(),
        null,
        'admin_recovery',
        id,
        'Offline code consumed; PIN reset, all sessions and pending approvals revoked',
      );
      fault?.call(AdminRecoveryBoundary.audit);
      fault?.call(AdminRecoveryBoundary.beforeCommit);
      return id;
    });
    if (result == null) throw AuthenticationFailure('Recovery rejected');
    fault?.call(AdminRecoveryBoundary.afterCommit);
    return result;
  }
}
