part of 'application_database.dart';

class RestoreReview {
  final Map<String, dynamic> data;
  RestoreReview._(Map<String, dynamic> value) : data = Map.unmodifiable(value);
  String get id => data['id'] as String;
  String get reason => data['reason'] as String;
  String get candidatePath => data['path'] as String;
  String get databaseHash => data['database'] as String;
  String get fingerprint =>
      sha256.convert(utf8.encode(jsonEncode(data))).toString();
  RestoreRequest get _request =>
      RestoreRequest(id, data['actor'] as String, reason, databaseHash);
}

/// E-10 healthy/current-schema restore only. E-11 app repair is not exposed.
/// All review/authority/cutover work uses the same application ownership lease.
class ProtectedRestore {
  final ApplicationDatabase owner;
  final AuthRuntime runtime;
  final void Function(RestoreBoundary)? fault;
  ProtectedRestore(this.owner, this.runtime, {this.fault});
  Directory get _root => Directory('${owner.home.path}/protected-restores');
  void _directory(Directory dir) {
    if (FileSystemEntity.typeSync(dir.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      dir.createSync();
    if (FileSystemEntity.typeSync(dir.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        dir.resolveSymbolicLinksSync() !=
            '${owner.home.resolveSymbolicLinksSync()}${Platform.pathSeparator}protected-restores') {
      throw StateError('Regular protected restore directory required');
    }
  }

  Map<String, dynamic> _read(File file) {
    if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file ||
        file.lengthSync() > 1048576) {
      throw StateError('Invalid protected restore evidence');
    }
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  Future<int> _clock(MunshiDatabase db) async {
    final high =
        (await db
                .customSelect(
                  'SELECT clock_highwater_ms FROM auth_state WHERE id=1',
                )
                .getSingle())
            .read<int>('clock_highwater_ms');
    final now = runtime.now(high);
    await db.customStatement(
      'UPDATE auth_state SET clock_highwater_ms=? WHERE id=1',
      [now],
    );
    return now;
  }

  Future<String> _admin(MunshiDatabase db, String session) async {
    final user = await Authentication(db, runtime).current(session);
    if (user.role != 'admin') throw AuthenticationFailure();
    return user.id;
  }

  Future<void> _audit(
    MunshiDatabase db,
    String action,
    RestoreReview review,
  ) async {
    await db.customStatement('INSERT INTO auth_requests VALUES (?,?,?,?)', [
      '$action-${review.id}',
      action,
      review.data['actor'],
      review.fingerprint,
    ]);
    await db.customStatement(
      'INSERT INTO auth_events(entered_ms,actor_id,action,target_id,detail) VALUES (?,?,?,?,?)',
      [
        await _clock(db),
        review.data['actor'],
        action,
        review.id,
        jsonEncode({...review.data, 'fingerprint': review.fingerprint}),
      ],
    );
  }

  Future<RestoreReview> freeze(
    String session,
    Directory candidate,
    String reason,
  ) => owner.use((db) async {
    final actor = await _admin(db, session);
    reason = reason.trim();
    if (reason.isEmpty ||
        reason.length > 1000 ||
        !candidate.isAbsolute ||
        FileSystemEntity.typeSync(candidate.path, followLinks: false) !=
            FileSystemEntityType.directory) {
      throw ArgumentError('An exact backup and restore reason are required');
    }
    await reconcileCleanupForCutover(owner.home, db);
    final path = candidate.resolveSymbolicLinksSync();
    final manifest = await owner.backups.validate(Directory(path));
    final state = await db
        .customSelect('SELECT * FROM auth_state WHERE id=1')
        .getSingle();
    final review = RestoreReview._({
      'format': 1,
      'id': 'reviewed-restore-${secureHex(16)}',
      'actor': actor,
      'path': path,
      'reason': reason,
      'database': manifest.databaseSha256,
      'content': manifest.contentSha256,
      'backupCreatedUtc': manifest.values['createdAtUtc'],
      'manifest':
          (await sha256.bind(File('$path/manifest.json').openRead()).first)
              .toString(),
      'session': sha256.convert(utf8.encode(session)).toString(),
      'security': state.read<int>('security_revision'),
      'financial': state.read<int>('financial_revision'),
      'generation': Authentication(db, runtime).recoveryGeneration.stamp(),
      'created': await _clock(db),
    });
    await db.transaction(() => _audit(db, 'restore_review', review));
    _directory(_root);
    final file = File('${_root.path}/${review.id}.json');
    final temp = File('${file.path}.pending');
    await temp.writeAsString(jsonEncode(review.data), flush: true);
    await temp.rename(file.path);
    return review;
  });

  void _saved(RestoreReview review) {
    _directory(_root);
    if (review.data['format'] != 1 ||
        !RegExp(r'^reviewed-restore-[a-f0-9]{32}$').hasMatch(review.id) ||
        jsonEncode(_read(File('${_root.path}/${review.id}.json'))) !=
            jsonEncode(review.data)) {
      throw StateError('Restore review evidence changed');
    }
  }

  Future<int> _live(
    MunshiDatabase db,
    String session,
    RestoreReview review,
  ) async {
    final actor = await _admin(db, session);
    final state = await db
        .customSelect('SELECT * FROM auth_state WHERE id=1')
        .getSingle();
    final stored = await db
        .customSelect(
          'SELECT fingerprint FROM auth_requests WHERE id=? AND action=?',
          variables: [
            Variable.withString('restore_review-${review.id}'),
            Variable.withString('restore_review'),
          ],
        )
        .get();
    final now = await _clock(db);
    if (actor != review.data['actor'] ||
        sha256.convert(utf8.encode(session)).toString() !=
            review.data['session'] ||
        state.read<int>('security_revision') != review.data['security'] ||
        state.read<int>('financial_revision') != review.data['financial'] ||
        Authentication(db, runtime).recoveryGeneration.stamp() !=
            review.data['generation'] ||
        now >= (review.data['created'] as int) + 300000 ||
        stored.length != 1 ||
        stored.single.read<String>('fingerprint') != review.fingerprint) {
      throw AuthenticationFailure('Restore review expired or changed');
    }
    return now;
  }

  RestoreResult? _outcome(RestoreReview review) {
    final history = Directory('${owner.home.path}/restore-history');
    if (FileSystemEntity.typeSync(history.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      return null;
    if (FileSystemEntity.typeSync(history.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        history.resolveSymbolicLinksSync() !=
            '${owner.home.resolveSymbolicLinksSync()}${Platform.pathSeparator}restore-history')
      throw StateError('Invalid restore history');
    final archive = Directory('${history.path}/restore-${review.id}');
    if (FileSystemEntity.typeSync(archive.path, followLinks: false) ==
        FileSystemEntityType.notFound)
      return null;
    if (FileSystemEntity.typeSync(archive.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        archive.resolveSymbolicLinksSync() !=
            '${history.resolveSymbolicLinksSync()}${Platform.pathSeparator}restore-${review.id}' ||
        jsonEncode(_read(File('${archive.path}/request.json'))) !=
            jsonEncode(review._request.json))
      throw StateError('Restore outcome conflict');
    final result = _read(File('${archive.path}/result.json'));
    return RestoreResult(
      RestoreOutcome.values.byName(result['outcome'] as String),
      archive,
    );
  }

  /// Read-only acknowledgement of a terminal request requires a current Admin;
  /// it cannot replay cutover, even after later postings or restored credentials.
  Future<RestoreResult?> outcome(String session, RestoreReview review) =>
      owner.use((db) async {
        await _admin(db, session);
        _saved(review);
        return _outcome(review);
      });

  Future<List<RestoreReview>> reviews(String session) => owner.use((db) async {
    await _admin(db, session);
    _directory(_root);
    final reviews = <RestoreReview>[];
    for (final file in _root.listSync(followLinks: false)) {
      if (!file.path.endsWith('.json')) continue;
      final review = RestoreReview._(_read(File(file.path)));
      if (file.uri.pathSegments.last != '${review.id}.json')
        throw StateError('Restore review path mismatch');
      _saved(review);
      review._request; // Validate the immutable low-level request contract too.
      reviews.add(review);
    }
    return List.unmodifiable(reviews);
  });

  Future<RestoreResult> apply(
    String session,
    RestoreReview review,
    String pin,
  ) => owner._serial(() async {
    final db = owner._db;
    if (db == null) throw StateError('Healthy database required');
    await _admin(db, session);
    _saved(review);
    final completed = _outcome(review);
    if (completed != null) return completed;
    await _live(db, session, review);
    if ((await db
            .customSelect(
              'SELECT id FROM auth_requests WHERE id=?',
              variables: [
                Variable.withString('restore_authorized-${review.id}'),
              ],
            )
            .get())
        .isNotEmpty) {
      throw AuthenticationFailure(
        'Restore review already used; create a new review',
      );
    }
    final candidate = Directory(review.candidatePath);
    if (FileSystemEntity.typeSync(candidate.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        candidate.resolveSymbolicLinksSync() != review.candidatePath)
      throw StateError('Reviewed backup path changed');
    final manifest = await owner.backups.validate(candidate);
    if (manifest.databaseSha256 != review.databaseHash ||
        manifest.contentSha256 != review.data['content'] ||
        (await sha256
                    .bind(File('${candidate.path}/manifest.json').openRead())
                    .first)
                .toString() !=
            review.data['manifest']) {
      throw StateError('Reviewed backup changed');
    }
    final auth = Authentication(db, runtime);
    final username =
        (await db
                .customSelect(
                  'SELECT username FROM auth_users WHERE id=?',
                  variables: [
                    Variable.withString(review.data['actor'] as String),
                  ],
                )
                .getSingle())
            .read<String>('username');
    final fresh = await auth.login(username, pin);
    try {
      if ((await auth.current(fresh)).id != review.data['actor'])
        throw AuthenticationFailure();
    } finally {
      await auth.logout(fresh);
    }
    final approvedAt = await _live(db, session, review),
        deadline = approvedAt + 30000;
    await reconcileCleanupForCutover(owner.home, db);
    // A review is consumed before any cutover. A pre-intent failure requires a
    // new review; it cannot silently reuse a prior PIN approval.
    await db.transaction(() => _audit(db, 'restore_authorized', review));
    final coordinator = RestoreCoordinator(
      owner.home,
      owner.backups,
      authority: (request) async {
        if (jsonEncode(request.json) != jsonEncode(review._request.json))
          throw AuthenticationFailure();
        await _live(db, session, review);
        if (runtime.now(approvedAt) >= deadline)
          throw AuthenticationFailure('Restore approval expired');
      },
      closeConnections: owner._closeConnection,
      verifyReopen: (file) async {
        await owner.schema.inspectClosed(file, owner.home);
        final probe = owner._connect(file);
        try {
          await probe
              .customSelect('SELECT * FROM recorded_earnings')
              .getSingle();
        } finally {
          await probe.close();
        }
      },
      compatibleSchemas: owner.adapters.stores.values.map(
        (store) => store.schema,
      ),
      fault: (at) {
        if ((at == RestoreBoundary.safetyReady ||
                at == RestoreBoundary.intentSaved) &&
            runtime.now(approvedAt) >= deadline)
          throw AuthenticationFailure('Restore approval expired');
        fault?.call(at);
      },
    );
    try {
      return await coordinator.restore(candidate, review._request);
    } finally {
      await owner._closeConnection();
      if (!Directory('${owner.home.path}/restore-pending').existsSync())
        await owner._open();
    }
  });
}
