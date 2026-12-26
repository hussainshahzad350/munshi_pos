import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'account_setup.dart';
import 'credentials.dart';

class PendingAccountOpening {
  final String actorId;
  final AccountOpeningCommand command;
  const PendingAccountOpening(this.actorId, this.command);
  Map<String, Object> get json => {
    'format': 'munshi-account-intent',
    'version': 1,
    'actorId': actorId,
    'command': command.json,
  };
}

/// Durable non-secret intent before posting. Never automatically replays money.
/// Resolve with AccountSetup.committed after authentication before archiving.
class AccountRequestJournal {
  final Directory home;
  AccountRequestJournal(this.home);
  File get pending => File('${home.path}/pending-account-opening.json');
  void _regular(FileSystemEntity entity, FileSystemEntityType type) {
    if (FileSystemEntity.typeSync(entity.path, followLinks: false) != type) {
      throw StateError('Regular account intent files required');
    }
  }

  PendingAccountOpening? read() {
    _regular(home, FileSystemEntityType.directory);
    final type = FileSystemEntity.typeSync(pending.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    _regular(pending, FileSystemEntityType.file);
    if (pending.lengthSync() > 65536)
      throw StateError('Oversized opening intent');
    final value =
        jsonDecode(pending.readAsStringSync()) as Map<String, dynamic>;
    if (value['format'] != 'munshi-account-intent' ||
        value['version'] != 1 ||
        value['actorId'] is! String ||
        (value['actorId'] as String).isEmpty) {
      throw StateError('Invalid opening intent');
    }
    return PendingAccountOpening(
      value['actorId'] as String,
      AccountOpeningCommand.read(value['command'] as Map<String, dynamic>),
    );
  }

  void stage(String actorId, AccountOpeningCommand command) {
    final intent = PendingAccountOpening(actorId, command);
    final existing = read();
    final text = jsonEncode(intent.json);
    if (utf8.encode(text).length > 65536 || actorId.isEmpty)
      throw ArgumentError('Invalid opening intent');
    if (existing != null) {
      if (jsonEncode(existing.json) != text)
        throw StateError('Resolve the pending opening before creating another');
      return;
    }
    final temp = File('${pending.path}.${secureHex(8)}.tmp');
    temp.writeAsStringSync(text, flush: true);
    temp.renameSync(pending.path);
  }

  void complete(
    String actorId,
    AccountOpeningCommand command,
    String documentId,
  ) {
    final intent = read();
    if (intent == null) return;
    if (intent.actorId != actorId ||
        jsonEncode(intent.command.json) != jsonEncode(command.json) ||
        documentId != 'account_opening:${command.requestId}')
      throw StateError('Opening result/intent mismatch');
    _archive(command, false);
  }

  void archiveCancelled(String actorId, AccountOpeningCommand command) {
    final intent = read();
    if (intent == null) return;
    if (intent.actorId != actorId ||
        jsonEncode(intent.command.json) != jsonEncode(command.json)) {
      throw StateError('Cancelled opening intent mismatch');
    }
    _archive(command, true);
  }

  void _archive(AccountOpeningCommand command, bool cancelled) {
    final history = Directory('${home.path}/account-request-history');
    if (FileSystemEntity.typeSync(history.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      history.createSync();
    _regular(history, FileSystemEntityType.directory);
    final name = sha256.convert(utf8.encode(command.requestId)).toString();
    final file = File(
      '${history.path}/$name${cancelled ? '.cancelled' : ''}.json',
    );
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StateError(
        'Opening intent already archived; preserve conflicting pending material',
      );
    }
    pending.renameSync(file.path);
  }
}
