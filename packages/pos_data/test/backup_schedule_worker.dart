import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'package:pos_data/local_backups.dart';
import 'account_fixture.dart';

Future<void> main(List<String> args) async {
  final owner = ApplicationDatabase(
    Directory(args[0]),
    accountSql(),
    restoreAuthority: (_) async => throw StateError('No live restore'),
  );
  await owner.start();
  final runtime = AuthRuntime();
  final schedule = BackupSchedule(
    LocalBackups(owner, runtime),
    nowMillis: () => 1800000000000,
    fault: (at) {
      if (at.name == args[1]) exit(70);
    },
  );
  if (args[1] == 'configured') {
    final session = await owner.use(
      (db) => Authentication(db, runtime).login('owner', '468135'),
    );
    await schedule.review(
      session,
      'crash-review',
      enabled: true,
      minutes: 15,
      expectedRevision: 0,
    );
  } else {
    await schedule.tick();
  }
  throw StateError('Requested schedule crash not reached');
}
