import 'dart:io';
import 'dart:convert';
import 'package:munshi_pos/access_repository.dart';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';

/// Controlled presentation evidence only. No matching frozen DB authorization
/// exists, so this DTO cannot authorize a real restore. Actual backend tests use
/// real service freeze/PIN/cutover instead.
Future<RestoreReview> restoreUiReview() async {
  final root = Directory.current.createTempSync(
    'synthetic_access_restore_visual_',
  );
  final owner = ApplicationDatabase(
    root,
    await bundledMigrations(),
    restoreAuthority: (_) async => throw StateError('No unprotected restore'),
  );
  final runtime = AuthRuntime();
  try {
    await owner.start();
    final session = await owner.use((db) async {
      final auth = Authentication(db, runtime);
      await auth.bootstrap(
        requestId: 'setup',
        id: 'admin',
        username: 'owner',
        name: 'Synthetic owner',
        pin: '468135',
      );
      return auth.login('owner', '468135');
    });
    final directory = Directory('${root.path}/protected-restores')
      ..createSync();
    final data = {
      'format': 1,
      'id': 'reviewed-restore-${'a' * 32}',
      'actor': 'admin',
      'path': r'G:\Synthetic\Munshi\Backup-2026-11-01',
      'reason': 'Restore the reviewed synthetic backup',
      'database': 'b' * 64,
      'content': 'c' * 64,
      'manifest': 'd' * 64,
      'session': 'e' * 64,
      'security': 1,
      'financial': 0,
      'generation': 'f' * 64,
      'created': 1793552400000,
      'backupCreatedUtc': '2026-11-01T09:00:00.000Z',
    };
    File(
      '${directory.path}/${data['id']}.json',
    ).writeAsStringSync(jsonEncode(data), flush: true);
    return (await ProtectedRestore(owner, runtime).reviews(session)).single;
  } finally {
    await owner.dispose();
    final path = root.resolveSymbolicLinksSync(),
        base = Directory.current.resolveSymbolicLinksSync();
    if (!path.startsWith('$base${Platform.pathSeparator}synthetic_access_'))
      throw StateError('Unsafe visual fixture cleanup');
    root.deleteSync(recursive: true);
  }
}
