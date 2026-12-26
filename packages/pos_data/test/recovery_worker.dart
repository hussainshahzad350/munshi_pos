import 'dart:io';
import 'package:pos_data/recovery.dart';
import 'recovery_fixture.dart';

Future<void> main(List<String> args) async {
  final mode = args[0];
  final home = Directory(args[1]);
  final destination = Directory(args[2]);
  final boundary = args[3];
  if (mode == 'healthy-wal') {
    await seedRecovery(File('${home.path}/current/shop.sqlite'), 1000);
    exit(70); // Deliberately leave committed WAL without closing SQLite.
  }
  final backups = BackupStore(
    RecoverySchema(recoverySql()),
    fault: (at) {
      if (mode == 'backup' && at.name == boundary) exit(70);
    },
  );
  if (mode == 'backup') {
    await backups.create(File('${home.path}/current/shop.sqlite'), destination);
  } else {
    final coordinator = RestoreCoordinator(
      home,
      backups,
      authority: (request) async {
        if (request.actor != 'manager') throw StateError('Denied');
      },
      closeConnections: () async {},
      verifyReopen: applicationReopen,
      fault: (at) {
        if (at.name == boundary) exit(70);
      },
      repairFault: (at) {
        if (at.name == boundary) exit(70);
      },
    );
    if (mode == 'recover') {
      await coordinator.recover();
    } else if (mode == 'repair') {
      await coordinator.repair(
        destination,
        RestoreRequest(
          'repair-crash',
          'manager',
          'Synthetic crash repair',
          args[4],
          repair: true,
        ),
      );
    } else {
      await coordinator.restore(
        destination,
        RestoreRequest('crash', 'manager', 'Synthetic crash restore', args[4]),
      );
    }
  }
  throw StateError('Requested crash boundary was not reached');
}
