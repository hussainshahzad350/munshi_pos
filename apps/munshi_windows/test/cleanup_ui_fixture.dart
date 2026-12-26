import 'dart:io';
import 'dart:convert';
import 'package:munshi_pos/access_repository.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/local_backups.dart';

/// Real frozen plan used only by UI doubles. Dates are controlled synthetic
/// history; this helper never applies cleanup or claims financial verification.
Future<CleanupPlan> cleanupUiPlan() async {
  final root = Directory.current.createTempSync(
        'synthetic_access_cleanup_visual_',
      ),
      home = Directory('${root.path}/home');
  final owner = ApplicationDatabase(
    home,
    await bundledMigrations(),
    restoreAuthority: (_) async => throw StateError('No live restore'),
  );
  final repo = SqliteAccessRepository(
    owner,
    automaticBackups: false,
    retentionClock: () => DateTime.utc(2027, 1, 1),
  );
  try {
    await repo.start();
    await repo.setup('owner', 'Synthetic owner', '468135');
    await repo.login('owner', '468135');
    for (var i = 0; i < 4; i++) await repo.createBackup('ui-backup-$i');
    for (final file in Directory(
      '${home.path}/local-backups/records',
    ).listSync().whereType<File>()) {
      final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      data['verifiedUtc'] = '2026-01-01T00:00:00.000Z';
      file.writeAsStringSync(jsonEncode(data));
    }
    for (final dir in Directory(
      '${home.path}/local-backups/snapshots',
    ).listSync().whereType<Directory>()) {
      final file = File('${dir.path}/manifest.json'),
          data =
              jsonDecode(File('${dir.path}/manifest.json').readAsStringSync())
                  as Map<String, dynamic>;
      data['createdAtUtc'] = '2026-01-01T00:00:00.000Z';
      file.writeAsStringSync(jsonEncode(data));
    }
    return await repo.freezeCleanup(2, 30);
  } finally {
    await repo.close();
    final base = Directory.current.resolveSymbolicLinksSync();
    if (!root.resolveSymbolicLinksSync().startsWith(
      '$base${Platform.pathSeparator}synthetic_access_',
    ))
      throw StateError('Unsafe fixture cleanup');
    root.deleteSync(recursive: true);
  }
}
