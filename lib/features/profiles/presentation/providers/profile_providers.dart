import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/db_helper.dart';
import '../../../../core/models/target_profile.dart';
import '../../domain/speech_profile.dart';

final dbHelperProvider = Provider<DbHelper>((ref) {
  return DbHelper.instance;
});

final profilesListProvider = FutureProvider<List<SpeechProfile>>((ref) async {
  final db = ref.watch(dbHelperProvider);
  return db.getAllProfiles();
});

final activeProfileProvider =
    AsyncNotifierProvider<ActiveProfileNotifier, SpeechProfile>(
  ActiveProfileNotifier.new,
);

class ActiveProfileNotifier extends AsyncNotifier<SpeechProfile> {
  @override
  FutureOr<SpeechProfile> build() async {
    final db = ref.watch(dbHelperProvider);
    return db.getActiveProfile();
  }

  Future<void> setActiveProfile(String profileId) async {
    final db = ref.read(dbHelperProvider);
    await db.setActiveProfile(profileId);
    final updated = await db.getActiveProfile();
    state = AsyncData(updated);
    ref.invalidate(profilesListProvider);
  }

  Future<SpeechProfile> saveOnboardingProfile(TargetProfile target) async {
    final db = ref.read(dbHelperProvider);
    final candidate = SpeechProfile.fromTargetProfile(target, isActive: true);
    final active = await db.saveOnboardingProfile(candidate);
    state = AsyncData(active);
    ref.invalidate(profilesListProvider);
    return active;
  }

  Future<SpeechProfile> createProfile(
    TargetProfile target, {
    bool setActive = true,
  }) async {
    final db = ref.read(dbHelperProvider);
    final created = await db.saveProfile(
      SpeechProfile.fromTargetProfile(target, isActive: setActive),
      setActive: setActive,
    );
    if (setActive) {
      state = AsyncData(created);
    }
    ref.invalidate(profilesListProvider);
    return created;
  }

  Future<void> deleteProfile(String profileId) async {
    final db = ref.read(dbHelperProvider);
    await db.deleteProfile(profileId);
    final active = await db.getActiveProfile();
    state = AsyncData(active);
    ref.invalidate(profilesListProvider);
  }
}
