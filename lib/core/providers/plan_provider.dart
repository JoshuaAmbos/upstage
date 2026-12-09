import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_preferences_provider.dart';

/// Feature limits enforced for the Free tier.
class PlanLimits {
  const PlanLimits._();

  static const int maxFreeProfiles = 2;
  static const int maxFreeVisibleSessions = 5;
}

/// Pro-gated features used to tailor paywall messaging.
enum ProFeature {
  general,
  unlimitedProfiles,
  unlimitedSessions,
  darkStageHud,
  cloudSync,
}

/// Persisted prototype entitlement flag (`false` = Free, `true` = Pro).
final isProProvider = NotifierProvider<IsProNotifier, bool>(IsProNotifier.new);

/// Whether Dark Stage HUD Mode is both enabled in preferences and unlocked.
final effectiveDarkStageHudProvider = Provider<bool>((ref) {
  final isPro = ref.watch(isProProvider);
  final darkStageHud = ref.watch(darkStageHudModeProvider);
  return isPro && darkStageHud;
});

class IsProNotifier extends Notifier<bool> {
  @override
  bool build() {
    _loadPersisted();
    return AppPrefsCache.isPro;
  }

  Future<void> _loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(AppPrefsKeys.isPro);
      if (saved == null) return;
      AppPrefsCache.isPro = saved;
      if (state != saved) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<void> setPro(bool enabled) async {
    AppPrefsCache.isPro = enabled;
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppPrefsKeys.isPro, enabled);
    } catch (_) {}
  }

  Future<void> toggle() => setPro(!state);
}
