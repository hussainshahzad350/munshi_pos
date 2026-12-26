import 'dart:io';
import 'dart:ffi';
import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Isolated build-hook output is necessary while Windows has the parent's
/// sqlite3.dll loaded. No live shop database or external package fetch is used.
Future<Directory> prepareCrashWorker(
  Directory parent, {
  String workerFile = 'test/crash_worker.dart',
  List<String> extraFiles = const [],
  bool cachedWindowsSqlite = true,
}) async {
  final worker = Directory('${parent.path}/worker')..createSync();
  for (final folder in ['lib', 'sql', 'test']) {
    Directory('${worker.path}/$folder').createSync();
  }
  for (final folder in ['lib', 'sql']) {
    for (final source in Directory(folder).listSync().whereType<File>()) {
      source.copySync('${worker.path}/$folder/${source.uri.pathSegments.last}');
    }
  }
  for (final file in [workerFile, ...extraFiles]) {
    final source = File(file);
    source.copySync('${worker.path}/test/${source.uri.pathSegments.last}');
  }
  File('pubspec.lock').copySync('${worker.path}/pubspec.lock');
  var pubspec = File('pubspec.yaml').readAsStringSync().replaceFirst(
    '../pos_core',
    Directory('../pos_core').absolute.path.replaceAll('\\', '/'),
  );
  if (cachedWindowsSqlite && Platform.isWindows) {
    if (Abi.current() != Abi.windowsX64)
      throw StateError('Cached SQLite digest is specific to Windows x64');
    // sqlite3 3.5.2's published asset_hashes.dart, not a substituted system DLL.
    const expected =
        '2bf39f2aadafdc59a90b260f582a8fccebc5b89eb94175fdbaa9148c1e1f084d';
    final cached = File('.dart_tool/lib/sqlite3.dll');
    if (sha256.convert(cached.readAsBytesSync()).toString() != expected)
      throw StateError('Pinned sqlite3 3.5.2 native binary required');
    final binary = cached.copySync('${worker.path}/sqlite3.x64.windows.dll');
    if (sha256.convert(binary.readAsBytesSync()).toString() != expected)
      throw StateError('Copied SQLite binary differs');
    // Pinned package's local-artifact test hook preserves the normal bundled
    // link mode and performs its own upstream digest validation too. The older
    // source/system hook does not accept Windows file URIs correctly.
    pubspec +=
        '\nhooks:\n  user_defines:\n    sqlite3:\n      source: test-sqlite3\n      directory: ${jsonEncode(worker.absolute.uri.toString())}\n';
  }
  File('${worker.path}/pubspec.yaml').writeAsStringSync(pubspec);
  final result = await Process.run(Platform.resolvedExecutable, [
    'pub',
    'get',
    '--offline',
  ], workingDirectory: worker.path);
  if (result.exitCode != 0)
    throw StateError('Worker resolution: ${result.stdout} ${result.stderr}');
  return worker;
}
