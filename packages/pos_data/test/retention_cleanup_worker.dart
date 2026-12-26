import 'dart:io';
import 'dart:convert';
import 'package:pos_data/local_backups.dart';
import 'retention_fixture.dart';

Future<void> main(List<String> args) async {
  final h = CleanupHarness(Directory(args[0]));
  if (args[1] == 'rollback') {
    await h.owner.start();
    await RetentionCleanup(
      h.local,
      now: cleanupAge,
      rollbackMoved: () => exit(70),
    ).recover();
  } else {
    await h.start();
    final plan = await h.cleanup.freeze(h.session, 2, 30);
    File(
      '${h.owner.home.path}/test-plan.json',
    ).writeAsStringSync(jsonEncode(plan.data), flush: true);
    await RetentionCleanup(
      h.local,
      now: cleanupAge,
      fault: (at) {
        if (at.name == args[1]) exit(70);
      },
    ).apply(h.session, plan, '468135');
  }
  throw StateError('Requested cleanup crash was not reached');
}
