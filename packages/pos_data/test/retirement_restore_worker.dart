import 'dart:io';
import 'package:pos_data/application_database.dart';
import 'package:pos_data/recovery.dart';
import 'account_fixture.dart';

Future<void> main(List<String> args) async {
  final point = args[2];
  final owner = ApplicationDatabase(
    Directory(args[0]),
    accountSql(),
    restoreAuthority: (_) async {}, // Synthetic fixture authority only.
    inventoryFault: (at) {
      if (at.name == point) exit(70);
    },
    maintenanceRestoreFault: (at) {
      if (at.name == point) exit(70);
    },
  );
  await owner.start();
  final candidate = Directory(args[1]);
  final manifest = await owner.backups.validate(candidate);
  await owner.restore(
    candidate,
    RestoreRequest(
      'retirement-restore',
      'admin',
      'Synthetic reviewed pre-cleanup restore',
      manifest.databaseSha256,
    ),
  );
  await owner.dispose();
}
