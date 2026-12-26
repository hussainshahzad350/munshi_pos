import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Variable;
import 'database.dart';

enum InventoryBoundary { staged, published }

/// Called under the application ownership lease, before any restore mutation.
/// Completed retirement is allowed only with independently retained provenance.
void requireCleanupSafeForCutover(Directory home) => _validate(home);

void _validate(Directory home, {bool allowUnreceipted = false}) {
  final root = Directory('${home.path}/local-backups/retention');
  FileSystemEntityType type(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false);
  Map<String, dynamic> read(File file) {
    if (type(file.path) != FileSystemEntityType.file ||
        file.lengthSync() > 1048576) {
      throw StateError('Invalid cleanup metadata; restore blocked');
    }
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  final parent = Directory('${home.path}/local-backups');
  if (type(parent.path) == FileSystemEntityType.notFound) return;
  if (type(parent.path) != FileSystemEntityType.directory ||
      parent.resolveSymbolicLinksSync() !=
          '${home.resolveSymbolicLinksSync()}${Platform.pathSeparator}local-backups') {
    throw StateError('Invalid backup directory; restore blocked');
  }
  if (type(root.path) == FileSystemEntityType.notFound) return;
  if (type(root.path) != FileSystemEntityType.directory ||
      root.resolveSymbolicLinksSync() !=
          '${parent.resolveSymbolicLinksSync()}${Platform.pathSeparator}retention') {
    throw StateError('Invalid cleanup directory; restore blocked');
  }
  for (final job in root.listSync(followLinks: false)) {
    if (type(job.path) != FileSystemEntityType.directory ||
        Directory(job.path).resolveSymbolicLinksSync() !=
            '${root.resolveSymbolicLinksSync()}${Platform.pathSeparator}${job.uri.pathSegments.where((s) => s.isNotEmpty).last}') {
      throw StateError('Unknown cleanup material; restore blocked');
    }
    final intent = read(File('${job.path}/intent.json'));
    final result = read(File('${job.path}/result.json'));
    final fingerprint = sha256
        .convert(utf8.encode(jsonEncode(intent)))
        .toString();
    if (intent['format'] != 1 ||
        intent['id'] != job.uri.pathSegments.where((s) => s.isNotEmpty).last ||
        result['fingerprint'] != fingerprint ||
        !['rolledBack', 'committed'].contains(result['outcome'])) {
      throw StateError('Cleanup must be resolved/reconciled before restore');
    }
    if (result['outcome'] == 'committed') {
      if (!allowUnreceipted ||
          type('${job.path}/inventory.json') != FileSystemEntityType.notFound) {
        _inventoryReceipt(home, Directory(job.path), intent);
      }
      if (read(File('${job.path}/commit.json'))['fingerprint'] != fingerprint) {
        throw StateError('Cleanup commit mismatch; restore blocked');
      }
      for (final target in intent['targets'] as List) {
        if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(target['id'] as String) ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(target['database'] as String)) {
          throw StateError('Invalid cleanup target; restore blocked');
        }
        if (type('${parent.path}/snapshots/${target['id']}') !=
            FileSystemEntityType.notFound) {
          throw StateError('Retired source reappeared; restore blocked');
        }
      }
    } else if (type('${job.path}/commit.json') !=
        FileSystemEntityType.notFound) {
      throw StateError('Cleanup rollback/commit conflict; restore blocked');
    }
    final copies = Directory('${job.path}/copies');
    if (type(copies.path) != FileSystemEntityType.directory ||
        copies.listSync(followLinks: false).isNotEmpty) {
      throw StateError('Cleanup still holds files; restore blocked');
    }
    for (final entry in Directory(job.path).listSync(followLinks: false)) {
      if (![
        'intent.json',
        'result.json',
        'copies',
        if (result['outcome'] == 'committed') 'commit.json',
        if (result['outcome'] == 'committed') 'inventory.json',
        if (result['outcome'] == 'committed' && allowUnreceipted)
          'inventory.pending',
      ].contains(entry.uri.pathSegments.where((s) => s.isNotEmpty).last)) {
        throw StateError('Unknown cleanup evidence; restore blocked');
      }
    }
  }
}

Map<String, dynamic> _metadata(File file) {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
          FileSystemEntityType.file ||
      file.lengthSync() > 1048576)
    throw StateError('Invalid cleanup inventory metadata');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

String _fingerprint(Map<String, dynamic> value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();

Map<String, dynamic> _inventoryValue(
  Directory home,
  Map<String, dynamic> plan,
) => {
  'format': 1,
  'fingerprint': _fingerprint(plan),
  // Stable shop identity survives restore; changing restore fences do not grant
  // fresh cleanup authority. This receipt records a completed historical fact.
  'homeIdentity': sha256
      .convert(
        File(
          '${home.path}/security-generations/initial.json',
        ).readAsBytesSync(),
      )
      .toString(),
};

void _inventoryReceipt(
  Directory home,
  Directory job,
  Map<String, dynamic> plan,
) {
  final initial = File('${home.path}/security-generations/initial.json');
  final base = home.resolveSymbolicLinksSync();
  if (!RegExp(r'^cleanup-[a-f0-9]{32}$').hasMatch(plan['id'] as String)) {
    throw StateError('Invalid cleanup inventory identity');
  }
  for (final relative in [
    'local-backups',
    'local-backups/retention',
    'local-backups/retention/${plan['id']}',
    'security-generations',
  ]) {
    final dir = Directory('${home.path}/$relative');
    if (FileSystemEntity.typeSync(dir.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        dir.resolveSymbolicLinksSync() !=
            '$base${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}') {
      throw StateError('Redirected cleanup inventory path');
    }
  }
  if (job.resolveSymbolicLinksSync() !=
      Directory(
        '${home.path}/local-backups/retention/${plan['id']}',
      ).resolveSymbolicLinksSync()) {
    throw StateError('Invalid cleanup inventory path');
  }
  _metadata(initial);
  final value = _metadata(File('${job.path}/inventory.json'));
  if (jsonEncode(value) != jsonEncode(_inventoryValue(home, plan))) {
    throw StateError('Cleanup inventory provenance mismatch');
  }
}

/// Persist factual retirement provenance while the pre-restore audit still
/// exists. Never inject newer authentication/audit rows into an older backup.
Future<void> reconcileCleanupForCutover(
  Directory home,
  MunshiDatabase db, {
  void Function(InventoryBoundary)? fault,
}) async {
  _validate(home, allowUnreceipted: true);
  final root = Directory('${home.path}/local-backups/retention');
  if (!root.existsSync()) return;
  // First inspect through the ordinary guard. Only the absence of a committed
  // inventory receipt may be repaired below; every other ambiguity stays blocked.
  for (final entity in root.listSync(followLinks: false)) {
    if (FileSystemEntity.typeSync(entity.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Unknown cleanup material; restore blocked');
    }
    final job = Directory(entity.path);
    final plan = _metadata(File('${job.path}/intent.json'));
    final result = _metadata(File('${job.path}/result.json'));
    final fingerprint = _fingerprint(plan);
    if (result['fingerprint'] != fingerprint)
      throw StateError('Cleanup must be resolved/reconciled before restore');
    if (result['outcome'] != 'committed') continue;
    final receipt = File('${job.path}/inventory.json');
    if (FileSystemEntity.typeSync(receipt.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      _inventoryReceipt(home, job, plan);
      continue;
    }
    if (plan['format'] != 1 ||
        plan['id'] != job.uri.pathSegments.where((s) => s.isNotEmpty).last ||
        _metadata(File('${job.path}/commit.json'))['fingerprint'] !=
            fingerprint ||
        Directory(
          '${job.path}/copies',
        ).listSync(followLinks: false).isNotEmpty) {
      throw StateError('Cleanup is not fully completed');
    }
    for (final action in [
      'retention_plan',
      'retention_authorized',
      'retention_retired',
      'retention_completed',
    ]) {
      final rows = await db
          .customSelect(
            'SELECT fingerprint FROM auth_requests WHERE id=? AND action=? AND target_id=?',
            variables: [
              Variable.withString('$action-${plan['id']}'),
              Variable.withString(action),
              Variable.withString(plan['actor'] as String),
            ],
          )
          .get();
      final events = await db
          .customSelect(
            'SELECT detail FROM auth_events WHERE action=? AND actor_id=? AND target_id=?',
            variables: [
              Variable.withString(action),
              Variable.withString(plan['actor'] as String),
              Variable.withString(plan['id'] as String),
            ],
          )
          .get();
      if (rows.length != 1 ||
          rows.single.read<String>('fingerprint') != fingerprint ||
          !events.any((row) {
            final detail =
                jsonDecode(row.read<String>('detail')) as Map<String, dynamic>;
            final recorded = detail.remove('fingerprint');
            return recorded == fingerprint &&
                _fingerprint(detail) == fingerprint;
          })) {
        throw StateError('Cleanup retirement audit missing; restore blocked');
      }
    }
    // Flush before publication; an interrupted unpublished receipt can be safely
    // retried. No files belonging to a snapshot are changed here.
    final temporary = File('${job.path}/inventory.pending');
    if (FileSystemEntity.typeSync(temporary.path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      if (jsonEncode(_metadata(temporary)) !=
          jsonEncode(_inventoryValue(home, plan))) {
        throw StateError('Conflicting cleanup inventory intent');
      }
    } else {
      await temporary.writeAsString(
        jsonEncode(_inventoryValue(home, plan)),
        flush: true,
      );
    }
    fault?.call(InventoryBoundary.staged);
    await temporary.rename(receipt.path);
    fault?.call(InventoryBoundary.published);
  }
  requireCleanupSafeForCutover(home);
}

/// Outside the replaceable database, but bound to the original home and exact
/// completed journal. Missing pending jobs are not invented as retirements.
Map<String, String> retiredCleanupInventory(Directory home) {
  final root = Directory('${home.path}/local-backups/retention');
  if (!root.existsSync()) return {};
  final retired = <String, String>{};
  for (final entity in root.listSync(followLinks: false)) {
    final receipt = File('${entity.path}/inventory.json');
    if (FileSystemEntity.typeSync(receipt.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      continue;
    final job = Directory(entity.path),
        plan = _metadata(File('${entity.path}/intent.json'));
    _inventoryReceipt(home, job, plan);
    final result = _metadata(File('${entity.path}/result.json'));
    if (result['outcome'] != 'committed' ||
        result['fingerprint'] != _fingerprint(plan) ||
        _metadata(File('${entity.path}/commit.json'))['fingerprint'] !=
            _fingerprint(plan)) {
      throw StateError('Invalid retired-copy inventory');
    }
    for (final target in plan['targets'] as List) {
      final id = target['id'] as String, hash = target['database'] as String;
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(id) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
          (retired.containsKey(id) && retired[id] != hash))
        throw StateError('Invalid retired-copy identity');
      retired[id] = hash;
    }
  }
  return retired;
}
