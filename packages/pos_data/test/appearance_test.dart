import 'dart:io';
import 'package:pos_data/appearance.dart';

int checks = 0;
void equal(Object? a, Object? b) {
  checks++;
  if (a != b) throw StateError('$a != $b');
}

Future<void> rejects(Future<void> Function() action) async {
  var failed = false;
  try {
    await action();
  } catch (_) {
    failed = true;
  }
  equal(failed, true);
}

Future<void> main() async {
  final root = Directory.current.createTempSync('synthetic_appearance_');
  try {
    final store = AppearanceStore(root);
    equal((await store.load()).dark, false);
    equal((await store.load()).readable, true);
    await store.save(true);
    equal((await AppearanceStore(root).load()).dark, true);
    final first = File('${root.path}/appearance/choice-000000000001.json'),
        original = first.readAsStringSync();
    await store.save(true);
    equal(
      Directory(
        '${root.path}/appearance',
      ).listSync().where((f) => f.path.endsWith('.json')).length,
      1,
    );
    await rejects(
      () => AppearanceStore(
        root,
        fault: (at) {
          if (at == AppearanceBoundary.staged)
            throw StateError('Synthetic interrupted publication');
        },
      ).save(false),
    );
    equal((await AppearanceStore(root).load()).dark, true);
    equal(first.readAsStringSync(), original);
    await rejects(
      () => AppearanceStore(
        root,
        fault: (at) {
          if (at == AppearanceBoundary.published)
            throw StateError('Synthetic interrupted result');
        },
      ).save(false),
    );
    equal((await AppearanceStore(root).load()).dark, false);
    await store.save(true);
    equal((await AppearanceStore(root).load()).dark, true);
    final unknown = File('${root.path}/appearance/future-version.json')
      ..writeAsStringSync('Preserve unknown user bytes', flush: true);
    equal((await store.load()).readable, false);
    await rejects(() => store.save(false));
    equal(unknown.readAsStringSync(), 'Preserve unknown user bytes');
    equal(first.readAsStringSync(), original);
    final damaged = Directory('${root.path}/damaged')..createSync();
    await AppearanceStore(damaged).save(true);
    final data = File('${damaged.path}/appearance/choice-000000000001.json')
      ..writeAsStringSync('partial-json', flush: true);
    equal((await AppearanceStore(damaged).load()).readable, false);
    await rejects(() => AppearanceStore(damaged).save(false));
    equal(data.readAsStringSync(), 'partial-json');
    print(
      'PASS: $checks actual appearance filesystem assertions; restart, interrupted publication/result, idempotent choice and preservation of unknown/damaged preference bytes. No financial/database tests claimed.',
    );
  } finally {
    final path = root.resolveSymbolicLinksSync(),
        base = Directory.current.resolveSymbolicLinksSync();
    if (!path.startsWith('$base${Platform.pathSeparator}synthetic_appearance_'))
      throw StateError('Unsafe appearance fixture cleanup');
    root.deleteSync(recursive: true);
  }
}
