import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/authentication.dart';
import 'account_fixture.dart';

Future<void> main(List<String> args) async {
  final owner = ApplicationDatabase(
    Directory(args[0]),
    accountSql(),
    restoreAuthority: (_) async =>
        throw StateError('Unprotected restore denied'),
  );
  await owner.start();
  final runtime = AuthRuntime();
  final session = await owner.use(
    (db) => Authentication(db, runtime).login('owner', '468135'),
  );
  final service = ProtectedRestore(
    owner,
    runtime,
    fault: (at) {
      if (at.name == args[2]) exit(70);
    },
  );
  final review = await service.freeze(
    session,
    Directory(args[1]),
    'Synthetic protected restart test',
  );
  await service.apply(session, review, '468135');
  throw StateError('Expected actual process termination');
}
