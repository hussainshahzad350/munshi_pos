import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';
import 'recovery_fixture.dart';

Future<Directory> damagedHome(
  Directory parent,
  String name,
  String kind,
) async {
  final home = Directory('${parent.path}/$name')..createSync();
  final generation = Directory('${home.path}/current')..createSync();
  final file = File('${generation.path}/shop.sqlite');
  final db = await seedRecovery(file, 1000);
  await db.close();
  File(
    '${home.path}/initialized.json',
  ).writeAsStringSync('{"format":"munshi-data-home","version":1}', flush: true);
  if (kind == 'missing') {
    await file.rename('${home.path}/displaced.sqlite');
  } else if (kind == 'absent') {
    await generation.rename('${home.path}/displaced-generation');
  } else if (['stock', 'older', 'future'].contains(kind)) {
    final raw = sqlite3.open(file.path);
    try {
      if (kind == 'stock')
        raw.execute(
          "UPDATE stock_balances SET quantity_base=quantity_base+1 WHERE product_id='rice'",
        );
      else
        raw.userVersion = kind == 'older' ? 6 : 8;
    } finally {
      raw.close();
    }
  } else if (kind == 'empty') {
    await file.writeAsBytes([], flush: true);
  } else {
    await file.writeAsString('Synthetic corrupt database bytes', flush: true);
    if (kind == 'sidecars') {
      for (final suffix in ['-wal', '-shm', '-journal']) {
        await File(
          '${file.path}$suffix',
        ).writeAsBytes([0, 255, 1, 2, 3, ...suffix.codeUnits], flush: true);
      }
    }
  }
  return home;
}

Future<String> rawDescription(Directory generation) async {
  if (!generation.existsSync())
    return jsonEncode({'missingGeneration': true, 'files': <Object>[]});
  final files = generation.listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return jsonEncode({
    'missingGeneration': false,
    'files': [
      for (final file in files)
        {
          'name': file.uri.pathSegments.last,
          'bytes': file.lengthSync(),
          'sha256': (await sha256.bind(file.openRead()).first).toString(),
        },
    ],
  });
}
