import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_avatar.dart';
import '../services/avatar_storage_service.dart';
import '../services/sync_service.dart';

class AppPrefsKeys {
  static const String speakerName = 'upstage_speaker_name';
  static const String themeMode = 'upstage_theme_mode';
  static const String darkStageHudMode = 'upstage_dark_stage_hud_mode';
  static const String onboardingCompleted = 'upstage_onboarding_completed';
  static const String activePresetId = 'upstage_active_preset_id';
  static const String legacyActiveProfileId = 'upstage_active_profile_id';
  static const String prefsSyncPending = 'upstage_prefs_sync_pending';
  static const String scheduledAutoSync = 'upstage_scheduled_auto_sync';
  static const String showTranscriptInSessions =
      'upstage_show_transcript_in_sessions';
  static const String isPro = 'upstage_is_pro';
  static const String avatarType = 'upstage_avatar_type';
  static const String avatarAssetPath = 'upstage_avatar_asset_path';
  static const String avatarLocalPath = 'upstage_avatar_local_path';
  static const String avatarRemotePath = 'upstage_avatar_remote_path';
}

class AppPrefsCache {
  static String? speakerName;
  static ThemeMode? themeMode;
  static bool darkStageHudMode = false;
  static bool onboardingCompleted = false;
  static String? activePresetId;
  static bool prefsSyncPending = false;
  static bool scheduledAutoSync = true;
  static bool showTranscriptInSessions = false;
  static bool isPro = false;
  static UserAvatar userAvatar = UserAvatar.none;

  static UserAvatar _avatarFromPrefs(SharedPreferences prefs) {
    final rawType = prefs.getString(AppPrefsKeys.avatarType);
    if (rawType == UserAvatarType.preset.name) {
      final asset = prefs.getString(AppPrefsKeys.avatarAssetPath);
      return asset != null ? UserAvatar.preset(asset) : UserAvatar.none;
    }
    if (rawType == UserAvatarType.custom.name) {
      return UserAvatar.custom(
        localFilePath: prefs.getString(AppPrefsKeys.avatarLocalPath),
        remoteStoragePath: prefs.getString(AppPrefsKeys.avatarRemotePath),
      );
    }
    return UserAvatar.none;
  }

  static Future<void> persistAvatarToPrefs(
    SharedPreferences prefs,
    UserAvatar avatar, {
    required bool markSyncPending,
  }) async {
    userAvatar = avatar;
    await prefs.setString(AppPrefsKeys.avatarType, avatar.type.name);
    if (avatar.assetPath != null) {
      await prefs.setString(AppPrefsKeys.avatarAssetPath, avatar.assetPath!);
    } else {
      await prefs.remove(AppPrefsKeys.avatarAssetPath);
    }
    if (avatar.localFilePath != null) {
      await prefs.setString(
        AppPrefsKeys.avatarLocalPath,
        avatar.localFilePath!,
      );
    } else {
      await prefs.remove(AppPrefsKeys.avatarLocalPath);
    }
    if (avatar.remoteStoragePath != null) {
      await prefs.setString(
        AppPrefsKeys.avatarRemotePath,
        avatar.remoteStoragePath!,
      );
    } else {
      await prefs.remove(AppPrefsKeys.avatarRemotePath);
    }
    if (markSyncPending) {
      prefsSyncPending = true;
      PrefsSyncStore.bumpMutationVersion();
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, true);
    }
  }

  static Future<void> preload() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      speakerName = prefs.getString(AppPrefsKeys.speakerName)?.trim();
      activePresetId = prefs.getString(AppPrefsKeys.activePresetId) ??
          prefs.getString(AppPrefsKeys.legacyActiveProfileId);
      darkStageHudMode =
          prefs.getBool(AppPrefsKeys.darkStageHudMode) ?? false;
      onboardingCompleted =
          prefs.getBool(AppPrefsKeys.onboardingCompleted) ?? false;
      prefsSyncPending =
          prefs.getBool(AppPrefsKeys.prefsSyncPending) ?? false;
      scheduledAutoSync =
          prefs.getBool(AppPrefsKeys.scheduledAutoSync) ?? true;
      showTranscriptInSessions =
          prefs.getBool(AppPrefsKeys.showTranscriptInSessions) ?? false;
      isPro = prefs.getBool(AppPrefsKeys.isPro) ?? false;
      userAvatar = _avatarFromPrefs(prefs);
      final rawTheme = prefs.getString(AppPrefsKeys.themeMode);
      if (rawTheme != null) {
        themeMode = switch (rawTheme) {
          'dark' => ThemeMode.dark,
          'light' => ThemeMode.light,
          _ => ThemeMode.system,
        };
      }
    } catch (_) {}
  }

  static void resetForTesting() {
    speakerName = null;
    themeMode = null;
    darkStageHudMode = false;
    onboardingCompleted = false;
    activePresetId = null;
    prefsSyncPending = false;
    scheduledAutoSync = true;
    showTranscriptInSessions = false;
    isPro = false;
    userAvatar = UserAvatar.none;
    PrefsSyncStore.resetMutationVersionForTesting();
  }
}

class PrefsSyncStore {
  const PrefsSyncStore._();

  static int _mutationVersion = 0;

  static int get mutationVersion => _mutationVersion;

  static void bumpMutationVersion() {
    _mutationVersion += 1;
  }

  static void resetMutationVersionForTesting() {
    _mutationVersion = 0;
  }

  static Future<void> clearUserOwnedPrefs() async {
    bumpMutationVersion();
    AppPrefsCache.speakerName = null;
    AppPrefsCache.activePresetId = null;
    AppPrefsCache.userAvatar = UserAvatar.none;
    AppPrefsCache.prefsSyncPending = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppPrefsKeys.speakerName);
      await prefs.remove(AppPrefsKeys.activePresetId);
      await prefs.remove(AppPrefsKeys.legacyActiveProfileId);
      await prefs.remove(AppPrefsKeys.avatarType);
      await prefs.remove(AppPrefsKeys.avatarAssetPath);
      await prefs.remove(AppPrefsKeys.avatarLocalPath);
      await prefs.remove(AppPrefsKeys.avatarRemotePath);
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, false);
    } catch (_) {}
  }

  static Future<bool> isPending() async {
    if (AppPrefsCache.prefsSyncPending) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final pending = prefs.getBool(AppPrefsKeys.prefsSyncPending) ?? false;
      AppPrefsCache.prefsSyncPending = pending;
      return pending;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setPending(bool pending) async {
    AppPrefsCache.prefsSyncPending = pending;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, pending);
    } catch (_) {}
  }

  static Future<Map<String, Object?>> snapshot() async {
    String? speakerName = AppPrefsCache.speakerName;
    String? activePresetId = AppPrefsCache.activePresetId;
    bool darkStageHud = AppPrefsCache.darkStageHudMode;
    UserAvatar avatar = AppPrefsCache.userAvatar;
    String themeStr = switch (AppPrefsCache.themeMode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      _ => 'system',
    };

    try {
      final prefs = await SharedPreferences.getInstance();
      speakerName = prefs.getString(AppPrefsKeys.speakerName)?.trim() ?? speakerName;
      activePresetId = prefs.getString(AppPrefsKeys.activePresetId) ??
          prefs.getString(AppPrefsKeys.legacyActiveProfileId) ??
          activePresetId;
      darkStageHud = prefs.getBool(AppPrefsKeys.darkStageHudMode) ?? darkStageHud;
      themeStr = prefs.getString(AppPrefsKeys.themeMode) ?? themeStr;
      avatar = AppPrefsCache._avatarFromPrefs(prefs);
      AppPrefsCache.userAvatar = avatar;
    } catch (_) {}

    return {
      'speaker_name': (speakerName?.isNotEmpty ?? false) ? speakerName : null,
      'theme_mode': themeStr,
      'dark_stage_hud_mode': darkStageHud,
      'active_preset_id': activePresetId,
      if (avatar.toSyncString() != null) 'avatar_ref': avatar.toSyncString(),
    };
  }

  static Future<void> applyRemote({
    String? speakerName,
    String? themeMode,
    bool? darkStageHudMode,
    String? activePresetId,
    UserAvatar? avatar,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (speakerName != null && speakerName.trim().isNotEmpty) {
        final trimmed = speakerName.trim();
        AppPrefsCache.speakerName = trimmed;
        await prefs.setString(AppPrefsKeys.speakerName, trimmed);
      }
      if (themeMode != null) {
        AppPrefsCache.themeMode = switch (themeMode) {
          'dark' => ThemeMode.dark,
          'light' => ThemeMode.light,
          _ => ThemeMode.system,
        };
        await prefs.setString(AppPrefsKeys.themeMode, themeMode);
      }
      if (darkStageHudMode != null) {
        AppPrefsCache.darkStageHudMode = darkStageHudMode;
        await prefs.setBool(AppPrefsKeys.darkStageHudMode, darkStageHudMode);
      }
      if (activePresetId != null && activePresetId.isNotEmpty) {
        AppPrefsCache.activePresetId = activePresetId;
        await prefs.setString(AppPrefsKeys.activePresetId, activePresetId);
      }
      if (avatar != null) {
        await AppPrefsCache.persistAvatarToPrefs(
          prefs,
          avatar,
          markSyncPending: false,
        );
      }
      await setPending(false);
    } catch (_) {}
  }
}

class ActivePresetIdStore {
  const ActivePresetIdStore._();

  static Future<String?> read() async {
    final cached = AppPrefsCache.activePresetId;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(AppPrefsKeys.activePresetId) ??
          prefs.getString(AppPrefsKeys.legacyActiveProfileId);
      AppPrefsCache.activePresetId = stored;
      return stored;
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(
    String presetId, {
    bool markSyncPending = true,
  }) async {
    final changed = AppPrefsCache.activePresetId != presetId;
    AppPrefsCache.activePresetId = presetId;
    if (markSyncPending && changed) {
      AppPrefsCache.prefsSyncPending = true;
      PrefsSyncStore.bumpMutationVersion();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppPrefsKeys.activePresetId, presetId);
      if (markSyncPending && changed) {
        await prefs.setBool(AppPrefsKeys.prefsSyncPending, true);
      }
    } catch (_) {}
  }
}

class EnsureProviderScope extends StatelessWidget {
  final Widget child;

  const EnsureProviderScope({
    super.key,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
      return child;
    } catch (_) {
      return ProviderScope(child: child);
    }
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    _loadPersistedTheme();
    return AppPrefsCache.themeMode ?? ThemeMode.system;
  }

  Future<void> _loadPersistedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(AppPrefsKeys.themeMode);
      if (raw == null) return;
      final mode = switch (raw) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
      AppPrefsCache.themeMode = mode;
      if (state != mode) {
        state = mode;
      }
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    AppPrefsCache.themeMode = mode;
    AppPrefsCache.prefsSyncPending = true;
    PrefsSyncStore.bumpMutationVersion();
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      final serialized = switch (mode) {
        ThemeMode.dark => 'dark',
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
      };
      await prefs.setString(AppPrefsKeys.themeMode, serialized);
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, true);
    } catch (_) {}
  }
}

final darkStageHudModeProvider =
    NotifierProvider<DarkStageHudModeNotifier, bool>(
  DarkStageHudModeNotifier.new,
);

class DarkStageHudModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    _loadPersisted();
    return AppPrefsCache.darkStageHudMode;
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(AppPrefsKeys.darkStageHudMode);
      if (saved == null) return;
      AppPrefsCache.darkStageHudMode = saved;
      if (state != saved) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    AppPrefsCache.darkStageHudMode = enabled;
    AppPrefsCache.prefsSyncPending = true;
    PrefsSyncStore.bumpMutationVersion();
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppPrefsKeys.darkStageHudMode, enabled);
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, true);
    } catch (_) {}
  }
}

final scheduledAutoSyncProvider =
    NotifierProvider<ScheduledAutoSyncNotifier, bool>(
  ScheduledAutoSyncNotifier.new,
);

class ScheduledAutoSyncNotifier extends Notifier<bool> {
  @override
  bool build() {
    _loadPersisted();
    return AppPrefsCache.scheduledAutoSync;
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(AppPrefsKeys.scheduledAutoSync);
      if (saved == null) return;
      AppPrefsCache.scheduledAutoSync = saved;
      if (state != saved) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    AppPrefsCache.scheduledAutoSync = enabled;
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppPrefsKeys.scheduledAutoSync, enabled);
    } catch (_) {}
  }
}

final speakerNameProvider =
    AsyncNotifierProvider<SpeakerNameNotifier, String>(SpeakerNameNotifier.new);

class SpeakerNameNotifier extends AsyncNotifier<String> {
  @override
  FutureOr<String> build() async {
    final cached = AppPrefsCache.speakerName;
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(AppPrefsKeys.speakerName)?.trim();
      if (saved != null && saved.isNotEmpty) {
        AppPrefsCache.speakerName = saved;
        return saved;
      }
    } catch (_) {}
    return '';
  }

  void setSpeakerNameSync(String name) {
    final trimmed = name.trim();
    AppPrefsCache.speakerName = trimmed;
    state = AsyncData(trimmed);
    _persistNameAsync(trimmed, markCompleted: false);
  }

  Future<void> setSpeakerName(String name) async {
    final trimmed = name.trim();
    AppPrefsCache.speakerName = trimmed;
    state = AsyncData(trimmed);
    await _persistNameAsync(trimmed, markCompleted: false);
  }

  void markOnboardingCompletedSync(String name) {
    final trimmed = name.trim();
    AppPrefsCache.speakerName = trimmed;
    AppPrefsCache.onboardingCompleted = true;
    state = AsyncData(trimmed);
    _persistNameAsync(trimmed, markCompleted: true);
  }

  Future<void> markOnboardingCompleted(String name) async {
    final trimmed = name.trim();
    AppPrefsCache.speakerName = trimmed;
    AppPrefsCache.onboardingCompleted = true;
    state = AsyncData(trimmed);
    await _persistNameAsync(trimmed, markCompleted: true);
  }

  Future<void> _persistNameAsync(
    String trimmed, {
    required bool markCompleted,
  }) async {
    AppPrefsCache.prefsSyncPending = true;
    PrefsSyncStore.bumpMutationVersion();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppPrefsKeys.speakerName, trimmed);
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, true);
      if (markCompleted) {
        await prefs.setBool(AppPrefsKeys.onboardingCompleted, true);
      }
    } catch (_) {}
  }
}

final userAvatarProvider =
    NotifierProvider<UserAvatarNotifier, UserAvatar>(UserAvatarNotifier.new);

class UserAvatarNotifier extends Notifier<UserAvatar> {
  int _mutationVersion = 0;

  @override
  UserAvatar build() {
    _loadPersisted();
    return AppPrefsCache.userAvatar;
  }

  Future<void> _loadPersisted() async {
    final version = _mutationVersion;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (version != _mutationVersion) return;
      final saved = AppPrefsCache._avatarFromPrefs(prefs);
      AppPrefsCache.userAvatar = saved;
      if (state != saved) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setPresetAvatar(String assetPath) async {
    _mutationVersion += 1;
    final previousLocal = state.localFilePath;
    final next = UserAvatar.preset(assetPath);
    AppPrefsCache.userAvatar = next;
    AppPrefsCache.prefsSyncPending = true;
    PrefsSyncStore.bumpMutationVersion();
    state = next;
    if (previousLocal != null) {
      await ref.read(avatarStorageServiceProvider).deleteLocalAvatar(previousLocal);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await AppPrefsCache.persistAvatarToPrefs(
        prefs,
        next,
        markSyncPending: true,
      );
    } catch (_) {}
    ref.read(syncServiceProvider).scheduleSync();
  }

  Future<void> setCustomAvatarBytes(Uint8List bytes) async {
    if (bytes.isEmpty) return;
    _mutationVersion += 1;
    final storage = ref.read(avatarStorageServiceProvider);
    final savedPath = await storage.saveAvatarBytes(
      bytes,
      previousLocalPath: state.localFilePath,
    );
    final next = UserAvatar.custom(localFilePath: savedPath);
    AppPrefsCache.userAvatar = next;
    AppPrefsCache.prefsSyncPending = true;
    PrefsSyncStore.bumpMutationVersion();
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await AppPrefsCache.persistAvatarToPrefs(
        prefs,
        next,
        markSyncPending: true,
      );
    } catch (_) {}
    ref.read(syncServiceProvider).scheduleSync();
  }

  Future<void> clearAvatar() async {
    _mutationVersion += 1;
    final previousLocal = state.localFilePath;
    AppPrefsCache.userAvatar = UserAvatar.none;
    AppPrefsCache.prefsSyncPending = true;
    PrefsSyncStore.bumpMutationVersion();
    state = UserAvatar.none;
    if (previousLocal != null) {
      await ref.read(avatarStorageServiceProvider).deleteLocalAvatar(previousLocal);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await AppPrefsCache.persistAvatarToPrefs(
        prefs,
        UserAvatar.none,
        markSyncPending: true,
      );
    } catch (_) {}
    ref.read(syncServiceProvider).scheduleSync();
  }

  Future<void> markRemoteSynced({
    required String localFilePath,
    required String remoteStoragePath,
  }) async {
    _mutationVersion += 1;
    final next = UserAvatar.custom(
      localFilePath: localFilePath,
      remoteStoragePath: remoteStoragePath,
    );
    AppPrefsCache.userAvatar = next;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await AppPrefsCache.persistAvatarToPrefs(
        prefs,
        next,
        markSyncPending: false,
      );
    } catch (_) {}
  }
}


final showTranscriptInSessionsProvider =
    NotifierProvider<ShowTranscriptInSessionsNotifier, bool>(
  ShowTranscriptInSessionsNotifier.new,
);

class ShowTranscriptInSessionsNotifier extends Notifier<bool> {
  @override
  bool build() {
    _loadPersisted();
    return AppPrefsCache.showTranscriptInSessions;
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(AppPrefsKeys.showTranscriptInSessions);
      if (saved == null) return;
      AppPrefsCache.showTranscriptInSessions = saved;
      if (state != saved) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    AppPrefsCache.showTranscriptInSessions = enabled;
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppPrefsKeys.showTranscriptInSessions, enabled);
    } catch (_) {}
  }
}

