import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:pos_core/exact.dart';
import 'package:pos_core/posting.dart';
import 'credentials.dart';
import 'database.dart';
import 'positive_stock.dart';
import 'security_generation.dart';

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

class AuthenticationFailure implements Exception {
  final String message;
  AuthenticationFailure([
    this.message = 'Authentication or authority rejected',
  ]);
  @override
  String toString() => message;
}

class AdminSetupResult {
  final String id;

  /// Returned only by the first successful creation, never persisted in plaintext.
  final String? recoveryCode;
  AdminSetupResult(this.id, this.recoveryCode);
}

/// One runtime per application process; sessions cannot survive restart. Elapsed
/// time plus persisted high-water guards security expiry against wall rollback.
class AuthRuntime {
  final String processId = secureHex(16);
  final Stopwatch _watch = Stopwatch()..start();
  final int Function()? wallMillis, elapsedMillis;
  int? _lastElapsed, _lastMs;
  AuthRuntime({this.wallMillis, this.elapsedMillis});
  int now(int highwater) {
    final elapsed = elapsedMillis?.call() ?? _watch.elapsedMilliseconds;
    final wall =
        wallMillis?.call() ?? DateTime.now().toUtc().millisecondsSinceEpoch;
    final delta = _lastElapsed == null ? 0 : elapsed - _lastElapsed!;
    final progressed = _lastMs == null
        ? wall
        : _lastMs! + (delta > 0 ? delta : 0);
    var result = highwater;
    if (wall > result) result = wall;
    if (progressed > result) result = progressed;
    _lastElapsed = elapsed;
    _lastMs = result;
    return result;
  }
}

/// Initial protected vertical slice: setup/login/user management and an approved
/// customer waiver. Unregistered financial actions remain unavailable here.
class Authentication {
  static final Expando<String> _databaseEpoch = Expando<String>(
    'authentication connection epoch',
  );
  final MunshiDatabase db;
  final AuthRuntime runtime;
  final CredentialHasher hasher = CredentialHasher();
  Authentication(this.db, this.runtime) {
    if (db.schemaVersion < 8)
      throw StateError('Authentication schema required');
  }
  String get _processTag =>
      '${runtime.processId}:${_databaseEpoch[db] ??= secureHex(16)}';
  SecurityGeneration get recoveryGeneration {
    final parent = db.databaseFile.parent;
    return SecurityGeneration(
      parent.uri.pathSegments.where((s) => s.isNotEmpty).last == 'current'
          ? parent.parent
          : parent,
    );
  }

  Future<List<QueryRow>> _rows(String sql, [List<Object> args = const []]) => db
      .customSelect(
        sql,
        variables: args
            .map(
              (v) =>
                  v is int ? Variable<int>(v) : Variable<String>(v as String),
            )
            .toList(),
      )
      .get();
  Future<int> _now() async {
    final state = (await _rows(
      'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
    )).single;
    final now = runtime.now(state.read<int>('clock_highwater_ms'));
    await db.customStatement(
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
  ) => db.customStatement(
    'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
    [now, actor, action, target, detail],
  );
  void _identity(String id, String username, String name) {
    if (id.isEmpty ||
        !RegExp(r'^[a-z][a-z0-9._-]{0,79}$').hasMatch(username) ||
        name.trim().isEmpty)
      throw ArgumentError('Invalid user identity');
  }

  Future<QueryRow> _session(String token) async {
    final now = await _now();
    final rows = await _rows(
      'SELECT u.*,s.token_hash FROM auth_sessions s JOIN auth_users u ON u.id=s.user_id WHERE s.token_hash=? AND s.process_id=? AND s.revoked=0 AND u.active=1 AND s.credential_revision=u.credential_revision AND s.expires_ms>?',
      [_hash(token), _processTag, now],
    );
    if (rows.length != 1) throw AuthenticationFailure();
    await db.customStatement(
      'UPDATE auth_sessions SET expires_ms=? WHERE token_hash=?',
      [now + 300000, _hash(token)],
    );
    return rows.single;
  }

  Future<QueryRow> _admin(String token) async {
    final user = await _session(token);
    if (user.read<String>('role') != 'admin') throw AuthenticationFailure();
    return user;
  }

  Future<bool> needsSetup() async =>
      (await _rows('SELECT id FROM auth_users LIMIT 1')).isEmpty;
  Future<({String id, String name, String role})> current(String token) =>
      db.transaction(() async {
        final user = await _session(token);
        return (
          id: user.read<String>('id'),
          name: user.read<String>('display_name'),
          role: user.read<String>('role'),
        );
      });

  Future<AdminSetupResult> bootstrap({
    required String requestId,
    required String id,
    required String username,
    required String name,
    required String pin,
  }) async {
    final normalized = username.toLowerCase();
    _identity(id, normalized, name);
    hasher.validatePin(pin);
    if (requestId.isEmpty) throw ArgumentError('Setup request required');
    final fingerprint = _hash(jsonEncode(['bootstrap', id, normalized, name]));
    final credential = await hasher.create(pin);
    return db.transaction(() async {
      final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
        requestId,
      ]);
      if (prior.isNotEmpty) {
        final user = (await _rows('SELECT * FROM auth_users WHERE id=?', [
          id,
        ])).single;
        if (prior.single.read<String>('fingerprint') != fingerprint ||
            !await hasher.verify(
              pin,
              user.read<String>('salt'),
              user.read<String>('verifier'),
            ))
          throw AuthenticationFailure('Setup request conflict');
        return AdminSetupResult(id, null);
      }
      if ((await _rows('SELECT id FROM auth_users')).isNotEmpty)
        throw AuthenticationFailure('Setup already complete');
      final now = await _now();
      await db.customStatement(
        'INSERT INTO auth_users VALUES (?,?,?,?,?,?,?,?,?,?,?)',
        [
          id,
          normalized,
          name,
          'admin',
          1,
          1,
          credentialAlgorithm,
          credential.salt,
          credential.verifier,
          0,
          0,
        ],
      );
      await db.customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
        requestId,
        'bootstrap',
        id,
        fingerprint,
      ]);
      final recoveryCode = newRecoveryCode();
      await db.customStatement(
        'INSERT INTO auth_recovery_codes VALUES (?,?,?,?,?,?,NULL,0)',
        [
          _hash(recoveryCode),
          id,
          requestId,
          1,
          now,
          recoveryGeneration.ensure(),
        ],
      );
      await _event(
        now,
        id,
        'bootstrap',
        id,
        'Initial Admin created; no financial grants',
      );
      await _event(
        now,
        id,
        'recovery_code_issued',
        id,
        'Initial offline code generated',
      );
      return AdminSetupResult(id, recoveryCode);
    });
  }

  Future<String> login(String username, String pin) async {
    final result = await db.transaction(() async {
      final now = await _now();
      final found = await _rows(
        'SELECT * FROM auth_users WHERE username=? COLLATE NOCASE',
        [username.toLowerCase()],
      );
      if (found.isEmpty) {
        await hasher.verify(pin, '0' * 32, '0' * 64);
        await _event(now, null, 'login_failed', null, 'Credentials rejected');
        return null;
      }
      final user = found.single;
      final id = user.read<String>('id');
      if (user.read<int>('active') != 1 ||
          user.read<int>('locked_until_ms') > now) {
        await _event(
          now,
          null,
          'login_rejected',
          id,
          'Unavailable or throttled',
        );
        return null;
      }
      if (!await hasher.verify(
        pin,
        user.read<String>('salt'),
        user.read<String>('verifier'),
      )) {
        final prior = user.read<int>('locked_until_ms') != 0
            ? 0
            : user.read<int>('failed_attempts');
        final failures = min(5, prior + 1);
        await db.customStatement(
          'UPDATE auth_users SET failed_attempts=?,locked_until_ms=? WHERE id=?',
          [failures, failures >= 5 ? now + 60000 : 0, id],
        );
        await _event(now, null, 'login_failed', id, 'Credentials rejected');
        return null;
      }
      await db.customStatement(
        'UPDATE auth_users SET failed_attempts=0,locked_until_ms=0 WHERE id=?',
        [id],
      );
      final token = secureHex(32);
      await db
          .customStatement('INSERT INTO auth_sessions VALUES (?,?,?,?,?,0)', [
            _hash(token),
            id,
            user.read<int>('credential_revision'),
            _processTag,
            now + 300000,
          ]);
      await _event(now, id, 'login', id, 'Session created');
      return token;
    });
    if (result == null) throw AuthenticationFailure();
    return result;
  }

  Future<void> logout(String token) => db.transaction(() async {
    final now = await _now();
    await db.customStatement(
      'UPDATE auth_sessions SET revoked=1 WHERE token_hash=?',
      [_hash(token)],
    );
    await _event(now, null, 'logout', null, 'Session revoked');
  });
  Future<String> createUser({
    required String adminSession,
    required String requestId,
    required String id,
    required String username,
    required String name,
    required String role,
    required String pin,
  }) async {
    final normalized = username.toLowerCase();
    _identity(id, normalized, name);
    hasher.validatePin(pin);
    if (requestId.isEmpty) throw ArgumentError('User request required');
    if (!['admin', 'manager', 'cashier'].contains(role))
      throw ArgumentError('Invalid role');
    return db.transaction(() async {
      final admin = await _admin(adminSession);
      final fingerprint = _hash(
        jsonEncode([
          'create',
          admin.read<String>('id'),
          id,
          normalized,
          name,
          role,
        ]),
      );
      final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
        requestId,
      ]);
      if (prior.isNotEmpty) {
        final user = (await _rows('SELECT * FROM auth_users WHERE id=?', [
          id,
        ])).single;
        if (prior.single.read<String>('fingerprint') != fingerprint ||
            !await hasher.verify(
              pin,
              user.read<String>('salt'),
              user.read<String>('verifier'),
            ))
          throw AuthenticationFailure('User request conflict');
        return id;
      }
      final credential = await hasher.create(pin);
      await db.customStatement(
        'INSERT INTO auth_users VALUES (?,?,?,?,?,?,?,?,?,?,?)',
        [
          id,
          normalized,
          name,
          role,
          1,
          1,
          credentialAlgorithm,
          credential.salt,
          credential.verifier,
          0,
          0,
        ],
      );
      await db.customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
        requestId,
        'create_user',
        id,
        fingerprint,
      ]);
      await _event(
        await _now(),
        admin.read<String>('id'),
        'create_user',
        id,
        role,
      );
      return id;
    });
  }

  Future<void> changeUser(
    String adminSession,
    String id, {
    String? role,
    bool? active,
    String? pin,
  }) => db.transaction(() async {
    final admin = await _admin(adminSession);
    final user = (await _rows('SELECT * FROM auth_users WHERE id=?', [
      id,
    ])).single;
    if (role != null && !['admin', 'manager', 'cashier'].contains(role))
      throw ArgumentError('Invalid role');
    final credential = pin == null ? null : await hasher.create(pin);
    await db.customStatement(
      'UPDATE auth_users SET role=?,active=?,credential_revision=?,salt=?,verifier=? WHERE id=?',
      [
        role ?? user.read<String>('role'),
        active == null ? user.read<int>('active') : (active ? 1 : 0),
        user.read<int>('credential_revision') + (credential == null ? 0 : 1),
        credential?.salt ?? user.read<String>('salt'),
        credential?.verifier ?? user.read<String>('verifier'),
        id,
      ],
    );
    if (credential != null)
      await db.customStatement(
        'UPDATE auth_sessions SET revoked=1 WHERE user_id=?',
        [id],
      );
    await _event(
      await _now(),
      admin.read<String>('id'),
      'change_user',
      id,
      jsonEncode({
        'role': role,
        'active': active,
        'credentialChanged': credential != null,
      }),
    );
  });
  Future<void> reviewWaiverLimit(
    String adminSession,
    String role,
    int maximumPaisa,
  ) => db.transaction(() async {
    bounded(maximumPaisa, maxAmount);
    if (maximumPaisa < 0 || !['admin', 'manager', 'cashier'].contains(role))
      throw ArgumentError('Invalid reviewed limit');
    final admin = await _admin(adminSession);
    await db.customStatement(
      "INSERT INTO auth_grants VALUES (?,'customer_waiver',?,?,1) ON CONFLICT(role,action) DO UPDATE SET max_paisa=excluded.max_paisa,reviewed_by=excluded.reviewed_by,revision=auth_grants.revision+1",
      [role, maximumPaisa, admin.read<String>('id')],
    );
    await _event(
      await _now(),
      admin.read<String>('id'),
      'review_limit',
      role,
      jsonEncode({'action': 'customer_waiver', 'maximumPaisa': maximumPaisa}),
    );
  });
  String _waiverPayload(
    String actor,
    String date,
    String customer,
    int amount,
    String reason,
  ) => jsonEncode(['customer_waiver', actor, date, customer, amount, reason]);
  Future<void> _effect(String customer, int amount, String reason) async {
    bounded(amount, maxAmount);
    if (amount <= 0 || reason.trim().isEmpty)
      throw ArgumentError('Invalid waiver');
    final row = (await _rows(
      "SELECT b.balance_paisa FROM parties p JOIN party_balances b ON b.party_id=p.id WHERE p.id=? AND p.kind='customer'",
      [customer],
    )).single;
    if (row.read<int>('balance_paisa') < amount)
      throw AuthenticationFailure('Waiver exceeds live dues');
  }

  Future<String> approveWaiver({
    required String actorSession,
    required String approverUsername,
    required String approverPin,
    required String requestId,
    required String date,
    required String customerId,
    required int amountPaisa,
    required String reason,
  }) async {
    final approverToken = await login(approverUsername, approverPin);
    try {
      return await db.transaction(() async {
        final actor = await _session(actorSession);
        final approver = await _session(approverToken);
        if (!['admin', 'manager'].contains(approver.read<String>('role')))
          throw AuthenticationFailure();
        final grant = await _rows(
          "SELECT max_paisa FROM auth_grants WHERE role=? AND action='customer_waiver'",
          [approver.read<String>('role')],
        );
        if (grant.isEmpty || amountPaisa > grant.single.read<int>('max_paisa'))
          throw AuthenticationFailure('Reviewed limit exceeded');
        await _effect(customerId, amountPaisa, reason);
        final state = (await _rows(
          'SELECT * FROM auth_state WHERE id=1',
        )).single;
        final token = secureHex(32);
        await db.customStatement(
          'INSERT INTO auth_approvals VALUES (?,?,?,?,?,?,?,?,?,?,NULL)',
          [
            _hash(token),
            actor.read<String>('id'),
            _hash(actorSession),
            approver.read<String>('id'),
            requestId,
            'customer_waiver',
            _waiverPayload(
              actor.read<String>('id'),
              date,
              customerId,
              amountPaisa,
              reason,
            ),
            state.read<int>('financial_revision'),
            state.read<int>('security_revision'),
            await _now() + 30000,
          ],
        );
        await _event(
          await _now(),
          approver.read<String>('id'),
          'approve_waiver',
          requestId,
          'Action-bound approval issued',
        );
        return token;
      });
    } finally {
      await logout(approverToken);
    }
  }

  Future<String> waive({
    required String session,
    required String requestId,
    required String date,
    required String customerId,
    required int amountPaisa,
    required String reason,
    String? approval,
    FaultInjector? fault,
  }) async {
    final actor = await db.transaction(() => _session(session));
    final writer = PositiveStockWriter(db, (actorId, action, payload) async {
      final user = await _session(session);
      if (action != 'customer_waiver' || user.read<String>('id') != actorId)
        throw AuthenticationFailure();
      final prior = await _rows('SELECT * FROM requests WHERE id=?', [
        requestId,
      ]);
      if (prior.isNotEmpty) {
        if (prior.single.read<String>('canonical_payload') != payload ||
            prior.single.read<String>('result_id') !=
                'customer_waiver:$requestId')
          throw AuthenticationFailure('Posting request conflict');
        return; // Already committed; never consume an approval again on retry.
      }
      if (approval == null)
        throw AuthenticationFailure('Manager approval required');
      final rows = await _rows(
        'SELECT * FROM auth_approvals WHERE token_hash=?',
        [_hash(approval)],
      );
      if (rows.length != 1) throw AuthenticationFailure();
      final grant = rows.single;
      final state = (await _rows('SELECT * FROM auth_state WHERE id=1')).single;
      if (grant.readNullable<String>('consumed_document_id') != null ||
          grant.read<String>('actor_id') != actorId ||
          grant.read<String>('actor_session_hash') != _hash(session) ||
          grant.read<String>('request_id') != requestId ||
          grant.read<String>('action') != action ||
          grant.read<String>('payload') != payload ||
          grant.read<int>('financial_revision') !=
              state.read<int>('financial_revision') ||
          grant.read<int>('security_revision') !=
              state.read<int>('security_revision') ||
          grant.read<int>('expires_ms') <= await _now())
        throw AuthenticationFailure('Approval expired, stale or already used');
      await _effect(customerId, amountPaisa, reason);
      await db.customStatement(
        'UPDATE auth_approvals SET consumed_document_id=? WHERE token_hash=?',
        ['customer_waiver:$requestId', _hash(approval)],
      );
      await _event(
        await _now(),
        actorId,
        'consume_waiver',
        requestId,
        'Approval consumed with financial posting',
      );
    }, fault: fault);
    return writer.waiveCustomerDues(
      requestId: requestId,
      actor: actor.read<String>('id'),
      date: date,
      customerId: customerId,
      amountPaisa: amountPaisa,
      reason: reason,
    );
  }
}
