part of 'local_backups.dart';

enum CleanupBoundary {
  authorized,
  intentSaved,
  moved,
  staged,
  committed,
  retired,
  fileDeleted,
  purged,
  resultSaved,
}

class CleanupPlan {
  final Map<String, dynamic> data;
  CleanupPlan._(Map<String, dynamic> value)
    : data = Map.unmodifiable({
        ...value,
        'targets': List<Map<String, dynamic>>.unmodifiable(
          (value['targets'] as List).map(
            (e) => Map<String, dynamic>.unmodifiable(e as Map),
          ),
        ),
      });
  String get id => data['id'] as String;
  String get fingerprint =>
      sha256.convert(utf8.encode(jsonEncode(data))).toString();
  int get count => (data['targets'] as List).length;
  List<Map<String, dynamic>> get targets =>
      List.unmodifiable((data['targets'] as List).cast<Map<String, dynamic>>());
}

class CleanupResult {
  final String id, outcome;
  final int count;
  const CleanupResult(this.id, this.outcome, this.count);
}

/// E-09: explicit Admin + fresh PIN; local copies only, no automatic pruning.
class RetentionCleanup {
  final LocalBackups local;
  final DateTime Function() now;
  final void Function(CleanupBoundary)? fault;
  final void Function()? rollbackMoved;
  RetentionCleanup(
    this.local, {
    DateTime Function()? now,
    this.fault,
    this.rollbackMoved,
  }) : now = now ?? (() => DateTime.now().toUtc());
  Directory get _root => Directory('${local._root.path}/retention');
  Map<String, dynamic> _read(File file) {
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        file.lengthSync() > 1048576)
      throw StateError('Invalid cleanup journal');
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  CleanupPlan _plan(Map<String, dynamic> data) {
    if (data['format'] != 1 ||
        !RegExp(r'^cleanup-[a-f0-9]{32}$').hasMatch(data['id'] as String) ||
        data['actor'] is! String ||
        data['latest'] is! int ||
        data['days'] is! int ||
        data['created'] is! int ||
        data['security'] is! int ||
        data['financial'] is! int ||
        data['generation'] is! String ||
        data['session'] is! String ||
        data['targets'] is! List ||
        (data['targets'] as List).isEmpty ||
        (data['targets'] as List).length > 50)
      throw StateError('Invalid cleanup plan');
    final ids = <String>{};
    for (final row in data['targets'] as List) {
      if (row is! Map ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(row['id'] as String) ||
          !ids.add(row['id'] as String))
        throw StateError('Invalid cleanup targets');
      for (final key in ['database', 'manifest', 'content'])
        if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(row[key] as String))
          throw StateError('Invalid cleanup hash');
    }
    return CleanupPlan._(data);
  }

  List<Directory> _jobs() {
    final type = FileSystemEntity.typeSync(_root.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return [];
    if (type != FileSystemEntityType.directory)
      throw StateError('Cleanup root is not regular');
    return [
      for (final e in _root.listSync())
        if (RegExp(
          r'^cleanup-[a-f0-9]{32}$',
        ).hasMatch(e.uri.pathSegments.where((s) => s.isNotEmpty).last))
          if (FileSystemEntity.typeSync(e.path, followLinks: false) ==
              FileSystemEntityType.directory)
            Directory(e.path)
          else
            throw StateError('Linked cleanup job'),
    ];
  }

  Set<String> _held() {
    final result = <String>{};
    for (final job in _jobs()) {
      final file = File('${job.path}/intent.json');
      if (!file.existsSync()) continue;
      final plan = _plan(_read(file)),
          outcome = File('${job.path}/result.json');
      if (outcome.existsSync()) {
        final value = _read(outcome);
        if (value['fingerprint'] != plan.fingerprint ||
            !['committed', 'rolledBack'].contains(value['outcome']))
          throw StateError('Invalid cleanup result');
        if (value['outcome'] == 'rolledBack') continue;
      }
      result.addAll(plan.targets.map((r) => r['id'] as String));
    }
    return result;
  }

  bool get needsAttention {
    try {
      for (final job in _jobs()) {
        final intent = File('${job.path}/intent.json');
        if (!intent.existsSync()) continue;
        final plan = _plan(_read(intent)),
            result = File('${job.path}/result.json');
        if (!result.existsSync()) return true;
        final value = _read(result);
        if (value['fingerprint'] != plan.fingerprint ||
            !['committed', 'rolledBack'].contains(value['outcome']))
          return true;
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  Future<Map<String, String>> _retired(MunshiDatabase db) async {
    final result = retiredCleanupInventory(local.owner.home);
    for (final row
        in await db
            .customSelect(
              "SELECT detail FROM auth_events WHERE action='retention_retired'",
            )
            .get()) {
      final data =
          jsonDecode(row.read<String>('detail')) as Map<String, dynamic>;
      for (final entry in data['targets'] as List) {
        if (result.containsKey(entry['id']) &&
            result[entry['id']] != entry['database']) {
          throw StateError('Conflicting retired-copy provenance');
        }
        result[entry['id'] as String] = entry['database'] as String;
      }
    }
    return result;
  }

  Future<int> _clock(MunshiDatabase db) async {
    final high =
        (await db
                .customSelect(
                  'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
                )
                .getSingle())
            .read<int>('clock_highwater_ms');
    final value = local.runtime.now(high);
    await db.customStatement(
      'UPDATE auth_state SET clock_highwater_ms=? WHERE id=1',
      [value],
    );
    return value;
  }

  Future<void> _audit(
    MunshiDatabase db,
    String action,
    CleanupPlan plan,
  ) async {
    final id = '$action-${plan.id}';
    final prior = await db
        .customSelect(
          'SELECT fingerprint FROM auth_requests WHERE id=?',
          variables: [Variable.withString(id)],
        )
        .get();
    if (prior.isNotEmpty) {
      if (prior.single.read<String>('fingerprint') != plan.fingerprint)
        throw StateError('Cleanup audit conflict');
      return;
    }
    await db.customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
      id,
      action,
      plan.data['actor'],
      plan.fingerprint,
    ]);
    await db.customStatement(
      'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
      [
        await _clock(db),
        plan.data['actor'],
        action,
        plan.id,
        jsonEncode({...plan.data, 'fingerprint': plan.fingerprint}),
      ],
    );
  }

  Future<List<Map<String, dynamic>>> _targets(
    MunshiDatabase db,
    String session,
    int latest,
    int days,
  ) async {
    final preview = await BackupRetentionPreview(
      local,
      now: now,
    )._preview(db, session, keepLatest: latest, keepDays: days);
    final selected = preview.items
        .where((e) => e.source == 'local' && e.candidate)
        .toList()
        .reversed
        .take(50);
    final result = <Map<String, dynamic>>[];
    for (final item in selected) {
      final dir = Directory('${local._snapshots.path}/${item.id}'),
          manifest = await local.owner.adapters.validate(dir);
      result.add({
        'id': item.id,
        'verifiedUtc': item.verifiedUtc,
        'database': manifest.databaseSha256,
        'content': manifest.contentSha256,
        'manifest':
            (await sha256
                    .bind(File('${dir.path}/manifest.json').openRead())
                    .first)
                .toString(),
      });
    }
    return result;
  }

  Future<CleanupPlan> freeze(String session, int latest, int days) =>
      local.owner.use((db) async {
        await recoverInside(db);
        final actor = await local._admin(
              session,
              Authentication(db, local.runtime),
            ),
            targets = await _targets(db, session, latest, days);
        if (targets.isEmpty)
          throw StateError('No eligible local cleanup candidates');
        final state = await db
            .customSelect('SELECT * FROM auth_state WHERE id=1')
            .getSingle();
        final plan = _plan({
          'format': 1,
          'id': 'cleanup-${secureHex(16)}',
          'actor': actor,
          'latest': latest,
          'days': days,
          'created': await _clock(db),
          'security': state.read<int>('security_revision'),
          'session': sha256.convert(utf8.encode(session)).toString(),
          'financial': state.read<int>('financial_revision'),
          'generation': Authentication(
            db,
            local.runtime,
          ).recoveryGeneration.stamp(),
          'targets': targets,
        });
        await db.transaction(() => _audit(db, 'retention_plan', plan));
        return plan;
      });
  Future<void> _frozen(MunshiDatabase db, CleanupPlan plan) async {
    final row = await db
        .customSelect(
          'SELECT fingerprint FROM auth_requests WHERE id=? AND action=?',
          variables: [
            Variable.withString('retention_plan-${plan.id}'),
            Variable.withString('retention_plan'),
          ],
        )
        .get();
    if (row.length != 1 ||
        row.single.read<String>('fingerprint') != plan.fingerprint)
      throw AuthenticationFailure('Unrecognized cleanup plan');
  }

  Future<void> _live(
    MunshiDatabase db,
    String session,
    CleanupPlan plan,
    int deadline,
  ) async {
    final actor = await local._admin(
          session,
          Authentication(db, local.runtime),
        ),
        state = await db
            .customSelect('SELECT * FROM auth_state WHERE id=1')
            .getSingle();
    if (actor != plan.data['actor'] ||
        sha256.convert(utf8.encode(session)).toString() !=
            plan.data['session'] ||
        state.read<int>('security_revision') != plan.data['security'] ||
        state.read<int>('financial_revision') != plan.data['financial'] ||
        Authentication(db, local.runtime).recoveryGeneration.stamp() !=
            plan.data['generation'] ||
        await _clock(db) > deadline)
      throw AuthenticationFailure('Cleanup review expired or changed');
  }

  Future<CleanupResult> apply(String session, CleanupPlan plan, String pin) =>
      local.owner.use((db) async {
        final actor = await local._admin(
          session,
          Authentication(db, local.runtime),
        );
        await _frozen(db, plan);
        if (actor != plan.data['actor']) throw AuthenticationFailure();
        final job = Directory('${_root.path}/${plan.id}');
        if (File('${job.path}/intent.json').existsSync()) {
          final saved = _plan(_read(File('${job.path}/intent.json')));
          if (saved.fingerprint != plan.fingerprint)
            throw StateError('Cleanup request conflict');
          await _recoverJob(db, job, saved);
          final result = _read(File('${job.path}/result.json'));
          if (result['outcome'] != 'committed')
            throw StateError('Cleanup rolled back; create a new review');
          return CleanupResult(plan.id, 'committed', plan.count);
        }
        await _live(db, session, plan, (plan.data['created'] as int) + 300000);
        if (jsonEncode(
              await _targets(
                db,
                session,
                plan.data['latest'] as int,
                plan.data['days'] as int,
              ),
            ) !=
            jsonEncode(plan.targets))
          throw AuthenticationFailure('Cleanup targets changed');
        final auth = Authentication(db, local.runtime),
            user = await auth.current(session);
        final username =
            (await db
                    .customSelect(
                      'SELECT username FROM auth_users WHERE id=?',
                      variables: [Variable.withString(user.id)],
                    )
                    .getSingle())
                .read<String>('username');
        final fresh = await auth.login(username, pin);
        try {
          if ((await auth.current(fresh)).id != actor)
            throw AuthenticationFailure();
        } finally {
          await auth.logout(fresh);
        }
        final deadline = (await _clock(db)) + 30000;
        await _live(db, session, plan, deadline);
        await db.transaction(() => _audit(db, 'retention_authorized', plan));
        fault?.call(CleanupBoundary.authorized);
        local._prepare();
        local._directory(_root);
        local._directory(job);
        local._directory(Directory('${job.path}/copies'));
        await local._write(File('${job.path}/intent.json'), plan.data);
        fault?.call(CleanupBoundary.intentSaved);
        var committed = false;
        try {
          for (final row in plan.targets) {
            final source = Directory('${local._snapshots.path}/${row['id']}'),
                staged = Directory('${job.path}/copies/${row['id']}');
            await _validate(source, row);
            _within(local._snapshots, source);
            _within(
              Directory('${job.path}/copies'),
              Directory('${staged.parent.path}'),
            );
            if (FileSystemEntity.typeSync(staged.path, followLinks: false) !=
                FileSystemEntityType.notFound)
              throw StateError('Cleanup stage exists');
            await source.rename(staged.path);
            fault?.call(CleanupBoundary.moved);
          }
          fault?.call(CleanupBoundary.staged);
          await _live(db, session, plan, deadline);
          for (final row in plan.targets) {
            await _validate(Directory('${job.path}/copies/${row['id']}'), row);
          }
          await _live(db, session, plan, deadline);
          await local._write(File('${job.path}/commit.json'), {
            'fingerprint': plan.fingerprint,
          });
          committed = true;
          fault?.call(CleanupBoundary.committed);
          await _finish(db, job, plan);
          return CleanupResult(plan.id, 'committed', plan.count);
        } catch (_) {
          if (!committed) await _rollback(db, job, plan);
          rethrow;
        }
      });
  void _within(Directory root, Directory directory) {
    if (FileSystemEntity.typeSync(root.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        FileSystemEntity.typeSync(directory.path, followLinks: false) !=
            FileSystemEntityType.directory)
      throw StateError('Regular cleanup paths required');
    final base = root.resolveSymbolicLinksSync(),
        target = directory.resolveSymbolicLinksSync();
    final home = local.owner.home.resolveSymbolicLinksSync();
    if (!base.startsWith('$home${Platform.pathSeparator}') ||
        (target != home &&
            !target.startsWith('$home${Platform.pathSeparator}')))
      throw StateError('Cleanup path escaped application home');
    if (target != base && !target.startsWith('$base${Platform.pathSeparator}'))
      throw StateError('Cleanup path escaped root');
  }

  Future<void> _validate(Directory dir, Map<String, dynamic> row) async {
    final manifest = await local.owner.adapters.validate(dir);
    if (manifest.databaseSha256 != row['database'] ||
        manifest.contentSha256 != row['content'] ||
        (await sha256.bind(File('${dir.path}/manifest.json').openRead()).first)
                .toString() !=
            row['manifest'])
      throw StateError('Cleanup files changed');
  }

  Future<void> _authorized(MunshiDatabase db, CleanupPlan plan) async {
    await _frozen(db, plan);
    final prior = await db
        .customSelect(
          'SELECT fingerprint FROM auth_requests WHERE id=?',
          variables: [Variable.withString('retention_authorized-${plan.id}')],
        )
        .get();
    if (prior.length != 1 ||
        prior.single.read<String>('fingerprint') != plan.fingerprint ||
        Authentication(db, local.runtime).recoveryGeneration.stamp() !=
            plan.data['generation'])
      throw StateError('Cleanup authorization missing or restored');
  }

  Future<void> _rollback(
    MunshiDatabase db,
    Directory job,
    CleanupPlan plan,
  ) async {
    for (final row in plan.targets) {
      final source = Directory('${local._snapshots.path}/${row['id']}'),
          staged = Directory('${job.path}/copies/${row['id']}');
      if (FileSystemEntity.typeSync(staged.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        await _validate(staged, row);
        _within(Directory('${job.path}/copies'), staged);
        if (FileSystemEntity.typeSync(source.path, followLinks: false) !=
            FileSystemEntityType.notFound)
          throw StateError('Rollback source collision');
        await staged.rename(source.path);
        rollbackMoved?.call();
      } else {
        await _validate(source, row);
      }
    }
    await db.transaction(() => _audit(db, 'retention_rolled_back', plan));
    await local._write(File('${job.path}/result.json'), {
      'fingerprint': plan.fingerprint,
      'outcome': 'rolledBack',
    });
  }

  Future<void> _finish(
    MunshiDatabase db,
    Directory job,
    CleanupPlan plan,
  ) async {
    await _authorized(db, plan);
    await db.transaction(() => _audit(db, 'retention_retired', plan));
    fault?.call(CleanupBoundary.retired);
    final copies = Directory('${job.path}/copies');
    for (final row in plan.targets) {
      if (FileSystemEntity.typeSync(
            '${local._snapshots.path}/${row['id']}',
            followLinks: false,
          ) !=
          FileSystemEntityType.notFound)
        throw StateError('Retired source reappeared');
      final dir = Directory('${copies.path}/${row['id']}');
      if (FileSystemEntity.typeSync(dir.path, followLinks: false) ==
          FileSystemEntityType.notFound)
        continue;
      _within(copies, dir);
      for (final entry in dir.listSync())
        if (![
              'shop.sqlite',
              'manifest.json',
            ].contains(entry.uri.pathSegments.last) ||
            FileSystemEntity.typeSync(entry.path, followLinks: false) !=
                FileSystemEntityType.file)
          throw StateError('Unknown cleanup material');
      for (final name in ['shop.sqlite', 'manifest.json']) {
        final file = File('${dir.path}/$name');
        if (FileSystemEntity.typeSync(file.path, followLinks: false) ==
            FileSystemEntityType.notFound)
          continue;
        final expected = row[name == 'shop.sqlite' ? 'database' : 'manifest'];
        if ((await sha256.bind(file.openRead()).first).toString() != expected)
          throw StateError('Purge file changed');
        _within(copies, dir);
        await file.delete();
        fault?.call(CleanupBoundary.fileDeleted);
      }
      await dir.delete();
    }
    fault?.call(CleanupBoundary.purged);
    await db.transaction(() => _audit(db, 'retention_completed', plan));
    await local._write(File('${job.path}/result.json'), {
      'fingerprint': plan.fingerprint,
      'outcome': 'committed',
    });
    fault?.call(CleanupBoundary.resultSaved);
  }

  Future<void> _recoverJob(
    MunshiDatabase db,
    Directory job,
    CleanupPlan plan,
  ) async {
    final result = File('${job.path}/result.json');
    if (result.existsSync()) {
      final value = _read(result);
      if (value['fingerprint'] != plan.fingerprint ||
          !['committed', 'rolledBack'].contains(value['outcome']))
        throw StateError('Invalid cleanup result');
      return;
    }
    final commit = File('${job.path}/commit.json');
    if (commit.existsSync()) {
      if (_read(commit)['fingerprint'] != plan.fingerprint)
        throw StateError('Cleanup commit mismatch');
      await _finish(db, job, plan);
    } else {
      await _authorized(db, plan);
      await _rollback(db, job, plan);
    }
  }

  Future<List<CleanupResult>> recover() => local.owner.use(recoverInside);
  Future<List<CleanupResult>> recoverInside(MunshiDatabase db) async {
    final results = <CleanupResult>[];
    for (final job in _jobs()) {
      final intent = File('${job.path}/intent.json');
      if (!intent.existsSync()) continue;
      final plan = _plan(_read(intent));
      if (job.uri.pathSegments.where((s) => s.isNotEmpty).last != plan.id)
        throw StateError('Cleanup job path mismatch');
      await _recoverJob(db, job, plan);
      final result = _read(File('${job.path}/result.json'));
      results.add(
        CleanupResult(plan.id, result['outcome'] as String, plan.count),
      );
    }
    return results;
  }
}
