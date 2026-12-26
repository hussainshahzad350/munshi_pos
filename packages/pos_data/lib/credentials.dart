import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart';

const credentialAlgorithm = 'argon2id-v19-m19456-t2-p1-l32';
String newRecoveryCode() {
  final value = secureHex(32).toUpperCase();
  return 'MUNSHI-${[for (var i = 0; i < 64; i += 8) value.substring(i, i + 8)].join('-')}';
}

String normalizedRecoveryCode(String code) {
  final normalized = code.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  if (!RegExp(r'^MUNSHI(?:-[A-F0-9]{8}){8}$').hasMatch(normalized))
    throw ArgumentError('Invalid recovery code');
  return normalized;
}

String secureHex(int bytes) => List.generate(
  bytes,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
List<int> _unhex(String value) {
  if (!RegExp(r'^[a-f0-9]+$').hasMatch(value) || value.length.isOdd)
    throw ArgumentError('Invalid encoded credential');
  return [
    for (var i = 0; i < value.length; i += 2)
      int.parse(value.substring(i, i + 2), radix: 16),
  ];
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Library-provided Argon2id, fixed production parameters, no custom KDF.
/// Run in an isolate so slow password hashing does not block the Flutter thread.
class CredentialHasher {
  void validatePin(String pin) {
    if (!RegExp(r'^\d{6,12}$').hasMatch(pin))
      throw ArgumentError('PIN must contain 6–12 digits');
  }

  Future<String> derive(String pin, String salt) async {
    validatePin(pin);
    if (salt.length != 32) throw ArgumentError('Invalid credential salt');
    return Isolate.run(() async {
      final algorithm = Argon2id(
        memory: 19456,
        iterations: 2,
        parallelism: 1,
        hashLength: 32,
      );
      final key = await algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(pin)),
        nonce: _unhex(salt),
      );
      return _hex(await key.extractBytes());
    });
  }

  Future<({String salt, String verifier})> create(String pin) async {
    final salt = secureHex(16);
    return (salt: salt, verifier: await derive(pin, salt));
  }

  Future<bool> verify(String pin, String salt, String verifier) async {
    if (!RegExp(r'^\d{6,12}$').hasMatch(pin) || verifier.length != 64)
      return false;
    final actual = await derive(pin, salt);
    return constantTimeBytesEquality.equals(_unhex(actual), _unhex(verifier));
  }
}
