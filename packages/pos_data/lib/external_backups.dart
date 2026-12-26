part of 'local_backups.dart';

enum ExternalBackupBoundary {
  configured,
  pendingSaved,
  localSaved,
  copied,
  validated,
  published,
  proofSaved,
  resultSaved,
}

class ExternalBackupStatus {
  final bool enabled;
  final int revision;
  final String phase;
  final String? destination, lastSuccessUtc, nextDueUtc;
  const ExternalBackupStatus({
    this.enabled = false,
    this.revision = 0,
    this.phase = 'unconfigured',
    this.destination,
    this.lastSuccessUtc,
    this.nextDueUtc,
  });
}

/// Configured destination copies; physical drive separation is not inferred
/// from a path, drive letter, marker or successful synthetic-directory test.
class ExternalBackups {
  final LocalBackups local;
  final int Function() nowMillis;
  final void Function(ExternalBackupBoundary)? fault;
  ExternalBackups(this.local, {int Function()? nowMillis, this.fault})
    : nowMillis =
          nowMillis ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch);
  File get _state => File('${local._root.path}/external-state.json');
  String _hash(Object value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();
  String _shopKey() => sha256
      .convert(
        File(
          '${local.owner.home.path}/security-generations/initial.json',
        ).readAsBytesSync(),
      )
      .toString();
  String _normal(String path) => Platform.isWindows ? path.toLowerCase() : path;
  Directory _destination(String path) {
    final input = Directory(path);
    if (!input.isAbsolute || path.trim() != path || path.length > 2000)
      throw ArgumentError('Absolute existing destination required');
    // Every component must exist without links/junctions. Missing media is not
    // recreated as a misleading empty directory on another volume.
    var node = input.absolute;
    while (true) {
      if (FileSystemEntity.typeSync(node.path, followLinks: false) !=
          FileSystemEntityType.directory)
        throw StateError('Destination unavailable or linked');
      final parent = node.parent;
      if (parent.path == node.path) break;
      node = parent;
    }
    final resolved = input.resolveSymbolicLinksSync(),
        home = local.owner.home.resolveSymbolicLinksSync();
    final a = _normal(resolved),
        b = _normal(home),
        separator = Platform.pathSeparator;
    if (a == b || a.startsWith('$b$separator') || b.startsWith('$a$separator'))
      throw ArgumentError('Destination overlaps application data');
    return Directory(resolved);
  }

  Map<String, dynamic> _json(File file) {
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        file.lengthSync() > 16384)
      throw StateError('Invalid external-backup metadata');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> _configuration(MunshiDatabase db) async {
    final rows = await db
        .customSelect(
          "SELECT id,actor_id,detail FROM auth_events WHERE action='external_backup' ORDER BY id DESC LIMIT 1",
        )
        .get();
    if (rows.isEmpty) return null;
    final row = rows.single,
        data = jsonDecode(row.read<String>('detail')) as Map<String, dynamic>;
    if (data['format'] != 1 ||
        data['enabled'] is! bool ||
        data['actor'] != row.read<String>('actor_id') ||
        data['generation'] is! String ||
        (data['enabled'] == true &&
            (data['path'] is! String || data['marker'] is! String)))
      throw StateError('Invalid external configuration');
    return {...data, 'revision': row.read<int>('id')};
  }

  Map<String, dynamic>? _load() {
    if (FileSystemEntity.typeSync(_state.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      return null;
    final state = _json(_state);
    if (state['format'] != 1 ||
        state['config'] is! String ||
        state['due'] is! int ||
        state['observed'] is! int ||
        !['due', 'running', 'failed', 'verified'].contains(state['phase']) ||
        (state['pending'] != null &&
            !RegExp(
              r'^external-[a-f0-9]{32}$',
            ).hasMatch(state['pending'] as String)) ||
        (state['success'] != null && state['success'] is! int))
      throw StateError('Invalid external state');
    return state;
  }

  Map<String, dynamic> _initial(Map<String, dynamic> config) => {
    'format': 1,
    'config': _hash(config),
    'due': nowMillis(),
    'observed': nowMillis(),
    'phase': 'due',
  };
  ExternalBackupStatus _view(
    Map<String, dynamic>? config,
    Map<String, dynamic>? state, {
    String? phase,
  }) => ExternalBackupStatus(
    enabled: config?['enabled'] as bool? ?? false,
    revision: config?['revision'] as int? ?? 0,
    destination: config?['path'] as String?,
    phase:
        phase ??
        (config == null
            ? 'unconfigured'
            : config['enabled'] == false
            ? 'disabled'
            : state?['phase'] as String? ?? 'due'),
    lastSuccessUtc: state?['success'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            state!['success'] as int,
            isUtc: true,
          ).toIso8601String(),
    nextDueUtc: state?['due'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            state!['due'] as int,
            isUtc: true,
          ).toIso8601String(),
  );
  Future<bool> _eligible(MunshiDatabase db, Map<String, dynamic> config) async {
    if (config['generation'] !=
        Authentication(db, local.runtime).recoveryGeneration.stamp())
      return false;
    return (await db
            .customSelect(
              "SELECT id FROM auth_users WHERE id=? AND role='admin' AND active=1",
              variables: [Variable.withString(config['actor'] as String)],
            )
            .get())
        .isNotEmpty;
  }

  Directory _check(Map<String, dynamic> config) {
    final root = _destination(config['path'] as String);
    final marker = _json(File('${root.path}/target.json'));
    if (marker['format'] != 1 ||
        marker['shop'] != _shopKey() ||
        marker['nonce'] != config['marker'])
      throw StateError('Destination identity changed');
    final snapshots = Directory('${root.path}/snapshots');
    if (FileSystemEntity.typeSync(snapshots.path, followLinks: false) !=
        FileSystemEntityType.directory)
      throw StateError('Destination snapshots unavailable');
    return snapshots;
  }

  Future<void> _health(
    Map<String, dynamic> config,
    Map<String, dynamic>? state,
  ) async {
    final root = _check(config);
    if (state?['verifiedRequest'] != null) {
      final manifest = await local.owner.backups.validate(
        Directory(
          '${root.path}/${local._key(state!['verifiedRequest'] as String)}',
        ),
      );
      if (manifest.databaseSha256 != state['sha256'])
        throw StateError('Verified external copy changed');
    }
  }

  Future<ExternalBackupStatus> review(
    String session,
    String requestId, {
    required bool enabled,
    required String path,
    required int expectedRevision,
  }) => local.owner.use((db) async {
    final auth = Authentication(db, local.runtime),
        actor = await local._admin(session, Authentication(db, local.runtime));
    if (requestId.isEmpty || requestId.length > 160)
      throw ArgumentError('Request required');
    local._prepare();
    String? target, nonce;
    if (enabled) {
      final parent = _destination(path), key = _shopKey();
      final root = Directory(
        '${parent.path}/MunshiBackups-${key.substring(0, 16)}',
      );
      local._directory(root);
      _destination(root.path);
      final marker = File('${root.path}/target.json');
      if (FileSystemEntity.typeSync(marker.path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        await local._write(marker, {
          'format': 1,
          'shop': key,
          'nonce': secureHex(32),
        });
      }
      final data = _json(marker);
      if (data['format'] != 1 ||
          data['shop'] != key ||
          data['nonce'] is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(data['nonce'] as String))
        throw StateError('Invalid destination identity');
      nonce = data['nonce'] as String;
      target = root.path;
      local._directory(Directory('${root.path}/snapshots'));
    }
    final detail = {
      'format': 1,
      'enabled': enabled,
      'actor': actor,
      'generation': auth.recoveryGeneration.stamp(),
      'path': target,
      'marker': nonce,
    };
    final fingerprint = _hash([detail, expectedRevision]);
    await db.transaction(() async {
      final prior = await db
          .customSelect(
            'SELECT * FROM auth_requests WHERE id=?',
            variables: [Variable.withString(requestId)],
          )
          .get();
      if (prior.isNotEmpty) {
        if (prior.single.read<String>('action') != 'external_backup' ||
            prior.single.read<String>('fingerprint') != fingerprint)
          throw AuthenticationFailure('External request conflict');
        return;
      }
      if (((await _configuration(db))?['revision'] ?? 0) != expectedRevision)
        throw AuthenticationFailure('Review current destination');
      final entered =
          (await db
                  .customSelect(
                    'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
                  )
                  .getSingle())
              .read<int>('clock_highwater_ms');
      await db.customStatement(
        'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
        [entered, actor, 'external_backup', actor, jsonEncode(detail)],
      );
      await db.customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
        requestId,
        'external_backup',
        actor,
        fingerprint,
      ]);
    });
    fault?.call(ExternalBackupBoundary.configured);
    final config = (await _configuration(db))!, old = _load();
    final state = old?['config'] == _hash(config) ? old! : _initial(config);
    await local._write(_state, state);
    return _view(config, state);
  });
  Future<ExternalBackupStatus> status(String session) =>
      local.owner.use((db) async {
        await local._admin(session, Authentication(db, local.runtime));
        local._prepare();
        final config = await _configuration(db), old = _load();
        final state = config != null && old?['config'] == _hash(config)
            ? old
            : null;
        if (config != null && config['enabled'] == true) {
          if (!await _eligible(db, config))
            return _view(config, state, phase: 'paused');
          try {
            await _health(config, state);
          } catch (_) {
            return _view(config, state, phase: 'unavailable');
          }
        }
        return _view(config, state);
      });
  Future<ExternalBackupStatus> copyNow(String session) =>
      local.owner.use((db) async {
        await local._admin(session, Authentication(db, local.runtime));
        return _run(db, force: true);
      });
  Future<ExternalBackupStatus> tick() => local.owner.use((db) => _run(db));
  Future<ExternalBackupStatus> _run(
    MunshiDatabase db, {
    bool force = false,
  }) async {
    local._prepare();
    final config = await _configuration(db);
    if (config == null || config['enabled'] == false)
      return _view(config, null);
    if (!await _eligible(db, config))
      return _view(config, null, phase: 'paused');
    final old = _load();
    var state = old != null && old['config'] == _hash(config)
        ? old
        : _initial(config);
    final now = nowMillis();
    if (now < (state['observed'] as int))
      return _view(config, state, phase: 'clock');
    if (!force && now < (state['due'] as int) && state['pending'] == null) {
      try {
        await _health(config, state);
      } catch (_) {
        return _view(config, state, phase: 'unavailable');
      }
      return _view(config, state);
    }
    final request = state['pending'] as String? ?? 'external-${secureHex(16)}';
    state = {...state, 'observed': now, 'pending': request, 'phase': 'running'};
    await local._write(_state, state);
    try {
      fault?.call(ExternalBackupBoundary.pendingSaved);
      final snapshots = _check(
        config,
      ); // Fail before producing extra local copies when media is absent.
      await local._create(db, config['actor'] as String, request);
      fault?.call(ExternalBackupBoundary.localSaved);
      final source = Directory(
            '${local._snapshots.path}/${local._key(request)}',
          ),
          manifest = await local.owner.backups.validate(source);
      final destination = Directory('${snapshots.path}/${local._key(request)}');
      if (FileSystemEntity.typeSync(destination.path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        final stage = snapshots.createTempSync('.partial-');
        for (final name in ['shop.sqlite', 'manifest.json']) {
          await _copy(
            File('${source.path}/$name'),
            File('${stage.path}/$name'),
          );
        }
        fault?.call(ExternalBackupBoundary.copied);
        if ((await local.owner.backups.validate(stage)).databaseSha256 !=
            manifest.databaseSha256)
          throw StateError('External copy mismatch');
        await local._testRestore(stage, manifest, config['actor'] as String);
        fault?.call(ExternalBackupBoundary.validated);
        _check(config);
        await stage.rename(destination.path);
        fault?.call(ExternalBackupBoundary.published);
      }
      if ((await local.owner.backups.validate(destination)).databaseSha256 !=
          manifest.databaseSha256)
        throw StateError('Published copy mismatch');
      await local._testRestore(
        destination,
        manifest,
        config['actor'] as String,
      );
      _check(config);
      final finished = nowMillis();
      if (finished < now) throw StateError('Clock moved backwards');
      final proofs = Directory('${local._root.path}/external-results');
      local._directory(proofs);
      final proofFile = File('${proofs.path}/${local._key(request)}.json');
      final record = local._read(
        File('${local._records.path}/${local._key(request)}.json'),
      );
      final proof = {
        'format': 1,
        'request': request,
        'destination': config['path'],
        'marker': config['marker'],
        'sequence': record['sequence'],
        'sha256': manifest.databaseSha256,
        'contentSha256': manifest.contentSha256,
        'verifiedUtc': DateTime.now().toUtc().toIso8601String(),
      };
      if (FileSystemEntity.typeSync(proofFile.path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        await local._write(proofFile, proof);
      } else {
        final oldProof = _json(proofFile);
        if (DateTime.tryParse(oldProof['verifiedUtc'] as String)?.isUtc != true)
          throw StateError('Invalid external verification time');
        for (final field in [
          'format',
          'request',
          'destination',
          'marker',
          'sequence',
          'sha256',
          'contentSha256',
        ]) {
          if (oldProof[field] != proof[field])
            throw StateError('External verification provenance changed');
        }
      }
      fault?.call(ExternalBackupBoundary.proofSaved);
      state = {
        ...state,
        'pending': null,
        'phase': 'verified',
        'success': finished,
        'observed': finished,
        'due': finished + 86400000,
        'verifiedRequest': request,
        'sha256': manifest.databaseSha256,
      };
      await local._write(_state, state);
      fault?.call(ExternalBackupBoundary.resultSaved);
    } catch (_) {
      final saved = _load();
      if (saved?['phase'] == 'verified' && saved?['verifiedRequest'] == request)
        return _view(config, saved);
      state = {
        ...state,
        'pending': null,
        'phase': 'failed',
        'due': now + 60000,
      };
      await local._write(_state, state);
    }
    return _view(config, state);
  }

  Future<void> _copy(File source, File destination) async {
    final input = await source.open();
    RandomAccessFile? output;
    try {
      output = await destination.open(mode: FileMode.write);
      while (true) {
        final block = await input.read(128 * 1024);
        if (block.isEmpty) break;
        await output.writeFrom(block);
      }
      await output.flush();
    } finally {
      await input.close();
      await output?.close();
    }
  }
}
