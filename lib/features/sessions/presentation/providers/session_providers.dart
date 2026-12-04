import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/sync_service.dart';
import '../../../profiles/presentation/providers/profile_providers.dart';
import '../../domain/rehearsal_session.dart';
import '../../domain/telemetry_point.dart';

final activeProfileSessionsProvider =
    FutureProvider<List<RehearsalSession>>((ref) async {
  final db = ref.watch(dbHelperProvider);
  final activeProfile = await ref.watch(activeProfileProvider.future);
  return db.getSessionsForProfile(activeProfile.id);
});

final sessionTelemetryProvider =
    FutureProvider.family<List<TelemetryPoint>, String>((ref, sessionId) {
  final db = ref.watch(dbHelperProvider);
  return db.getTelemetryForSession(sessionId);
});

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  return SessionRepository(ref);
});

class SessionRepository {
  final Ref _ref;

  const SessionRepository(this._ref);

  Future<void> saveSession({
    required RehearsalSession session,
    required List<TelemetryPoint> telemetryPoints,
  }) async {
    final db = _ref.read(dbHelperProvider);
    await db.saveSessionWithTelemetry(
      session: session,
      telemetryPoints: telemetryPoints,
    );
    _ref.invalidate(activeProfileSessionsProvider);
    _ref.invalidate(profileSessionCountsProvider);
    _ref.read(syncServiceProvider).scheduleSync();
  }

  Future<void> updateReflectionNotes({
    required String sessionId,
    required String? reflectionNotes,
  }) async {
    final db = _ref.read(dbHelperProvider);
    await db.updateSessionReflectionNotes(sessionId, reflectionNotes);
    _ref.invalidate(activeProfileSessionsProvider);
    _ref.read(syncServiceProvider).scheduleSync();
  }

  Future<void> deleteSession(String sessionId) async {
    final db = _ref.read(dbHelperProvider);
    await db.deleteSession(sessionId);
    _ref.invalidate(activeProfileSessionsProvider);
    _ref.invalidate(profileSessionCountsProvider);
    _ref.read(syncServiceProvider).scheduleSync();
  }

  Future<List<TelemetryPoint>> getTelemetry(String sessionId) {
    final db = _ref.read(dbHelperProvider);
    return db.getTelemetryForSession(sessionId);
  }
}
