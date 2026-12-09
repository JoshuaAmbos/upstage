import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/db_helper.dart';
import '../../../../core/models/target_preset.dart';
import '../../../../core/providers/app_preferences_provider.dart';
import '../../../../core/services/sync_service.dart';
import '../../domain/speech_preset.dart';

final dbHelperProvider = Provider<DbHelper>((ref) {
  return DbHelper.instance;
});

final presetsListProvider = FutureProvider<List<SpeechPreset>>((ref) async {
  final db = ref.watch(dbHelperProvider);
  return db.getAllPresets();
});

final presetSessionCountsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final db = ref.watch(dbHelperProvider);
  return db.getSessionCountsByPreset();
});

final activePresetProvider =
    AsyncNotifierProvider<ActivePresetNotifier, SpeechPreset>(
  ActivePresetNotifier.new,
);

class ActivePresetNotifier extends AsyncNotifier<SpeechPreset> {
  @override
  FutureOr<SpeechPreset> build() async {
    final db = ref.watch(dbHelperProvider);
    final active = await db.getActivePreset();
    await ActivePresetIdStore.write(active.id, markSyncPending: false);
    return active;
  }

  Future<void> setActivePreset(String presetId) async {
    final db = ref.read(dbHelperProvider);
    await db.setActivePreset(presetId);
    final updated = await db.getActivePreset();
    await ActivePresetIdStore.write(updated.id);
    state = AsyncData(updated);
    ref.invalidate(presetsListProvider);
    ref.read(syncServiceProvider).scheduleSync();
  }

  Future<SpeechPreset> saveOnboardingPreset(TargetPreset target) async {
    final db = ref.read(dbHelperProvider);
    final candidate = SpeechPreset.fromTargetPreset(target, isActive: true);
    final active = await db.saveOnboardingPreset(candidate);
    await ActivePresetIdStore.write(active.id);
    state = AsyncData(active);
    ref.invalidate(presetsListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return active;
  }

  Future<SpeechPreset> createPreset(
    TargetPreset target, {
    bool setActive = true,
  }) async {
    final db = ref.read(dbHelperProvider);
    final created = await db.savePreset(
      SpeechPreset.fromTargetPreset(target, isActive: setActive),
      setActive: setActive,
    );
    if (setActive) {
      await ActivePresetIdStore.write(created.id);
      state = AsyncData(created);
    }
    ref.invalidate(presetsListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return created;
  }

  Future<SpeechPreset> updatePreset(
    SpeechPreset preset, {
    bool? setActive,
  }) async {
    final db = ref.read(dbHelperProvider);
    final updated = await db.updatePreset(
      preset.copyWith(title: preset.title.trim()),
      setActive: setActive,
    );
    final active = await db.getActivePreset();
    await ActivePresetIdStore.write(active.id);
    state = AsyncData(active);
    ref.invalidate(presetsListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return updated;
  }

  Future<SpeechPreset> duplicatePreset(SpeechPreset source) async {
    final db = ref.read(dbHelperProvider);
    final existing = await db.getAllPresets();
    final existingTitles =
        existing.map((p) => p.title.trim().toLowerCase()).toSet();

    var candidateTitle = '${source.title.trim()} (Copy)';
    var suffix = 2;
    while (existingTitles.contains(candidateTitle.toLowerCase())) {
      candidateTitle = '${source.title.trim()} (Copy $suffix)';
      suffix += 1;
    }

    final duplicated = SpeechPreset(
      id: SpeechPreset.fromTargetPreset(source.toTargetPreset()).id,
      title: candidateTitle,
      minWpm: source.minWpm,
      maxWpm: source.maxWpm,
      rushThreshold: source.rushThreshold,
      targetDurationSeconds: source.targetDurationSeconds,
      isActive: false,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    final saved = await db.savePreset(duplicated, setActive: false);
    ref.invalidate(presetsListProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return saved;
  }

  Future<bool> deletePreset(String presetId) async {
    final db = ref.read(dbHelperProvider);
    final deleted = await db.deletePreset(presetId);
    if (!deleted) return false;

    final active = await db.getActivePreset();
    await ActivePresetIdStore.write(active.id);
    state = AsyncData(active);
    ref.invalidate(presetsListProvider);
    ref.invalidate(presetSessionCountsProvider);
    ref.read(syncServiceProvider).scheduleSync();
    return true;
  }
}
