import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'authentication.dart';

enum ShopSetupBoundary {
  cashAccount,
  profile,
  request,
  audit,
  beforeCommit,
  afterCommit,
}

class ShopProfile {
  final String name, phone, registerName, cashAccountId;
  const ShopProfile(
    this.name,
    this.phone,
    this.registerName,
    this.cashAccountId,
  );
}

/// Initial identity only. A default drawer identity creates no opening, money,
/// stock, shift, revenue or profit. Account openings remain a separate review.
class ShopSetup {
  final Authentication auth;
  final void Function(ShopSetupBoundary)? fault;
  ShopSetup(this.auth, {this.fault}) {
    if (auth.db.schemaVersion < 9)
      throw StateError('Shop setup schema required');
  }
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
  ShopProfile _profile(QueryRow row) => ShopProfile(
    row.read<String>('shop_name'),
    row.read<String>('phone'),
    row.read<String>('register_name'),
    row.read<String>('cash_account_id'),
  );
  Future<ShopProfile?> read(String session) => auth.db.transaction(() async {
    await auth.current(session);
    final rows = await _rows('SELECT * FROM shop_configuration');
    return rows.isEmpty ? null : _profile(rows.single);
  });
  Future<List<({String id, String name})>> cashDrawers(String session) =>
      auth.db.transaction(() async {
        final user = await auth.current(session);
        if (user.role != 'admin') throw AuthenticationFailure();
        return [
          for (final r in await _rows(
            "SELECT id,name FROM money_accounts WHERE kind='cash' ORDER BY id",
          ))
            (id: r.read<String>('id'), name: r.read<String>('name')),
        ];
      });

  Future<ShopProfile> save({
    required String session,
    required String requestId,
    required String name,
    required String phone,
    required String registerName,
    String? existingCashId,
  }) async {
    final shop = name.trim(),
        contact = phone.trim(),
        register = registerName.trim();
    if (requestId.isEmpty ||
        shop.isEmpty ||
        shop.length > 160 ||
        contact.length > 80 ||
        register.isEmpty ||
        register.length > 80 ||
        existingCashId == '') {
      throw ArgumentError('Invalid shop identity');
    }
    final result = await auth.db.transaction(() async {
      final user = await auth.current(session);
      if (user.role != 'admin') throw AuthenticationFailure();
      final fingerprint = sha256
          .convert(
            utf8.encode(
              jsonEncode([
                'setup_shop',
                user.id,
                shop,
                contact,
                register,
                existingCashId,
                'register-1',
                'Asia/Karachi',
                'PKR',
                'kiryana',
              ]),
            ),
          )
          .toString();
      final prior = await _rows('SELECT * FROM auth_requests WHERE id=?', [
        requestId,
      ]);
      if (prior.isNotEmpty) {
        final row = prior.single;
        if (row.read<String>('action') != 'setup_shop' ||
            row.read<String>('target_id') != user.id ||
            row.read<String>('fingerprint') != fingerprint) {
          throw StateError('Shop setup request conflict');
        }
        return _profile(
          (await _rows('SELECT * FROM shop_configuration WHERE request_id=?', [
            requestId,
          ])).single,
        );
      }
      if ((await _rows('SELECT id FROM shop_configuration')).isNotEmpty) {
        throw StateError('Initial shop setup already saved');
      }
      final String cashId;
      if (existingCashId != null) {
        final chosen = await _rows(
          "SELECT id FROM money_accounts WHERE id=? AND kind='cash'",
          [existingCashId],
        );
        if (chosen.length != 1)
          throw StateError('Selected cash drawer is unavailable');
        cashId = existingCashId;
      } else {
        if ((await _rows(
          "SELECT id FROM money_accounts WHERE kind='cash'",
        )).isNotEmpty) {
          throw StateError('Select the existing drawer explicitly');
        }
        cashId = 'cash-drawer';
        await auth.db.customStatement(
          "INSERT INTO money_accounts VALUES (?,'Cash drawer','cash',1)",
          [cashId],
        );
      }
      fault?.call(ShopSetupBoundary.cashAccount);
      final now = (await _rows(
        'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
      )).single.read<int>('clock_highwater_ms');
      await auth.db.customStatement(
        "INSERT INTO shop_configuration VALUES (1,?,?,?,'register-1',?,'Asia/Karachi','PKR','kiryana',?,?,?)",
        [requestId, shop, contact, register, cashId, user.id, now],
      );
      fault?.call(ShopSetupBoundary.profile);
      await auth.db.customStatement(
        'INSERT INTO auth_requests VALUES (?,?,?,?)',
        [requestId, 'setup_shop', user.id, fingerprint],
      );
      fault?.call(ShopSetupBoundary.request);
      await auth.db.customStatement(
        'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
        [
          now,
          user.id,
          'shop_setup',
          '1',
          jsonEncode({
            'requestId': requestId,
            'shopName': shop,
            'phone': contact,
            'registerName': register,
            'cashAccountId': cashId,
            'zone': 'Asia/Karachi',
            'currency': 'PKR',
            'profile': 'kiryana',
          }),
        ],
      );
      fault?.call(ShopSetupBoundary.audit);
      if ((await _rows('SELECT * FROM shop_setup_reconciliation')).isNotEmpty) {
        throw StateError('Shop setup reconciliation failed');
      }
      fault?.call(ShopSetupBoundary.beforeCommit);
      return ShopProfile(shop, contact, register, cashId);
    });
    fault?.call(ShopSetupBoundary.afterCommit);
    return result;
  }
}
