import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/profiles/domain/speech_profile.dart';
import '../../features/profiles/presentation/providers/profile_providers.dart';
import '../../features/sessions/domain/rehearsal_session.dart';
import '../../features/sessions/domain/telemetry_point.dart';
import '../../features/sessions/presentation/providers/session_providers.dart';
import '../database/tables.dart';
import '../models/user_avatar.dart';
import '../providers/app_preferences_provider.dart';
import 'auth_provider_bridge.dart';
import 'avatar_storage_service.dart';

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(ref);
});

final isSyncingProvider = NotifierProvider<IsSyncingNotifier, bool>(
  IsSyncingNotifier.new,
);

class IsSyncingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setSyncing(bool value) {
    state = value;
  }
}

/// Local-first synchronization service between SQLite (`DbHelper`) and
/// Supabase Postgres.
class SyncService {
  static const String avatarStorageBucket = 'user-avatars';

  final Ref _ref;
  Future<bool>? _inFlightSync;
  String? lastError;

  SyncService(this._ref);

  /// Triggers a background sync without blocking the caller.
  void scheduleSync() {
    unawaited(syncAll());
  }

  /// Pushes pending local changes (deletes, profiles, sessions + telemetry)
  /// to Supabase, then pulls remote records for the signed-in user.
  /// If a sync is already running, awaits the in-flight sync instead of failing.
  Future<bool> syncAll() {
    final existing = _inFlightSync;
    if (existing != null) return existing;

    final future = _runSync();
    _inFlightSync = future;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
    });
    return future;
  }

  Future<bool> _runSync() async {
    final client = _ref.read(syncSupabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      lastError = 'Not signed in to Supabase.';
      return false;
    }

    _ref.read(isSyncingProvider.notifier).setSyncing(true);
    lastError = null;
    try {
      await _pushDeletes(client, user.id);
      await _pushProfiles(client, user.id);
      await _pushSessions(client, user.id);
      await _pushPreferences(client, user.id);
      await _pullRemote(client, user.id);
      await _pullPreferences(client, user.id);

      _ref.invalidate(profilesListProvider);
      _ref.invalidate(activeProfileProvider);
      _ref.invalidate(activeProfileSessionsProvider);
      _ref.invalidate(profileSessionCountsProvider);
      _ref.invalidate(themeModeProvider);
      _ref.invalidate(darkStageHudModeProvider);
      _ref.invalidate(speakerNameProvider);
      _ref.invalidate(userAvatarProvider);
      return true;
    } catch (e, st) {
      lastError = e.toString();
      if (kDebugMode) {
        debugPrint('SyncService.syncAll failed: $e\n$st');
      }
      return false;
    } finally {
      _ref.read(isSyncingProvider.notifier).setSyncing(false);
    }
  }

  Future<void> _pushDeletes(SupabaseClient client, String userId) async {
    final db = _ref.read(dbHelperProvider);
    final deletes = await db.getPendingDeletes();
    if (deletes.isEmpty) return;

    final deletedAt = DateTime.now().toUtc().toIso8601String();
    for (final row in deletes) {
      final rowId = (row['id'] as num).toInt();
      final tableName = row['table_name'] as String;
      final recordId = row['record_id'] as String;

      if (tableName == DbTables.speechProfiles) {
        await client
            .from(tableName)
            .update({'deleted_at': deletedAt, 'updated_at': deletedAt})
            .eq('user_id', userId)
            .eq('id', recordId);
        // Cascade soft-delete to remote sessions so future pulls do not fetch
        // orphaned sessions for a deleted profile.
        await client
            .from(DbTables.rehearsalSessions)
            .update({'deleted_at': deletedAt, 'updated_at': deletedAt})
            .eq('user_id', userId)
            .eq('profile_id', recordId)
            .isFilter('deleted_at', null);
      } else if (tableName == DbTables.rehearsalSessions) {
        await client
            .from(tableName)
            .update({'deleted_at': deletedAt, 'updated_at': deletedAt})
            .eq('user_id', userId)
            .eq('id', recordId);
      }
      await db.clearPendingDelete(rowId);
    }
  }

  Future<void> _pushProfiles(SupabaseClient client, String userId) async {
    final db = _ref.read(dbHelperProvider);
    final pending = await db.getPendingProfiles();
    if (pending.isEmpty) return;

    final storage = _ref.read(avatarStorageServiceProvider);
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final List<Map<String, Object?>> payload = [];

    for (var profile in pending) {
      String? effectiveAvatarRef = profile.avatarRef;
      final localPath = profile.localImagePath;
      final needsUpload = localPath != null &&
          localPath.isNotEmpty &&
          (effectiveAvatarRef == null ||
              !effectiveAvatarRef.startsWith('storage:'));
      if (needsUpload) {
        final bytes = await storage.readLocalBytes(localPath);
        if (bytes != null) {
          final remotePath =
              '$userId/profile_${profile.id}_${DateTime.now().millisecondsSinceEpoch}.jpg';
          await client.storage.from(avatarStorageBucket).uploadBinary(
                remotePath,
                bytes,
                fileOptions: const FileOptions(
                  contentType: 'image/jpeg',
                  upsert: true,
                ),
              );
          effectiveAvatarRef = 'storage:$remotePath';
          await db.updateProfileAvatarRef(profile.id, effectiveAvatarRef);
        }
      }

      payload.add({
        'user_id': userId,
        'id': profile.id,
        'title': profile.title,
        'min_wpm': profile.minWpm,
        'max_wpm': profile.maxWpm,
        'rush_threshold': profile.rushThreshold,
        'target_duration_seconds': profile.targetDurationSeconds,
        'is_active': profile.isActive,
        'created_at': profile.createdAt,
        'avatar_ref': effectiveAvatarRef,
        'updated_at': nowIso,
        'deleted_at': null,
      });
    }

    await client
        .from(DbTables.speechProfiles)
        .upsert(payload, onConflict: 'user_id,id');
    await db.markProfilesSynced(pending.map((p) => p.id).toList());
  }

  Future<void> _pushSessions(SupabaseClient client, String userId) async {
    final db = _ref.read(dbHelperProvider);
    final pending = await db.getPendingSessions();
    if (pending.isEmpty) return;

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final sessionPayload = pending
        .map(
          (s) => {
            'user_id': userId,
            'id': s.id,
            'profile_id': s.profileId,
            'start_timestamp': s.startTimestamp,
            'actual_duration_seconds': s.actualDurationSeconds,
            'total_words': s.totalWords,
            'average_wpm': s.averageWpm,
            'pause_count': s.pauseCount,
            'pace_consistency_score': s.paceConsistencyScore,
            'reflection_notes': s.reflectionNotes,
            'transcript': s.transcript,
            'updated_at': nowIso,
            'deleted_at': null,
          },
        )
        .toList();

    await client
        .from(DbTables.rehearsalSessions)
        .upsert(sessionPayload, onConflict: 'user_id,id');

    for (final session in pending) {
      final points = await db.getTelemetryForSession(session.id);
      if (points.isEmpty) continue;

      await client
          .from(DbTables.telemetryPoints)
          .delete()
          .eq('user_id', userId)
          .eq('session_id', session.id);

      final telemetryPayload = points
          .map(
            (pt) => {
              'user_id': userId,
              'session_id': session.id,
              'second_offset': pt.secondOffset,
              'instant_wpm': pt.instantWpm,
              'is_pause_event': pt.isPauseEvent,
            },
          )
          .toList();

      await client.from(DbTables.telemetryPoints).insert(telemetryPayload);
    }

    await db.markSessionsSynced(pending.map((s) => s.id).toList());
  }

  Future<void> _pullRemote(SupabaseClient client, String userId) async {
    final db = _ref.read(dbHelperProvider);

    final profileRows = await client
        .from(DbTables.speechProfiles)
        .select()
        .eq('user_id', userId)
        .isFilter('deleted_at', null);

    final storage = _ref.read(avatarStorageServiceProvider);
    final List<SpeechProfile> profiles = [];
    for (final raw in profileRows as List<dynamic>) {
      final row = Map<String, Object?>.from(raw as Map);
      final id = row['id'] as String;
      final remoteAvatarRef = row['avatar_ref'] as String?;
      final existing = await db.getProfileById(id);
      String? localImagePath = existing?.localImagePath;

      if (remoteAvatarRef != null && remoteAvatarRef.startsWith('storage:')) {
        final remotePath = remoteAvatarRef.substring('storage:'.length);
        final alreadyCached = existing?.avatarRef == remoteAvatarRef &&
            localImagePath != null &&
            File(localImagePath).existsSync();
        if (!alreadyCached) {
          try {
            final bytes = await client.storage
                .from(avatarStorageBucket)
                .download(remotePath);
            localImagePath = await storage.saveAvatarBytes(
              bytes,
              previousLocalPath: localImagePath,
            );
          } catch (e) {
            if (kDebugMode) {
              debugPrint('SyncService profile avatar download failed: $e');
            }
          }
        }
      } else {
        localImagePath = null;
      }

      profiles.add(
        SpeechProfile(
          id: id,
          title: row['title'] as String,
          minWpm: (row['min_wpm'] as num).toInt(),
          maxWpm: (row['max_wpm'] as num).toInt(),
          rushThreshold: (row['rush_threshold'] as num).toInt(),
          targetDurationSeconds: (row['target_duration_seconds'] as num).toInt(),
          isActive: (row['is_active'] as bool?) ?? false,
          createdAt: (row['created_at'] as num).toInt(),
          avatarRef: remoteAvatarRef,
          localImagePath: localImagePath,
        ),
      );
    }

    await db.upsertSyncedProfiles(profiles);
    final localProfileIds =
        (await db.getAllProfiles()).map((p) => p.id).toSet();

    final sessionRows = await client
        .from(DbTables.rehearsalSessions)
        .select()
        .eq('user_id', userId)
        .isFilter('deleted_at', null);

    final sessions = (sessionRows as List<dynamic>)
        .map((raw) => RehearsalSession.fromMap(Map<String, Object?>.from(raw as Map)))
        .where((s) => localProfileIds.contains(s.profileId))
        .toList();

    if (sessions.isEmpty) return;

    final sessionIds = sessions.map((s) => s.id).toList();
    final telemetryRows = await client
        .from(DbTables.telemetryPoints)
        .select()
        .eq('user_id', userId)
        .inFilter('session_id', sessionIds)
        .order('second_offset', ascending: true);

    final telemetryBySession = <String, List<TelemetryPoint>>{};
    for (final raw in telemetryRows as List<dynamic>) {
      final row = Map<String, Object?>.from(raw as Map);
      final sessionId = row['session_id'] as String;
      telemetryBySession.putIfAbsent(sessionId, () => []).add(
            TelemetryPoint(
              sessionId: sessionId,
              secondOffset: (row['second_offset'] as num).toInt(),
              instantWpm: (row['instant_wpm'] as num).toDouble(),
              isPauseEvent: (row['is_pause_event'] as bool?) ?? false,
            ),
          );
    }

    await db.upsertSyncedSessionsAndTelemetry(
      sessions: sessions,
      telemetryBySession: telemetryBySession,
    );
  }

  Future<void> _pushPreferences(SupabaseClient client, String userId) async {
    if (!await PrefsSyncStore.isPending()) return;

    await _uploadPendingCustomAvatar(client, userId);

    final snapshot = await PrefsSyncStore.snapshot();
    await client.from('user_preferences').upsert({
      'user_id': userId,
      ...snapshot,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    await PrefsSyncStore.setPending(false);
  }

  Future<void> _uploadPendingCustomAvatar(
    SupabaseClient client,
    String userId,
  ) async {
    final avatar = _ref.read(userAvatarProvider);
    if (!avatar.needsRemoteUpload) return;

    final storage = _ref.read(avatarStorageServiceProvider);
    final bytes = await storage.readLocalBytes(avatar.localFilePath);
    if (bytes == null) return;

    final remotePath =
        '$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await client.storage.from(avatarStorageBucket).uploadBinary(
          remotePath,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: true,
          ),
        );

    await _ref.read(userAvatarProvider.notifier).markRemoteSynced(
          localFilePath: avatar.localFilePath!,
          remoteStoragePath: remotePath,
        );
  }

  Future<void> _pullPreferences(SupabaseClient client, String userId) async {
    if (await PrefsSyncStore.isPending()) return;

    final row = await client
        .from('user_preferences')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return;

    final activeProfileId = row['active_profile_id'] as String?;
    final remoteAvatar = await _resolveRemoteAvatar(
      client,
      row['avatar_ref'] as String?,
    );

    await PrefsSyncStore.applyRemote(
      speakerName: row['speaker_name'] as String?,
      themeMode: row['theme_mode'] as String?,
      darkStageHudMode: row['dark_stage_hud_mode'] as bool?,
      activeProfileId: activeProfileId,
      avatar: remoteAvatar,
    );
    if (activeProfileId != null && activeProfileId.isNotEmpty) {
      await _ref.read(dbHelperProvider).setActiveProfile(activeProfileId);
    }
  }

  Future<UserAvatar?> _resolveRemoteAvatar(
    SupabaseClient client,
    String? rawAvatarRef,
  ) async {
    if (rawAvatarRef == null) return null;
    final parsed = UserAvatar.fromSyncString(rawAvatarRef);
    final current = _ref.read(userAvatarProvider);
    final storage = _ref.read(avatarStorageServiceProvider);

    if (parsed.isCustom && parsed.remoteStoragePath != null) {
      final remotePath = parsed.remoteStoragePath!;
      final alreadyCachedLocally = current.isCustom &&
          current.remoteStoragePath == remotePath &&
          current.localFilePath != null &&
          File(current.localFilePath!).existsSync();
      if (alreadyCachedLocally) {
        return current;
      }

      try {
        final bytes = await client.storage
            .from(avatarStorageBucket)
            .download(remotePath);
        final savedPath = await storage.saveAvatarBytes(
          bytes,
          previousLocalPath: current.localFilePath,
        );
        return UserAvatar.custom(
          localFilePath: savedPath,
          remoteStoragePath: remotePath,
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('SyncService avatar download failed: $e');
        }
        return null;
      }
    }

    if (current.localFilePath != null) {
      await storage.deleteLocalAvatar(current.localFilePath);
    }
    return parsed;
  }
}
