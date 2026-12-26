part of 'local_backups.dart';

enum ScheduleBoundary { configured, pendingSaved, backupFinished, resultSaved }

class BackupScheduleStatus {
  final bool enabled;
  final int intervalMinutes, revision;
  final String phase;
  final String? nextDueUtc, lastAttemptUtc, lastSuccessUtc;
  final LocalBackupStatus? localStatus;
  const BackupScheduleStatus({
    this.enabled = false,
    this.intervalMinutes = 30,
    this.revision = 0,
    this.phase = 'unconfigured',
    this.nextDueUtc,
    this.lastAttemptUtc,
    this.lastSuccessUtc,
    this.localStatus,
  });
}

/// Only a reviewed backup event in the active database authorizes the unattended
/// path. No public arbitrary actor/callback bypass of LocalBackups.create.
class BackupSchedule {
  final LocalBackups backups;
  final int Function() nowMillis;
  final void Function(ScheduleBoundary)? fault;
  BackupSchedule(this.backups, {int Function()? nowMillis, this.fault})
    : nowMillis =
          nowMillis ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch);
  File get _state => File('${backups._root.path}/schedule-state.json');
  static const intervals = [15, 30, 60, 240];

  Future<Map<String, dynamic>?> _configuration(MunshiDatabase db) async {
    final rows = await db
        .customSelect(
          "SELECT id,actor_id,detail FROM auth_events WHERE action='backup_schedule' ORDER BY id DESC LIMIT 1",
        )
        .get();
    if (rows.isEmpty) return null;
    final row = rows.single,
        data = jsonDecode(row.read<String>('detail')) as Map<String, dynamic>;
    if (data['format'] != 1 ||
        data['enabled'] is! bool ||
        !intervals.contains(data['minutes']) ||
        data['generation'] is! String ||
        data['actor'] != row.read<String>('actor_id'))
      throw StateError('Invalid backup schedule');
    return {...data, 'revision': row.read<int>('id')};
  }

  String _identity(Map<String, dynamic> config) =>
      sha256.convert(utf8.encode(jsonEncode(config))).toString();
  Map<String, dynamic>? _load() {
    if (FileSystemEntity.typeSync(_state.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      return null;
    if (FileSystemEntity.typeSync(_state.path, followLinks: false) !=
            FileSystemEntityType.file ||
        _state.lengthSync() > 16384)
      throw StateError('Invalid schedule state');
    final data = jsonDecode(_state.readAsStringSync()) as Map<String, dynamic>;
    if (data['format'] != 1 ||
        data['config'] is! String ||
        data['observed'] is! int ||
        data['due'] is! int ||
        data['sequence'] is! int ||
        (data['sequence'] as int) < 0 ||
        !['due', 'running', 'failed', 'verified'].contains(data['phase']) ||
        (data['pending'] != null && data['pending'] is! String) ||
        (data['attempt'] != null && data['attempt'] is! int) ||
        (data['success'] != null && data['success'] is! int))
      throw StateError('Invalid schedule state');
    return data;
  }

  Map<String, dynamic> _initial(Map<String, dynamic> config, int now) => {
    'format': 1,
    'config': _identity(config),
    'observed': now,
    'due': now,
    'sequence': 0,
    'phase': 'due',
  };
  String? _utc(Object? ms) => ms == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          ms as int,
          isUtc: true,
        ).toIso8601String();
  BackupScheduleStatus _view(
    Map<String, dynamic>? config,
    Map<String, dynamic>? state, {
    String? phase,
    LocalBackupStatus? localStatus,
  }) => BackupScheduleStatus(
    enabled: config?['enabled'] as bool? ?? false,
    intervalMinutes: config?['minutes'] as int? ?? 30,
    revision: config?['revision'] as int? ?? 0,
    phase:
        phase ??
        (config == null
            ? 'unconfigured'
            : config['enabled'] == false
            ? 'disabled'
            : state?['phase'] as String? ?? 'due'),
    nextDueUtc: _utc(state?['due']),
    lastAttemptUtc: _utc(state?['attempt']),
    lastSuccessUtc: _utc(state?['success']),
    localStatus: localStatus,
  );
  Future<bool> _eligible(MunshiDatabase db, Map<String, dynamic> config) async {
    final auth = Authentication(db, backups.runtime);
    if (config['generation'] != auth.recoveryGeneration.stamp()) return false;
    final author = await db
        .customSelect(
          "SELECT id FROM auth_users WHERE id=? AND role='admin' AND active=1",
          variables: [Variable.withString(config['actor'] as String)],
        )
        .get();
    return author.isNotEmpty;
  }

  Future<BackupScheduleStatus> status(String session) =>
      backups.owner.use((db) async {
        await backups._admin(session, Authentication(db, backups.runtime));
        backups._prepare();
        final config = await _configuration(db), stored = _load();
        final state = config != null && stored?['config'] == _identity(config)
            ? stored
            : null;
        return _view(
          config,
          state,
          phase:
              config != null &&
                  config['enabled'] == true &&
                  !await _eligible(db, config)
              ? 'paused'
              : null,
        );
      });

  Future<BackupScheduleStatus> review(
    String session,
    String requestId, {
    required bool enabled,
    required int minutes,
    required int expectedRevision,
  }) => backups.owner.use((db) async {
    if (requestId.isEmpty ||
        requestId.length > 160 ||
        !intervals.contains(minutes))
      throw ArgumentError('Invalid schedule review');
    final auth = Authentication(db, backups.runtime),
        actor = await backups._admin(
          session,
          Authentication(db, backups.runtime),
        );
    final detail = {
      'format': 1,
      'enabled': enabled,
      'minutes': minutes,
      'actor': actor,
      'generation': auth.recoveryGeneration.stamp(),
    };
    final fingerprint = sha256
        .convert(utf8.encode(jsonEncode([detail, expectedRevision])))
        .toString();
    await db.transaction(() async {
      final prior = await db
          .customSelect(
            'SELECT * FROM auth_requests WHERE id=?',
            variables: [Variable.withString(requestId)],
          )
          .get();
      if (prior.isNotEmpty) {
        if (prior.single.read<String>('action') != 'backup_schedule' ||
            prior.single.read<String>('fingerprint') != fingerprint)
          throw AuthenticationFailure('Schedule request conflict');
        return;
      }
      if (((await _configuration(db))?['revision'] ?? 0) != expectedRevision)
        throw AuthenticationFailure('Review the current schedule');
      final clock =
          (await db
                  .customSelect(
                    'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
                  )
                  .getSingle())
              .read<int>('clock_highwater_ms');
      await db.customStatement(
        'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
        [clock, actor, 'backup_schedule', actor, jsonEncode(detail)],
      );
      await db.customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
        requestId,
        'backup_schedule',
        actor,
        fingerprint,
      ]);
    });
    fault?.call(ScheduleBoundary.configured);
    final config = (await _configuration(db))!;
    backups._prepare();
    final old = _load();
    final state = old?['config'] == _identity(config)
        ? old!
        : _initial(config, nowMillis());
    await backups._write(_state, state);
    return _view(config, state);
  });

  /// App-owned timer capability: only the current reviewed, eligible schedule
  /// may create a local snapshot. It cannot restore, prune or refresh sessions.
  Future<BackupScheduleStatus> tick() => backups.owner.use((db) async {
    backups._prepare();
    final config = await _configuration(db);
    if (config == null || config['enabled'] == false)
      return _view(config, null);
    if (!await _eligible(db, config))
      return _view(config, null, phase: 'paused');
    final stored = _load();
    final now = nowMillis();
    var state = stored != null && stored['config'] == _identity(config)
        ? stored
        : _initial(config, now);
    if (now < (state['observed'] as int))
      return _view(config, state, phase: 'clock');
    if (now < (state['due'] as int) && state['pending'] == null)
      return _view(config, state);
    final sequence = state['pending'] == null
        ? (state['sequence'] as int) + 1
        : state['sequence'] as int;
    final request =
        state['pending'] as String? ??
        'scheduled-${config['revision']}-${secureHex(16)}';
    state = {
      ...state,
      'observed': now,
      'sequence': sequence,
      'pending': request,
      'phase': 'running',
      'attempt': now,
    };
    await backups._write(_state, state);
    LocalBackupStatus? completed;
    try {
      fault?.call(ScheduleBoundary.pendingSaved);
      completed = await backups._create(db, config['actor'] as String, request);
      fault?.call(ScheduleBoundary.backupFinished);
      final finished = nowMillis();
      if (finished < now)
        throw StateError('Clock moved backwards during backup');
      state = {
        ...state,
        'observed': finished,
        'pending': null,
        'phase': 'verified',
        'success': finished,
        'due': finished + (config['minutes'] as int) * 60000,
      };
      await backups._write(_state, state);
      fault?.call(ScheduleBoundary.resultSaved);
    } catch (_) {
      // Process death preserves the pending key. A caught failed attempt may
      // start a fresh snapshot after a bounded retry delay, retaining evidence.
      final saved = _load();
      if (saved?['phase'] == 'verified' && saved?['sequence'] == sequence)
        return _view(config, saved, localStatus: completed);
      state = {
        ...state,
        'phase': 'failed',
        'pending': null,
        'due': now + 60000,
      };
      await backups._write(_state, state);
    }
    return _view(config, state, localStatus: completed);
  });
}
