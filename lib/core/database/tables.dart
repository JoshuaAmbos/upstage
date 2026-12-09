class DbTables {
  static const String databaseName = 'upstage_rehearsal.db';
  static const int databaseVersion = 4;

  static const String speechProfiles = 'speech_profiles';
  static const String rehearsalSessions = 'rehearsal_sessions';
  static const String telemetryPoints = 'telemetry_points';
  static const String pendingDeletes = 'pending_deletes';

  static const String createSpeechProfiles = '''
    CREATE TABLE $speechProfiles (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      min_wpm INTEGER NOT NULL,
      max_wpm INTEGER NOT NULL,
      rush_threshold INTEGER NOT NULL,
      target_duration_seconds INTEGER NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      avatar_ref TEXT,
      local_image_path TEXT,
      updated_at INTEGER NOT NULL DEFAULT 0,
      sync_status TEXT NOT NULL DEFAULT 'pending'
    )
  ''';

  static const String createRehearsalSessions = '''
    CREATE TABLE $rehearsalSessions (
      id TEXT PRIMARY KEY,
      profile_id TEXT NOT NULL REFERENCES $speechProfiles(id) ON DELETE CASCADE,
      start_timestamp INTEGER NOT NULL,
      actual_duration_seconds INTEGER NOT NULL,
      total_words INTEGER NOT NULL,
      average_wpm REAL NOT NULL,
      pause_count INTEGER NOT NULL,
      pace_consistency_score REAL NOT NULL,
      reflection_notes TEXT,
      transcript TEXT,
      updated_at INTEGER NOT NULL DEFAULT 0,
      sync_status TEXT NOT NULL DEFAULT 'pending'
    )
  ''';

  static const String createTelemetryPoints = '''
    CREATE TABLE $telemetryPoints (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      session_id TEXT NOT NULL REFERENCES $rehearsalSessions(id) ON DELETE CASCADE,
      second_offset INTEGER NOT NULL,
      instant_wpm REAL NOT NULL,
      is_pause_event INTEGER NOT NULL DEFAULT 0
    )
  ''';

  static const String createPendingDeletes = '''
    CREATE TABLE $pendingDeletes (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      table_name TEXT NOT NULL,
      record_id TEXT NOT NULL,
      deleted_at INTEGER NOT NULL
    )
  ''';

  static const String createSessionsProfileIndex = '''
    CREATE INDEX idx_rehearsal_sessions_profile_time
    ON $rehearsalSessions(profile_id, start_timestamp DESC)
  ''';

  static const String createTelemetrySessionIndex = '''
    CREATE INDEX idx_telemetry_points_session
    ON $telemetryPoints(session_id, second_offset ASC)
  ''';
}
