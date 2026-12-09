import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPrefsKeys {
  static const String speakerName = 'upstage_speaker_name';
  static const String themeMode = 'upstage_theme_mode';
  static const String darkStageHudMode = 'upstage_dark_stage_hud_mode';
  static const String onboardingCompleted = 'upstage_onboarding_completed';
  static const String activeProfileId = 'upstage_active_profile_id';
  static const String prefsSyncPending = 'upstage_prefs_sync_pending';
  static const String scheduledAutoSync = 'upstage_scheduled_auto_sync';
  static const String showTranscriptInSessions =
      'upstage_show_transcript_in_sessions';
  static const String isPro = 'upstage_is_pro';
}

class AppPrefsCache {
  static String? speakerName;
  static ThemeMode? themeMode;
  static bool darkStageHudMode = false;
  static bool onboardingCompleted = false;
  static String? activeProfileId;
  static bool prefsSyncPending = false;
  static bool scheduledAutoSync = true;
  static bool showTranscriptInSessions = false;
  static bool isPro = false;

  static Future<void> preload() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      speakerName = prefs.getString(AppPrefsKeys.speakerName)?.trim();
      activeProfileId = prefs.getString(AppPrefsKeys.activeProfileId);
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
    activeProfileId = null;
    prefsSyncPending = false;
    scheduledAutoSync = true;
    showTranscriptInSessions = false;
    isPro = false;
  }
}

class PrefsSyncStore {
  const PrefsSyncStore._();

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
    String? activeProfileId = AppPrefsCache.activeProfileId;
    bool darkStageHud = AppPrefsCache.darkStageHudMode;
    String themeStr = switch (AppPrefsCache.themeMode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      _ => 'system',
    };

    try {
      final prefs = await SharedPreferences.getInstance();
      speakerName = prefs.getString(AppPrefsKeys.speakerName)?.trim() ?? speakerName;
      activeProfileId = prefs.getString(AppPrefsKeys.activeProfileId) ?? activeProfileId;
      darkStageHud = prefs.getBool(AppPrefsKeys.darkStageHudMode) ?? darkStageHud;
      themeStr = prefs.getString(AppPrefsKeys.themeMode) ?? themeStr;
    } catch (_) {}

    return {
      'speaker_name': (speakerName?.isNotEmpty ?? false) ? speakerName : null,
      'theme_mode': themeStr,
      'dark_stage_hud_mode': darkStageHud,
      'active_profile_id': activeProfileId,
    };
  }

  static Future<void> applyRemote({
    String? speakerName,
    String? themeMode,
    bool? darkStageHudMode,
    String? activeProfileId,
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
      if (activeProfileId != null && activeProfileId.isNotEmpty) {
        AppPrefsCache.activeProfileId = activeProfileId;
        await prefs.setString(AppPrefsKeys.activeProfileId, activeProfileId);
      }
      await setPending(false);
    } catch (_) {}
  }
}

class ActiveProfileIdStore {
  const ActiveProfileIdStore._();

  static Future<String?> read() async {
    final cached = AppPrefsCache.activeProfileId;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(AppPrefsKeys.activeProfileId);
      AppPrefsCache.activeProfileId = stored;
      return stored;
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String profileId) async {
    AppPrefsCache.activeProfileId = profileId;
    AppPrefsCache.prefsSyncPending = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppPrefsKeys.activeProfileId, profileId);
      await prefs.setBool(AppPrefsKeys.prefsSyncPending, true);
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
