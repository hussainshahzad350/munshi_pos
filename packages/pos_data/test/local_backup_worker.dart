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
  final session = await owner.use(
    (db) => Authentication(db, runtime).login('owner', '468135'),
  );
  await LocalBackups(
    owner,
    runtime,
    fault: (at) {
      if (at.name == args[1]) exit(70);
    },
  ).create(session, 'crash-backup');
  throw StateError('Requested backup crash not reached');
}
