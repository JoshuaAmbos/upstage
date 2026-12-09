import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../features/presets/domain/speech_preset.dart';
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
    await db.execute(DbTables.createSpeechPresets);
    await db.execute(DbTables.createRehearsalSessions);
    await db.execute(DbTables.createTelemetryPoints);
    await db.execute(DbTables.createPendingDeletes);
    await db.execute(DbTables.createSessionsPresetIndex);
    await db.execute(DbTables.createTelemetrySessionIndex);

    final defaultPreset = SpeechPreset.defaultCapstone();
    await db.insert(
      DbTables.speechPresets,
      _withSyncPending(defaultPreset.toMap()),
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
        'ALTER TABLE speech_profiles ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0;',
      );
      await db.execute(
        "ALTER TABLE speech_profiles ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'pending';",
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
        'ALTER TABLE speech_profiles ADD COLUMN avatar_ref TEXT;',
      );
      await db.execute(
        'ALTER TABLE speech_profiles ADD COLUMN local_image_path TEXT;',
      );
    }
    if (oldVersion < 5) {
      await db.execute(
        'ALTER TABLE speech_profiles RENAME TO ${DbTables.speechPresets};',
      );
      await db.execute(
        'ALTER TABLE ${DbTables.rehearsalSessions} RENAME COLUMN profile_id TO preset_id;',
      );
      await db.execute(
        'DROP INDEX IF EXISTS idx_rehearsal_sessions_profile_time;',
      );
      await db.execute(DbTables.createSessionsPresetIndex);
      await db.update(
        DbTables.pendingDeletes,
        {'table_name': DbTables.speechPresets},
        where: 'table_name = ?',
        whereArgs: ['speech_profiles'],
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
    final rows = await db.query(DbTables.speechPresets, limit: 1);
    if (rows.isEmpty) {
      await db.insert(
        DbTables.speechPresets,
        _withSyncPending(SpeechPreset.defaultCapstone().toMap()),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<List<SpeechPreset>> getAllPresets() async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getAllPresets();
    }
    await _ensureSeededOnDb(db);
    final rows = await db.query(
      DbTables.speechPresets,
      orderBy: 'is_active DESC, created_at ASC',
    );
    return rows.map(SpeechPreset.fromMap).toList();
  }

  Future<SpeechPreset> getActivePreset() async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getActivePreset();
    }
    await _ensureSeededOnDb(db);
    final activeRows = await db.query(
      DbTables.speechPresets,
      where: 'is_active = ?',
      whereArgs: [1],
      limit: 1,
    );
    if (activeRows.isNotEmpty) {
      return SpeechPreset.fromMap(activeRows.first);
    }

    final allRows = await db.query(
      DbTables.speechPresets,
      orderBy: 'created_at ASC',
      limit: 1,
    );
    final first = SpeechPreset.fromMap(allRows.first);
    await setActivePreset(first.id);
    return first.copyWith(isActive: true);
  }

  Future<void> setActivePreset(String presetId) async {
    final db = await _getDb();
    if (db == null) {
      _fallback.setActivePreset(presetId);
      return;
    }
    await db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        DbTables.speechPresets,
        {'is_active': 0, 'updated_at': now, 'sync_status': 'pending'},
      );
      await txn.update(
        DbTables.speechPresets,
        {'is_active': 1, 'updated_at': now, 'sync_status': 'pending'},
        where: 'id = ?',
        whereArgs: [presetId],
      );
    });
  }

  Future<SpeechPreset?> getPresetById(String presetId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getPresetById(presetId);
    }
    await _ensureSeededOnDb(db);
    final rows = await db.query(
      DbTables.speechPresets,
      where: 'id = ?',
      whereArgs: [presetId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return SpeechPreset.fromMap(rows.first);
  }

  Future<SpeechPreset> savePreset(
    SpeechPreset preset, {
    bool setActive = false,
  }) async {
    final effective = setActive ? preset.copyWith(isActive: true) : preset;
    final db = await _getDb();
    if (db == null) {
      return _fallback.savePreset(effective, setActive: setActive);
    }

    await db.transaction((txn) async {
      if (setActive) {
        await txn.update(
          DbTables.speechPresets,
          {
            'is_active': 0,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
            'sync_status': 'pending',
          },
        );
      }
      final existing = await txn.query(
        DbTables.speechPresets,
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [effective.id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        await txn.update(
          DbTables.speechPresets,
          _withSyncPending(effective.toMap()),
          where: 'id = ?',
          whereArgs: [effective.id],
        );
      } else {
        await txn.insert(
          DbTables.speechPresets,
          _withSyncPending(effective.toMap()),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
    return effective;
  }

  Future<SpeechPreset> updatePreset(
    SpeechPreset preset, {
    bool? setActive,
  }) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.updatePreset(preset, setActive: setActive);
    }

    late SpeechPreset resolved;
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        DbTables.speechPresets,
        where: 'id = ?',
        whereArgs: [preset.id],
        limit: 1,
      );
      if (existingRows.isEmpty) {
        throw StateError('Preset not found: ${preset.id}');
      }
      final existing = SpeechPreset.fromMap(existingRows.first);
      final effectiveActive = setActive ?? existing.isActive;
      if (effectiveActive) {
        await txn.update(DbTables.speechPresets, {'is_active': 0});
      }
      resolved = preset.copyWith(
        isActive: effectiveActive,
        createdAt: existing.createdAt,
      );
      await txn.update(
        DbTables.speechPresets,
        _withSyncPending(resolved.toMap()),
        where: 'id = ?',
        whereArgs: [preset.id],
      );
    });
    return resolved;
  }

  Future<SpeechPreset> saveOnboardingPreset(SpeechPreset preset) async {
    final db = await _getDb();
    final activePreset = preset.copyWith(isActive: true);
    if (db == null) {
      return _fallback.saveOnboardingPreset(activePreset);
    }

    await db.transaction((txn) async {
      await txn.update(DbTables.speechPresets, {'is_active': 0});
      final existingByTitle = await txn.query(
        DbTables.speechPresets,
        where: 'LOWER(title) = ?',
        whereArgs: [activePreset.title.toLowerCase()],
        limit: 1,
      );
      if (existingByTitle.isNotEmpty) {
        final existingId = existingByTitle.first['id'] as String;
        final updated = activePreset.copyWith(id: existingId);
        await txn.update(
          DbTables.speechPresets,
          _withSyncPending(updated.toMap()),
          where: 'id = ?',
          whereArgs: [existingId],
        );
      } else {
        await txn.insert(
          DbTables.speechPresets,
          _withSyncPending(activePreset.toMap()),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    return getActivePreset();
  }

  Future<bool> deletePreset(String presetId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.deletePreset(presetId);
    }
    final countResult = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM ${DbTables.speechPresets}',
    );
    final totalCount = (countResult.first['cnt'] as num?)?.toInt() ?? 0;
    if (totalCount <= 1) {
      return false;
    }

    final deleted = await db.delete(
      DbTables.speechPresets,
      where: 'id = ?',
      whereArgs: [presetId],
    );
    if (deleted > 0) {
      await _recordPendingDelete(db, DbTables.speechPresets, presetId);
    }
    await getActivePreset();
    return deleted > 0;
  }

  Future<Map<String, int>> getSessionCountsByPreset() async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getSessionCountsByPreset();
    }
    final rows = await db.rawQuery('''
      SELECT preset_id, COUNT(*) AS cnt
      FROM ${DbTables.rehearsalSessions}
      GROUP BY preset_id
    ''');
    final counts = <String, int>{};
    for (final row in rows) {
      final presetId = row['preset_id'] as String?;
      if (presetId != null) {
        counts[presetId] = (row['cnt'] as num?)?.toInt() ?? 0;
      }
    }
    return counts;
  }

  Future<List<RehearsalSession>> getSessionsForPreset(String presetId) async {
    final db = await _getDb();
    if (db == null) {
      return _fallback.getSessionsForPreset(presetId);
    }
    final rows = await db.query(
      DbTables.rehearsalSessions,
      where: 'preset_id = ?',
      whereArgs: [presetId],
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

  Future<List<SpeechPreset>> getPendingPresets() async {
    final db = await _getDb();
    if (db == null) return const [];
    final rows = await db.query(
      DbTables.speechPresets,
      where: 'sync_status = ?',
      whereArgs: ['pending'],
    );
    return rows.map(SpeechPreset.fromMap).toList();
  }

  Future<void> markPresetsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _getDb();
    if (db == null) return;
    final placeholders = List.filled(ids.length, '?').join(', ');
    await db.rawUpdate(
      "UPDATE ${DbTables.speechPresets} SET sync_status = 'synced' WHERE id IN ($placeholders)",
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

  Future<void> upsertSyncedPresets(List<SpeechPreset> presets) async {
    if (presets.isEmpty) return;
    final db = await _getDb();
    if (db == null) return;

    await db.transaction((txn) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final preset in presets) {
        final existing = await txn.query(
          DbTables.speechPresets,
          columns: ['sync_status'],
          where: 'id = ?',
          whereArgs: [preset.id],
          limit: 1,
        );
        if (existing.isNotEmpty && existing.first['sync_status'] == 'pending') {
          continue;
        }
        final rowValues = {
          ...preset.toMap(),
          'updated_at': now,
          'sync_status': 'synced',
        };
        if (existing.isNotEmpty) {
          // Update in place instead of INSERT OR REPLACE, which deletes the
          // row first and triggers ON DELETE CASCADE on rehearsal_sessions.
          await txn.update(
            DbTables.speechPresets,
            rowValues,
            where: 'id = ?',
            whereArgs: [preset.id],
          );
        } else {
          await txn.insert(
            DbTables.speechPresets,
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
      final presetRows = await txn.query(
        DbTables.speechPresets,
        columns: ['id'],
      );
      final validPresetIds = {
        for (final row in presetRows) row['id'] as String,
      };

      for (final session in sessions) {
        if (!validPresetIds.contains(session.presetId)) {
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

  /// Clears all user-owned local records (presets, sessions, telemetry, and
  /// pending deletes) and re-seeds the default preset so the app remains in a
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
      await txn.delete(DbTables.speechPresets);
      await txn.insert(
        DbTables.speechPresets,
        {
          ...SpeechPreset.defaultCapstone().toMap(),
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
  final Map<String, SpeechPreset> _presets = {};
  final Map<String, RehearsalSession> _sessions = {};
  final Map<String, List<TelemetryPoint>> _telemetry = {};

  void ensureSeeded() {
    if (_presets.isEmpty) {
      final seed = SpeechPreset.defaultCapstone();
      _presets[seed.id] = seed;
    }
  }

  List<SpeechPreset> getAllPresets() {
    ensureSeeded();
    final list = _presets.values.toList();
    list.sort((a, b) {
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      return a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }

  SpeechPreset getActivePreset() {
    ensureSeeded();
    for (final p in _presets.values) {
      if (p.isActive) return p;
    }
    final first = _presets.values.first.copyWith(isActive: true);
    _presets[first.id] = first;
    return first;
  }

  void setActivePreset(String presetId) {
    ensureSeeded();
    for (final entry in _presets.entries.toList()) {
      _presets[entry.key] =
          entry.value.copyWith(isActive: entry.key == presetId);
    }
  }

  SpeechPreset? getPresetById(String presetId) {
    ensureSeeded();
    return _presets[presetId];
  }

  SpeechPreset savePreset(SpeechPreset preset, {bool setActive = false}) {
    if (setActive) {
      for (final entry in _presets.entries.toList()) {
        _presets[entry.key] = entry.value.copyWith(isActive: false);
      }
    }
    final stored = setActive ? preset.copyWith(isActive: true) : preset;
    _presets[stored.id] = stored;
    return stored;
  }

  SpeechPreset updatePreset(SpeechPreset preset, {bool? setActive}) {
    ensureSeeded();
    final existing = _presets[preset.id];
    if (existing == null) {
      throw StateError('Preset not found: ${preset.id}');
    }
    final effectiveActive = setActive ?? existing.isActive;
    if (effectiveActive) {
      for (final entry in _presets.entries.toList()) {
        _presets[entry.key] = entry.value.copyWith(isActive: false);
      }
    }
    final updated = preset.copyWith(
      isActive: effectiveActive,
      createdAt: existing.createdAt,
    );
    _presets[preset.id] = updated;
    return updated;
  }

  SpeechPreset saveOnboardingPreset(SpeechPreset preset) {
    for (final entry in _presets.entries.toList()) {
      _presets[entry.key] = entry.value.copyWith(isActive: false);
    }
    String targetId = preset.id;
    for (final existing in _presets.values) {
      if (existing.title.toLowerCase() == preset.title.toLowerCase()) {
        targetId = existing.id;
        break;
      }
    }
    final saved = preset.copyWith(id: targetId, isActive: true);
    _presets[targetId] = saved;
    return saved;
  }

  bool deletePreset(String presetId) {
    ensureSeeded();
    if (_presets.length <= 1 || !_presets.containsKey(presetId)) {
      return false;
    }
    _presets.remove(presetId);
    final removedSessions = _sessions.values
        .where((s) => s.presetId == presetId)
        .map((s) => s.id)
        .toList();
    for (final sessionId in removedSessions) {
      _sessions.remove(sessionId);
      _telemetry.remove(sessionId);
    }
    getActivePreset();
    return true;
  }

  Map<String, int> getSessionCountsByPreset() {
    final counts = <String, int>{};
    for (final session in _sessions.values) {
      counts[session.presetId] = (counts[session.presetId] ?? 0) + 1;
    }
    return counts;
  }

  List<RehearsalSession> getSessionsForPreset(String presetId) {
    final list =
        _sessions.values.where((s) => s.presetId == presetId).toList();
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
    _presets.clear();
    _sessions.clear();
    _telemetry.clear();
    ensureSeeded();
  }
}
