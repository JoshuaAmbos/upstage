import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../features/profiles/domain/speech_profile.dart';
import '../../features/sessions/domain/rehearsal_session.dart';
import '../../features/sessions/domain/telemetry_point.dart';
import 'tables.dart';

class DbHelper {
  DbHelper._();

  static final DbHelper instance = DbHelper._();

  Database? _database;
  bool _useFallbackMemoryStore = false;
  final _FallbackMemoryStore _fallback = _FallbackMemoryStore();

  DbHelper.withDatabase(Database database) : _database = database;

  static Future<void> configureDatabase(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute(DbTables.createSpeechProfiles);
    await db.execute(DbTables.createRehearsalSessions);
    await db.execute(DbTables.createTelemetryPoints);
    await db.execute(DbTables.createPendingDeletes);
    await db.execute(DbTables.createSessionsProfileIndex);
    await db.execute(DbTables.createTelemetrySessionIndex);

    final defaultProfile = SpeechProfile.defaultCapstone();
    await db.insert(
      DbTables.speechProfiles,
      _withSyncPending(defaultProfile.toMap()),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE ${DbTables.speechProfiles} ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0;',
      );
      await db.execute(
        "ALTER TABLE ${DbTables.speechProfiles} ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'pending';",
      );
      await db.execute(
        'ALTER TABLE ${DbTables.rehearsalSessions} ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0;',
      );
      await db.execute(
        "ALTER TABLE ${DbTables.rehearsalSessions} ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'pending';",
      );
      await db.execute(DbTables.createPendingDeletes);
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE ${DbTables.rehearsalSessions} ADD COLUMN transcript TEXT;',
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE ${DbTables.speechProfiles} ADD COLUMN avatar_ref TEXT;',
      );
      await db.execute(
        'ALTER TABLE ${DbTables.speechProfiles} ADD COLUMN local_image_path TEXT;',
      );
    }
  }

  static Map<String, Object?> _withSyncPending(Map<String, Object?> map) {
    return {
      ...map,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
      'sync_status': 'pending',
    };
  }

  Future<Database?> _getDb() async {
    if (_useFallbackMemoryStore) return null;
    if (_database != null) return _database;

    try {
      final dbDir = await getDatabasesPath();
      final dbPath = p.join(dbDir, DbTables.databaseName);
      _database = await openDatabase(
        dbPath,
        version: DbTables.databaseVersion,
        onConfigure: configureDatabase,
        onCreate: createSchema,
        onUpgrade: upgradeSchema,
      );
      await _ensureSeededOnDb(_database!);
      return _database;
    } catch (_) {
      _useFallbackMemoryStore = true;
      _fallback.ensureSeeded();
      return null;
    }
  }

  Future<void> _ensureSeededOnDb(Database db) async {
    final rows = await db.query(DbTables.speechProfiles, limit: 1);
    if (rows.isEmpty) {
      await db.insert(
        DbTables.speechProfiles,
        _withSyncPending(SpeechProfile.defaultCapstone().toMap()),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<List<SpeechProfile>> getAllProfiles() async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getAllProfiles();
    }
    await _ensureSeededOnDb(db);
    final rows = await db.query(
      DbTables.speechProfiles,
      orderBy: 'is_active DESC, created_at ASC',
    );
    return rows.map(SpeechProfile.fromMap).toList();
  }

  Future<SpeechProfile> getActiveProfile() async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getActiveProfile();
    }
    await _ensureSeededOnDb(db);
    final activeRows = await db.query(
      DbTables.speechProfiles,
      where: 'is_active = ?',
      whereArgs: [1],
      limit: 1,
    );
    if (activeRows.isNotEmpty) {
      return SpeechProfile.fromMap(activeRows.first);
    }

    final allRows = await db.query(
      DbTables.speechProfiles,
      orderBy: 'created_at ASC',
      limit: 1,
    );
    final first = SpeechProfile.fromMap(allRows.first);
    await setActiveProfile(first.id);
    return first.copyWith(isActive: true);
  }

  Future<void> setActiveProfile(String profileId) async {
    final db = await _getDb();
    if (db == null) {
      _fallback.setActiveProfile(profileId);
      return;
    }
    await db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        DbTables.speechProfiles,
        {'is_active': 0, 'updated_at': now, 'sync_status': 'pending'},
      );
      await txn.update(
        DbTables.speechProfiles,
        {'is_active': 1, 'updated_at': now, 'sync_status': 'pending'},
        where: 'id = ?',
        whereArgs: [profileId],
      );
    });
  }

  Future<SpeechProfile?> getProfileById(String profileId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getProfileById(profileId);
    }
    await _ensureSeededOnDb(db);
    final rows = await db.query(
      DbTables.speechProfiles,
      where: 'id = ?',
      whereArgs: [profileId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SpeechProfile.fromMap(rows.first);
  }

  Future<SpeechProfile> saveProfile(
    SpeechProfile profile, {
    bool setActive = false,
  }) async {
    final effective = setActive ? profile.copyWith(isActive: true) : profile;
    final db = await _getDb();
    if (db == null) {
      return _fallback.saveProfile(effective, setActive: setActive);
    }

    await db.transaction((txn) async {
      if (setActive) {
        await txn.update(
          DbTables.speechProfiles,
          {
            'is_active': 0,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
            'sync_status': 'pending',
          },
        );
      }
      final existing = await txn.query(
        DbTables.speechProfiles,
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [effective.id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.update(
          DbTables.speechProfiles,
          _withSyncPending(effective.toMap()),
          where: 'id = ?',
          whereArgs: [effective.id],
        );
      } else {
        await txn.insert(
          DbTables.speechProfiles,
          _withSyncPending(effective.toMap()),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
    return effective;
  }

  Future<SpeechProfile> updateProfile(
    SpeechProfile profile, {
    bool? setActive,
  }) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.updateProfile(profile, setActive: setActive);
    }

    late SpeechProfile resolved;
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        DbTables.speechProfiles,
        where: 'id = ?',
        whereArgs: [profile.id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Profile not found: ${profile.id}');
      }
      final existing = SpeechProfile.fromMap(existingRows.first);
      final effectiveActive = setActive ?? existing.isActive;
      if (effectiveActive) {
        await txn.update(DbTables.speechProfiles, {'is_active': 0});
      }
      resolved = profile.copyWith(
        isActive: effectiveActive,
        createdAt: existing.createdAt,
      );
      await txn.update(
        DbTables.speechProfiles,
        _withSyncPending(resolved.toMap()),
        where: 'id = ?',
        whereArgs: [profile.id],
      );
    });
    return resolved;
  }

  Future<SpeechProfile> saveOnboardingProfile(SpeechProfile profile) async {
    final db = await _getDb();
    final activeProfile = profile.copyWith(isActive: true);
    if (db == null) {
      return _fallback.saveOnboardingProfile(activeProfile);
    }

    await db.transaction((txn) async {
      await txn.update(DbTables.speechProfiles, {'is_active': 0});
      final existingByTitle = await txn.query(
        DbTables.speechProfiles,
        where: 'LOWER(title) = ?',
        whereArgs: [activeProfile.title.toLowerCase()],
        limit: 1,
      );
      if (existingByTitle.isNotEmpty) {
        final existingId = existingByTitle.first['id'] as String;
        final updated = activeProfile.copyWith(id: existingId);
        await txn.update(
          DbTables.speechProfiles,
          _withSyncPending(updated.toMap()),
          where: 'id = ?',
          whereArgs: [existingId],
        );
      } else {
        await txn.insert(
          DbTables.speechProfiles,
          _withSyncPending(activeProfile.toMap()),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    return getActiveProfile();
  }

  Future<bool> deleteProfile(String profileId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.deleteProfile(profileId);
    }
    final countResult = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM ${DbTables.speechProfiles}',
    );
    final totalCount = (countResult.first['cnt'] as num?)?.toInt() ?? 0;
    if (totalCount <= 1) {
      return false;
    }

    final deleted = await db.delete(
      DbTables.speechProfiles,
      where: 'id = ?',
      whereArgs: [profileId],
    );
    if (deleted > 0) {
      await _recordPendingDelete(db, DbTables.speechProfiles, profileId);
    }
    await getActiveProfile();
    return deleted > 0;
  }

  Future<Map<String, int>> getSessionCountsByProfile() async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getSessionCountsByProfile();
    }
    final rows = await db.rawQuery('''
      SELECT profile_id, COUNT(*) AS cnt
      FROM ${DbTables.rehearsalSessions}
      GROUP BY profile_id
    ''');
    final counts = <String, int>{};
    for (final row in rows) {
      final profileId = row['profile_id'] as String?;
      if (profileId != null) {
        counts[profileId] = (row['cnt'] as num?)?.toInt() ?? 0;
      }
    }
    return counts;
  }

  Future<List<RehearsalSession>> getSessionsForProfile(String profileId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getSessionsForProfile(profileId);
    }
    final rows = await db.query(
      DbTables.rehearsalSessions,
      where: 'profile_id = ?',
      whereArgs: [profileId],
      orderBy: 'start_timestamp DESC',
    );
    return rows.map(RehearsalSession.fromMap).toList();
  }

  Future<void> saveSessionWithTelemetry({
    required RehearsalSession session,
    required List<TelemetryPoint> telemetryPoints,
  }) async {
    final db = await _getDb();
    if (db == null) {
      _fallback.saveSessionWithTelemetry(
        session: session,
        telemetryPoints: telemetryPoints,
      );
      return;
    }

    await db.transaction((txn) async {
      await txn.insert(
        DbTables.rehearsalSessions,
        _withSyncPending(session.toMap()),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      final batch = txn.batch();
      for (final point in telemetryPoints) {
        batch.insert(
          DbTables.telemetryPoints,
          point.toMap(sessionIdOverride: session.id),
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> updateSessionReflectionNotes(
    String sessionId,
    String? reflectionNotes,
  ) async {
    final normalized = reflectionNotes?.trim();
    final value = (normalized == null || normalized.isEmpty) ? null : normalized;
    final db = await _getDb();
    if (db == null) {
      _fallback.updateSessionReflectionNotes(sessionId, value);
      return;
    }
    await db.update(
      DbTables.rehearsalSessions,
      {
        'reflection_notes': value,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> deleteSession(String sessionId) async {
    final db = await _getDb();
    if (db == null) {
      _fallback.deleteSession(sessionId);
      return;
    }
    final deleted = await db.delete(
      DbTables.rehearsalSessions,
      where: 'id = ?',
      whereArgs: [sessionId],
    );
    if (deleted > 0) {
      await _recordPendingDelete(db, DbTables.rehearsalSessions, sessionId);
    }
  }

  Future<List<TelemetryPoint>> getTelemetryForSession(String sessionId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getTelemetryForSession(sessionId);
    }
    final rows = await db.query(
      DbTables.telemetryPoints,
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'second_offset ASC',
    );
    return rows.map(TelemetryPoint.fromMap).toList();
  }

  Future<void> _recordPendingDelete(
    Database db,
    String tableName,
    String recordId,
  ) async {
    await db.insert(DbTables.pendingDeletes, {
      'table_name': tableName,
      'record_id': recordId,
      'deleted_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<SpeechProfile>> getPendingProfiles() async {
    final db = await _getDb();
    if (db == null) return const [];
    final rows = await db.query(
      DbTables.speechProfiles,
      where: 'sync_status = ?',
      whereArgs: ['pending'],
    );
    return rows.map(SpeechProfile.fromMap).toList();
  }

  Future<void> updateProfileAvatarRef(
    String profileId,
    String? avatarRef,
  ) async {
    final db = await _getDb();
    if (db == null) {
      final existing = _fallback.getProfileById(profileId);
      if (existing != null) {
        _fallback.saveProfile(existing.copyWith(avatarRef: avatarRef));
      }
      return;
    }
    await db.update(
      DbTables.speechProfiles,
      {'avatar_ref': avatarRef},
      where: 'id = ?',
      whereArgs: [profileId],
    );
  }

  Future<void> markProfilesSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _getDb();
    if (db == null) return;
    final placeholders = List.filled(ids.length, '?').join(', ');
    await db.rawUpdate(
      "UPDATE ${DbTables.speechProfiles} SET sync_status = 'synced' WHERE id IN ($placeholders)",
      ids,
    );
  }

  Future<List<RehearsalSession>> getPendingSessions() async {
    final db = await _getDb();
    if (db == null) return const [];
    final rows = await db.query(
      DbTables.rehearsalSessions,
      where: 'sync_status = ?',
      whereArgs: ['pending'],
    );
    return rows.map(RehearsalSession.fromMap).toList();
  }

  Future<void> markSessionsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _getDb();
    if (db == null) return;
    final placeholders = List.filled(ids.length, '?').join(', ');
    await db.rawUpdate(
      "UPDATE ${DbTables.rehearsalSessions} SET sync_status = 'synced' WHERE id IN ($placeholders)",
      ids,
    );
  }

  Future<List<Map<String, Object?>>> getPendingDeletes() async {
    final db = await _getDb();
    if (db == null) return const [];
    return db.query(DbTables.pendingDeletes, orderBy: 'deleted_at ASC');
  }

  Future<void> clearPendingDelete(int deleteRowId) async {
    final db = await _getDb();
    if (db == null) return;
    await db.delete(
      DbTables.pendingDeletes,
      where: 'id = ?',
      whereArgs: [deleteRowId],
    );
  }

  Future<void> upsertSyncedProfiles(List<SpeechProfile> profiles) async {
    if (profiles.isEmpty) return;
    final db = await _getDb();
    if (db == null) return;

    await db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final profile in profiles) {
        final existing = await txn.query(
          DbTables.speechProfiles,
          columns: ['sync_status'],
          where: 'id = ?',
          whereArgs: [profile.id],
          limit: 1,
        );
        if (existing.isNotEmpty && existing.first['sync_status'] == 'pending') {
          continue;
        }
        final rowValues = {
          ...profile.toMap(),
          'updated_at': now,
          'sync_status': 'synced',
        };
        if (existing.isNotEmpty) {
          // Update in place instead of INSERT OR REPLACE, which deletes the
          // row first and triggers ON DELETE CASCADE on rehearsal_sessions.
          await txn.update(
            DbTables.speechProfiles,
            rowValues,
            where: 'id = ?',
            whereArgs: [profile.id],
          );
        } else {
          await txn.insert(
            DbTables.speechProfiles,
            rowValues,
          );
        }
      }
    });
  }

  Future<void> upsertSyncedSessionsAndTelemetry({
    required List<RehearsalSession> sessions,
    required Map<String, List<TelemetryPoint>> telemetryBySession,
  }) async {
    if (sessions.isEmpty) return;
    final db = await _getDb();
    if (db == null) return;

    await db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final profileRows = await txn.query(
        DbTables.speechProfiles,
        columns: ['id'],
      );
      final validProfileIds = {
        for (final row in profileRows) row['id'] as String,
      };

      for (final session in sessions) {
        if (!validProfileIds.contains(session.profileId)) {
          continue;
        }
        final existing = await txn.query(
          DbTables.rehearsalSessions,
          columns: ['sync_status'],
          where: 'id = ?',
          whereArgs: [session.id],
          limit: 1,
        );
        if (existing.isNotEmpty && existing.first['sync_status'] == 'pending') {
          continue;
        }
        final rowValues = {
          ...session.toMap(),
          'updated_at': now,
          'sync_status': 'synced',
        };
        if (existing.isNotEmpty) {
          // Update in place instead of INSERT OR REPLACE, which deletes the
          // row first and triggers ON DELETE CASCADE on telemetry_points.
          await txn.update(
            DbTables.rehearsalSessions,
            rowValues,
            where: 'id = ?',
            whereArgs: [session.id],
          );
        } else {
          await txn.insert(
            DbTables.rehearsalSessions,
            rowValues,
          );
        }

        final points = telemetryBySession[session.id];
        if (points != null && points.isNotEmpty) {
          await txn.delete(
            DbTables.telemetryPoints,
            where: 'session_id = ?',
            whereArgs: [session.id],
          );
          final batch = txn.batch();
          for (final point in points) {
            batch.insert(
              DbTables.telemetryPoints,
              {
                'session_id': session.id,
                'second_offset': point.secondOffset,
                'instant_wpm': point.instantWpm,
                'is_pause_event': point.isPauseEvent ? 1 : 0,
              },
            );
          }
          await batch.commit(noResult: true);
        }
      }
    });
  }

  /// Clears all user-owned local records (profiles, sessions, telemetry, and
  /// pending deletes) and re-seeds the default profile so the app remains in a
  /// valid state when switching accounts or signing out.
  Future<void> clearLocalUserData() async {
    final db = await _getDb();
    if (db == null) {
      _fallback.clearAll();
      return;
    }

    await db.transaction((txn) async {
      await txn.delete(DbTables.pendingDeletes);
      await txn.delete(DbTables.telemetryPoints);
      await txn.delete(DbTables.rehearsalSessions);
      await txn.delete(DbTables.speechProfiles);
      await txn.insert(
        DbTables.speechProfiles,
        {
          ...SpeechProfile.defaultCapstone().toMap(),
          'updated_at': DateTime.now().millisecondsSinceEpoch,
          'sync_status': 'synced',
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}

class _FallbackMemoryStore {
  final Map<String, SpeechProfile> _profiles = {};
  final Map<String, RehearsalSession> _sessions = {};
  final Map<String, List<TelemetryPoint>> _telemetry = {};

  void ensureSeeded() {
    if (_profiles.isEmpty) {
      final seed = SpeechProfile.defaultCapstone();
      _profiles[seed.id] = seed;
    }
  }

  List<SpeechProfile> getAllProfiles() {
    ensureSeeded();
    final list = _profiles.values.toList();
    list.sort((a, b) {
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      return a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  SpeechProfile getActiveProfile() {
    ensureSeeded();
    for (final p in _profiles.values) {
      if (p.isActive) return p;
    }
    final first = _profiles.values.first.copyWith(isActive: true);
    _profiles[first.id] = first;
    return first;
  }

  void setActiveProfile(String profileId) {
    ensureSeeded();
    for (final entry in _profiles.entries.toList()) {
      _profiles[entry.key] =
          entry.value.copyWith(isActive: entry.key == profileId);
    }
  }

  SpeechProfile? getProfileById(String profileId) {
    ensureSeeded();
    return _profiles[profileId];
  }

  SpeechProfile saveProfile(SpeechProfile profile, {bool setActive = false}) {
    if (setActive) {
      for (final entry in _profiles.entries.toList()) {
        _profiles[entry.key] = entry.value.copyWith(isActive: false);
      }
    }
    final stored = setActive ? profile.copyWith(isActive: true) : profile;
    _profiles[stored.id] = stored;
    return stored;
  }

  SpeechProfile updateProfile(SpeechProfile profile, {bool? setActive}) {
    ensureSeeded();
    final existing = _profiles[profile.id];
    if (existing == null) {
      throw StateError('Profile not found: ${profile.id}');
    }
    final effectiveActive = setActive ?? existing.isActive;
    if (effectiveActive) {
      for (final entry in _profiles.entries.toList()) {
        _profiles[entry.key] = entry.value.copyWith(isActive: false);
      }
    }
    final updated = profile.copyWith(
      isActive: effectiveActive,
      createdAt: existing.createdAt,
    );
    _profiles[profile.id] = updated;
    return updated;
  }

  SpeechProfile saveOnboardingProfile(SpeechProfile profile) {
    for (final entry in _profiles.entries.toList()) {
      _profiles[entry.key] = entry.value.copyWith(isActive: false);
    }
    String targetId = profile.id;
    for (final existing in _profiles.values) {
      if (existing.title.toLowerCase() == profile.title.toLowerCase()) {
        targetId = existing.id;
        break;
      }
    }
    final saved = profile.copyWith(id: targetId, isActive: true);
    _profiles[targetId] = saved;
    return saved;
  }

  bool deleteProfile(String profileId) {
    ensureSeeded();
    if (_profiles.length <= 1 || !_profiles.containsKey(profileId)) {
      return false;
    }
    _profiles.remove(profileId);
    final removedSessions = _sessions.values
        .where((s) => s.profileId == profileId)
        .map((s) => s.id)
        .toList();
    for (final sessionId in removedSessions) {
      _sessions.remove(sessionId);
      _telemetry.remove(sessionId);
    }
    getActiveProfile();
    return true;
  }

  Map<String, int> getSessionCountsByProfile() {
    final counts = <String, int>{};
    for (final session in _sessions.values) {
      counts[session.profileId] = (counts[session.profileId] ?? 0) + 1;
    }
    return counts;
  }

  List<RehearsalSession> getSessionsForProfile(String profileId) {
    final list =
        _sessions.values.where((s) => s.profileId == profileId).toList();
    list.sort((a, b) => b.startTimestamp.compareTo(a.startTimestamp));
    return list;
  }

  void saveSessionWithTelemetry({
    required RehearsalSession session,
    required List<TelemetryPoint> telemetryPoints,
  }) {
    _sessions[session.id] = session;
    _telemetry[session.id] = telemetryPoints
        .map(
          (t) => TelemetryPoint(
            id: t.id,
            sessionId: session.id,
            secondOffset: t.secondOffset,
            instantWpm: t.instantWpm,
            isPauseEvent: t.isPauseEvent,
          ),
        )
        .toList();
  }

  void updateSessionReflectionNotes(String sessionId, String? reflectionNotes) {
    final existing = _sessions[sessionId];
    if (existing == null) return;
    _sessions[sessionId] = existing.copyWith(
      reflectionNotes: reflectionNotes,
      clearReflectionNotes: reflectionNotes == null,
    );
  }

  void deleteSession(String sessionId) {
    _sessions.remove(sessionId);
    _telemetry.remove(sessionId);
  }

  List<TelemetryPoint> getTelemetryForSession(String sessionId) {
    return List<TelemetryPoint>.from(_telemetry[sessionId] ?? const []);
  }

  void clearAll() {
    _profiles.clear();
    _sessions.clear();
    _telemetry.clear();
    ensureSeeded();
  }
}
