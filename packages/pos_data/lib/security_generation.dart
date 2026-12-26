import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// E-08: app-managed database restore never restores this security fence.
/// These immutable records live outside current/ and backup retention.
class SecurityGeneration {
  final Directory home;
  SecurityGeneration(this.home);
  Directory get directory => Directory('${home.path}/security-generations');
  void _regular(FileSystemEntity e, FileSystemEntityType type) {
    if (FileSystemEntity.typeSync(e.path, followLinks: false) != type)
      throw StateError('Regular security-generation files required');
  }

  void _publish(File file, Map<String, dynamic> value) {
    final nonce = List.generate(
      16,
      (_) => Random.secure().nextInt(16).toRadixString(16),
    ).join();
    final temp = File('${file.path}.$nonce.tmp');
    temp.writeAsStringSync(jsonEncode(value), flush: true);
    temp.renameSync(file.path);
  }

  String ensure() {
    _regular(home, FileSystemEntityType.directory);
    if (FileSystemEntity.typeSync(directory.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      directory.createSync();
    _regular(directory, FileSystemEntityType.directory);
    final initial = File('${directory.path}/initial.json');
    if (FileSystemEntity.typeSync(initial.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final nonce = List.generate(
        32,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      _publish(initial, {
        'format': 'munshi-security-generation',
        'version': 1,
        'nonce': nonce,
      });
    }
    return stamp();
  }

  String stamp() {
    _regular(directory, FileSystemEntityType.directory);
    _regular(File('${directory.path}/initial.json'), FileSystemEntityType.file);
    final records = <List<String>>[];
    final files = directory.listSync().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      _regular(file, FileSystemEntityType.file);
      final name = file.uri.pathSegments.last;
      if (name.endsWith('.tmp')) continue;
      if (name != 'initial.json' &&
          !RegExp(r'^restore-[a-z0-9_-]+\.json$').hasMatch(name))
        throw StateError('Unknown security-generation record');
      final input = File(file.path);
      if (input.lengthSync() > 65536)
        throw StateError('Oversized security record');
      final text = input.readAsStringSync();
      final value = jsonDecode(text) as Map;
      if (name == 'initial.json' &&
          (value['format'] != 'munshi-security-generation' ||
              value['version'] != 1 ||
              value['nonce'] is! String ||
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(value['nonce'] as String)))
        throw StateError('Invalid security generation');
      if (name != 'initial.json' &&
          (value['requestId'] is! String || value['fingerprint'] is! String))
        throw StateError('Invalid security event');
      records.add([name, text]);
    }
    return sha256.convert(utf8.encode(jsonEncode(records))).toString();
  }

  void installed(String requestId, Map<String, dynamic> payload) {
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]{0,79}$').hasMatch(requestId))
      throw ArgumentError('Invalid security event ID');
    ensure();
    final file = File('${directory.path}/restore-$requestId.json');
    final value = {
      'requestId': requestId,
      'fingerprint': sha256
          .convert(utf8.encode(jsonEncode(payload)))
          .toString(),
    };
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      _regular(file, FileSystemEntityType.file);
      if (jsonEncode(jsonDecode(file.readAsStringSync())) != jsonEncode(value))
        throw StateError('Security event conflict');
    } else {
      _publish(file, value);
    }
  }
}
