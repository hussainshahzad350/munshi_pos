part of 'local_backups.dart';

class RetentionItem {
  final String source, id, reason;
  final String? verifiedUtc;
  final bool candidate;
  final int bytes;
  const RetentionItem(
    this.source,
    this.id,
    this.reason, {
    this.verifiedUtc,
    this.candidate = false,
    this.bytes = 0,
  });
}

class RetentionPreview {
  final int keepLatest, keepDays;
  final List<RetentionItem> items;
  final List<String> notices;
  const RetentionPreview(
    this.keepLatest,
    this.keepDays,
    this.items, {
    this.notices = const [],
  });
  int get candidates => items.where((e) => e.candidate).length;
  int get potentialBytes =>
      items.where((e) => e.candidate).fold(0, (n, e) => n + e.bytes);
}

/// A proposal only. There is deliberately no delete/apply/policy-save method.
class BackupRetentionPreview {
  final LocalBackups local;
  final DateTime Function() now;
  BackupRetentionPreview(this.local, {DateTime Function()? now})
    : now = now ?? (() => DateTime.now().toUtc());
  bool _exists(Directory dir) =>
      FileSystemEntity.typeSync(dir.path, followLinks: false) !=
      FileSystemEntityType.notFound;
  bool _regular(Directory dir) =>
      FileSystemEntity.typeSync(dir.path, followLinks: false) ==
      FileSystemEntityType.directory;
  Future<RetentionPreview> preview(
    String session, {
    required int keepLatest,
    required int keepDays,
  }) => local.owner.use(
    (db) => _preview(db, session, keepLatest: keepLatest, keepDays: keepDays),
  );
  Future<RetentionPreview> _preview(
    MunshiDatabase db,
    String session, {
    required int keepLatest,
    required int keepDays,
  }) async {
    await local._admin(session, Authentication(db, local.runtime));
    if (keepLatest < 2 || keepLatest > 100 || keepDays < 1 || keepDays > 3650)
      throw ArgumentError('Invalid retention proposal');
    final time = now();
    if (!time.isUtc) throw ArgumentError('UTC preview clock required');
    final items = <RetentionItem>[],
        notices = <String>[],
        records = <String, Map<String, dynamic>>{},
        pending = <String>{};
    var blocked = false;
    try {
      pending.addAll(RetentionCleanup(local)._held());
    } catch (_) {
      blocked = true;
    }
    if (_exists(local._root) && !_regular(local._root))
      throw StateError('Backup root is not regular');
    if (_exists(local._records)) {
      if (!_regular(local._records))
        blocked = true;
      else {
        final sequences = <int>{};
        for (final file in local._records.listSync()) {
          try {
            if (!RegExp(
              r'^[a-f0-9]{64}\.json$',
            ).hasMatch(file.uri.pathSegments.last))
              throw StateError('Unknown record');
            final record = local._read(File(file.path));
            if (!sequences.add(record['sequence'] as int))
              throw StateError('Duplicate order');
            records[local._key(record['request'] as String)] = record;
          } catch (_) {
            blocked = true;
          }
        }
      }
    }
    final scheduler = BackupSchedule(local), external = ExternalBackups(local);
    try {
      for (final state in [scheduler._load(), external._load()]) {
        if (state?['pending'] != null)
          pending.add(local._key(state!['pending'] as String));
      }
    } catch (_) {
      blocked = true;
    }
    final recovery =
        FileSystemEntity.typeSync(
              '${local.owner.home.path}/restore-pending',
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound ||
        FileSystemEntity.typeSync(
              '${local.owner.home.path}/repair-required.json',
              followLinks: false,
            ) !=
            FileSystemEntityType.notFound;
    if (recovery) {
      blocked = true;
      notices.add('pendingRecovery');
    }
    if (blocked) notices.add('metadataBlocked');
    await _scan(
      local._snapshots,
      'local',
      records,
      pending,
      blocked,
      time,
      keepLatest,
      keepDays,
      items,
    );
    final config = await external._configuration(db);
    if (config != null && config['enabled'] == true) {
      try {
        if (!await external._eligible(db, config))
          throw StateError('Review required');
        final root = external._check(config),
            proofs = <String, Map<String, dynamic>>{};
        final folder = Directory('${local._root.path}/external-results');
        var proofBlocked = blocked;
        if (_exists(folder)) {
          if (!_regular(folder))
            proofBlocked = true;
          else
            for (final file in folder.listSync()) {
              try {
                if (!RegExp(
                  r'^[a-f0-9]{64}\.json$',
                ).hasMatch(file.uri.pathSegments.last))
                  throw StateError('Unknown proof');
                final proof = external._json(File(file.path)),
                    request = proof['request'] as String;
                if (proof['format'] != 1 ||
                    local._key(request) + '.json' !=
                        file.uri.pathSegments.last ||
                    proof['sequence'] is! int ||
                    (proof['sequence'] as int) < 1 ||
                    DateTime.tryParse(proof['verifiedUtc'] as String)?.isUtc !=
                        true ||
                    !RegExp(
                      r'^[a-f0-9]{64}$',
                    ).hasMatch(proof['sha256'] as String) ||
                    !RegExp(
                      r'^[a-f0-9]{64}$',
                    ).hasMatch(proof['contentSha256'] as String))
                  throw StateError('Invalid proof');
                if (proof['destination'] == config['path'] &&
                    proof['marker'] == config['marker']) {
                  proofs[local._key(request)] = {...proof, 'state': 'verified'};
                }
              } catch (_) {
                proofBlocked = true;
              }
            }
        }
        if (proofBlocked && !blocked) notices.add('externalMetadataBlocked');
        final state = external._load();
        // Pre-provenance latest success stays protected; older unproven copies
        // are unknown, never retroactively promoted into verified candidates.
        final extraPending = {...pending};
        if (state?['verifiedRequest'] != null)
          extraPending.add(local._key(state!['verifiedRequest'] as String));
        await _scan(
          root,
          'external',
          proofs,
          extraPending,
          proofBlocked,
          time,
          keepLatest,
          keepDays,
          items,
        );
      } catch (_) {
        notices.add('externalUnavailable');
      }
    }
    for (final name in [
      'current',
      'security-generations',
      'restore-pending',
      'restore-history',
      'upgrades',
      'repair-required.json',
      'local-backups/restore-tests',
      'local-backups/retention',
    ]) {
      if (FileSystemEntity.typeSync(
            '${local.owner.home.path}/$name',
            followLinks: false,
          ) !=
          FileSystemEntityType.notFound) {
        items.add(RetentionItem('operational', name, 'operational'));
      }
    }
    return RetentionPreview(
      keepLatest,
      keepDays,
      List.unmodifiable(items),
      notices: List.unmodifiable(notices),
    );
  }

  Future<void> _scan(
    Directory root,
    String source,
    Map<String, Map<String, dynamic>> records,
    Set<String> pending,
    bool blocked,
    DateTime time,
    int keepLatest,
    int keepDays,
    List<RetentionItem> output,
  ) async {
    if (!_exists(root)) return;
    if (!_regular(root)) {
      output.add(RetentionItem(source, root.path, 'unknown'));
      return;
    }
    final verified =
        <
          ({String id, int sequence, DateTime stamp, int bytes, bool current})
        >[];
    final immediate = <RetentionItem>[];
    final entries = root.listSync()..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in entries) {
      final id = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(id) ||
          FileSystemEntity.typeSync(entry.path, followLinks: false) !=
              FileSystemEntityType.directory) {
        immediate.add(RetentionItem(source, id, 'unknown'));
        continue;
      }
      final record = records[id];
      if (record == null || record['state'] != 'verified') {
        immediate.add(
          RetentionItem(
            source,
            id,
            pending.contains(id) ? 'pending' : 'unproven',
          ),
        );
        continue;
      }
      try {
        final manifest = await local.owner.adapters.validate(
          Directory(entry.path),
        );
        if (manifest.databaseSha256 != record['sha256'] ||
            (record['contentSha256'] != null &&
                record['contentSha256'] != manifest.contentSha256))
          throw StateError('Provenance mismatch');
        final proof = DateTime.parse(record['verifiedUtc'] as String),
            created = DateTime.parse(manifest.values['createdAtUtc'] as String);
        final stamp = proof.isAfter(created) ? proof : created;
        verified.add((
          id: id,
          sequence: record['sequence'] as int,
          stamp: stamp,
          bytes: manifest.values['bytes'] as int,
          current:
              manifest.values['schemaVersion'] == local.owner.schema.version,
        ));
      } catch (_) {
        immediate.add(RetentionItem(source, id, 'invalid'));
      }
    }
    verified.sort((a, b) => b.sequence.compareTo(a.sequence));
    final hasCurrent = verified.any((e) => e.current),
        cutoff = time.subtract(Duration(days: keepDays));
    final newestCurrent = verified.where((e) => e.current).firstOrNull?.id;
    for (var i = 0; i < verified.length; i++) {
      final item = verified[i];
      final reason = pending.contains(item.id)
          ? 'pending'
          : blocked
          ? 'metadataBlocked'
          : !hasCurrent
          ? 'noCurrent'
          : i < keepLatest || item.id == newestCurrent
          ? 'newest'
          : item.stamp.isAfter(time)
          ? 'future'
          : item.stamp.isAfter(cutoff)
          ? 'recent'
          : 'candidate';
      output.add(
        RetentionItem(
          source,
          item.id,
          reason,
          verifiedUtc: item.stamp.toUtc().toIso8601String(),
          candidate: reason == 'candidate',
          bytes: item.bytes,
        ),
      );
    }
    output.addAll(immediate);
  }
}
