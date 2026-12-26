import 'dart:convert';
import 'dart:io';
import 'dart:math';

class AppearanceChoice {
  final bool dark, readable;
  const AppearanceChoice({this.dark = false, this.readable = true});
}

enum AppearanceBoundary { staged, published }

/// Nonfinancial register preference, outside replaceable DB/executable files.
/// Immutable revisions preserve the last choice if publication is interrupted.
class AppearanceStore {
  final Directory home;
  final void Function(AppearanceBoundary)? fault;
  AppearanceStore(this.home, {this.fault});
  Directory get _directory => Directory('${home.path}/appearance');
  Future<T> _locked<T>(Future<T> Function() action) async {
    final root = home.resolveSymbolicLinksSync();
    if (FileSystemEntity.typeSync(home.path, followLinks: false) !=
        FileSystemEntityType.directory)
      throw StateError('Regular appearance home required');
    if (FileSystemEntity.typeSync(_directory.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      _directory.createSync();
    if (FileSystemEntity.typeSync(_directory.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        _directory.resolveSymbolicLinksSync() !=
            '$root${Platform.pathSeparator}appearance')
      throw StateError('Regular appearance directory required');
    final file = File('${_directory.path}/writer.lock');
    final type = FileSystemEntity.typeSync(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file)
      throw StateError('Regular appearance lock required');
    final lock = await file.open(mode: FileMode.append);
    try {
      await lock.lock(FileLock.exclusive);
      return await action();
    } finally {
      await lock.close();
    }
  }

  (int, bool) _latest() {
    var sequence = 0, dark = false;
    final files = _directory.listSync(followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in files) {
      final name = entry.uri.pathSegments.last;
      if (FileSystemEntity.typeSync(entry.path, followLinks: false) !=
          FileSystemEntityType.file)
        throw StateError('Unknown appearance material');
      if (name == 'writer.lock' ||
          RegExp(r'^theme-[a-f0-9]{32}\.pending$').hasMatch(name))
        continue;
      if (!RegExp(r'^choice-[0-9]{12}\.json$').hasMatch(name))
        throw StateError('Unknown appearance version');
      final file = File(entry.path);
      if (file.lengthSync() > 4096)
        throw StateError('Oversized appearance record');
      final value = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final next = int.parse(name.substring(7, 19));
      if (value['format'] != 'munshi-appearance' ||
          value['version'] != 1 ||
          value['sequence'] != next ||
          next != sequence + 1 ||
          !['light', 'dark'].contains(value['mode']))
        throw StateError('Invalid appearance record');
      sequence = next;
      dark = value['mode'] == 'dark';
    }
    return (sequence, dark);
  }

  Future<AppearanceChoice> load() async {
    try {
      return await _locked(() async => AppearanceChoice(dark: _latest().$2));
    } catch (_) {
      return const AppearanceChoice(readable: false);
    }
  }

  Future<void> save(bool dark) => _locked(() async {
    final current = _latest();
    if (current.$1 > 0 && current.$2 == dark) return;
    final sequence = current.$1 + 1;
    if (sequence > 999999999999) throw StateError('Appearance revision limit');
    final nonce = List.generate(
      16,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final temp = File('${_directory.path}/theme-$nonce.pending');
    await temp.writeAsString(
      jsonEncode({
        'format': 'munshi-appearance',
        'version': 1,
        'sequence': sequence,
        'mode': dark ? 'dark' : 'light',
      }),
      flush: true,
    );
    fault?.call(AppearanceBoundary.staged);
    await temp.rename(
      '${_directory.path}/choice-${sequence.toString().padLeft(12, '0')}.json',
    );
    fault?.call(AppearanceBoundary.published);
  });
}
