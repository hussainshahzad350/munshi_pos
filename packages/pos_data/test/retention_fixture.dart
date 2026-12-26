import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';
import 'recovery_fixture.dart';

DateTime cleanupAge() => DateTime.now().toUtc().add(const Duration(days: 90));
Future<Directory> cleanupBase(Directory root) async {
  final home = Directory('${root.path}/base');
  Directory('${home.path}/current').createSync(recursive: true);
  final seed = await seedRecovery(
    File('${home.path}/current/shop.sqlite'),
    1000,
  );
  await seed.close();
  final owner = ApplicationDatabase(
    home,
    accountSql(),
    restoreAuthority: (_) async => throw StateError('No live restore'),
  );
  final runtime = AuthRuntime(
    wallMillis: () => 1800000000000,
    elapsedMillis: () => 0,
  );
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
      final token = await auth.login('owner', '468135');
      for (final role in ['manager', 'cashier'])
        await auth.createUser(
          adminSession: token,
          requestId: 'create-$role',
          id: role,
          username: role,
          name: 'Synthetic $role',
          role: role,
          pin: '246802',
        );
      return token;
    });
    for (var i = 0; i < 4; i++)
      await LocalBackups(owner, runtime).create(session, 'backup-$i');
  } finally {
    await owner.dispose();
  }
  return home;
}

Directory cloneCleanup(Directory root, Directory base, String name) {
  final destination = Directory('${root.path}/$name')..createSync();
  // Closed synthetic fixture only: no live SQLite/WAL database is copied.
  for (final entry in base.listSync(recursive: true, followLinks: false)) {
    final relative = entry.path.substring(base.path.length + 1),
        target = '${destination.path}/$relative';
    if (entry is Directory)
      Directory(target).createSync(recursive: true);
    else if (entry is File)
      entry.copySync(target);
    else
      throw StateError('Unexpected synthetic fixture link');
  }
  return destination;
}

class CleanupHarness {
  final ApplicationDatabase owner;
  late final AuthRuntime runtime = AuthRuntime(
    wallMillis: () => 1800000000000,
    elapsedMillis: () => elapsed,
  );
  int elapsed = 0;
  late String session;
  CleanupHarness(Directory home)
    : owner = ApplicationDatabase(
        home,
        accountSql(),
        restoreAuthority: (_) async => throw StateError('No live restore'),
      );
  LocalBackups get local => LocalBackups(owner, runtime);
  RetentionCleanup get cleanup => RetentionCleanup(local, now: cleanupAge);
  Future<void> start() async {
    await owner.start();
    await cleanup.recover();
    session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
  }

  int get snapshots => Directory(
    '${owner.home.path}/local-backups/snapshots',
  ).listSync().whereType<Directory>().length;
}
