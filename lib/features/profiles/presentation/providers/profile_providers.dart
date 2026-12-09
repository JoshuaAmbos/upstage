import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/db_helper.dart';
import '../../../../core/models/target_profile.dart';
import '../../../../core/providers/app_preferences_provider.dart';
import '../../../../core/services/sync_service.dart';
import '../../domain/speech_profile.dart';

final dbHelperProvider = Provider<DbHelper>((ref) {
  return DbHelper.instance;
});

final profilesListProvider = FutureProvider<List<SpeechProfile>>((ref) async {
  final db = ref.watch(dbHelperProvider);
  return db.getAllProfiles();
});

final profileSessionCountsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final db = ref.watch(dbHelperProvider);
  return db.getSessionCountsByProfile();
});

final activeProfileProvider =
    AsyncNotifierProvider<ActiveProfileNotifier, SpeechProfile>(
  ActiveProfileNotifier.new,
);

class ActiveProfileNotifier extends AsyncNotifier<SpeechProfile> {
  @override
  FutureOr<SpeechProfile> build() async {
    final db = ref.watch(dbHelperProvider);
    final active = await db.getActiveProfile();
    await ActiveProfileIdStore.write(active.id);
    return active;
  }

  Future<void> setActiveProfile(String profileId) async {
    final db = ref.read(dbHelperProvider);
    await db.setActiveProfile(profileId);
    final updated = await db.getActiveProfile();
    await ActiveProfileIdStore.write(updated.id);
    state = AsyncData(updated);
    ref.invalidate(profilesListProvider);
    ref.read(syncServiceProvider).scheduleSync();
  }

  Future<SpeechProfile> saveOnboardingProfile(TargetProfile target) async {
    final db = ref.read(dbHelperProvider);
    final candidate = SpeechProfile.fromTargetProfile(target, isActive: true);
    final active = await db.saveOnboardingProfile(candidate);
    await ActiveProfileIdStore.write(active.id);
    state = AsyncData(active);
    ref.invalidate(profilesListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return active;
  }

  Future<SpeechProfile> createProfile(
    TargetProfile target, {
    bool setActive = true,
    String? avatarRef,
    String? localImagePath,
  }) async {
    final db = ref.read(dbHelperProvider);
    final created = await db.saveProfile(
      SpeechProfile.fromTargetProfile(target, isActive: setActive).copyWith(
        avatarRef: avatarRef,
        localImagePath: localImagePath,
      ),
      setActive: setActive,
    );
    if (setActive) {
      await ActiveProfileIdStore.write(created.id);
      state = AsyncData(created);
    }
    ref.invalidate(profilesListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return created;
  }

  Future<SpeechProfile> updateProfile(
    SpeechProfile profile, {
    bool? setActive,
  }) async {
    final db = ref.read(dbHelperProvider);
    final updated = await db.updateProfile(
      profile.copyWith(title: profile.title.trim()),
      setActive: setActive,
    );
    final active = await db.getActiveProfile();
    await ActiveProfileIdStore.write(active.id);
    state = AsyncData(active);
    ref.invalidate(profilesListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return updated;
  }

  Future<SpeechProfile> duplicateProfile(SpeechProfile source) async {
    final db = ref.read(dbHelperProvider);
    final existing = await db.getAllProfiles();
    final existingTitles =
        existing.map((p) => p.title.trim().toLowerCase()).toSet();

    var candidateTitle = '${source.title.trim()} (Copy)';
    var suffix = 2;
    while (existingTitles.contains(candidateTitle.toLowerCase())) {
      candidateTitle = '${source.title.trim()} (Copy $suffix)';
      suffix += 1;
    }

    final duplicated = SpeechProfile(
      id: SpeechProfile.fromTargetProfile(source.toTargetProfile()).id,
      title: candidateTitle,
      minWpm: source.minWpm,
      maxWpm: source.maxWpm,
      rushThreshold: source.rushThreshold,
      targetDurationSeconds: source.targetDurationSeconds,
      isActive: false,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      avatarRef: source.avatarRef,
      localImagePath: source.localImagePath,
    );
    final saved = await db.saveProfile(duplicated, setActive: false);
    ref.invalidate(profilesListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return saved;
  }

  Future<bool> deleteProfile(String profileId) async {
    final db = ref.read(dbHelperProvider);
    final deleted = await db.deleteProfile(profileId);
    if (!deleted) return false;

    final active = await db.getActiveProfile();
    await ActiveProfileIdStore.write(active.id);
    state = AsyncData(active);
    ref.invalidate(profilesListProvider);
    ref.invalidate(profileSessionCountsProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return true;
  }
}
