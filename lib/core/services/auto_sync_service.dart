import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_preferences_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/plan_provider.dart';
import 'sync_service.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');

/// Automatically runs periodic and app-resume sync when the user has a linked
/// (non-anonymous) Supabase account and an internet connection is available.
final autoSyncServiceProvider = Provider<AutoSyncService>((ref) {
  final service = AutoSyncService(ref);
  ref.onDispose(service.dispose);
  return service;
});

class AutoSyncService {
  static const Duration syncInterval = Duration(minutes: 5);
  static const Duration _preferenceDebounce = Duration(seconds: 2);

  final Ref _ref;
  Timer? _periodicTimer;
  Timer? _prefsDebounceTimer;
  AppLifecycleListener? _lifecycleListener;
  bool _disposed = false;

  AutoSyncService(this._ref) {
    _configureForUser();

    _ref.listen(currentUserProvider, (previous, next) {
      _configureForUser();
      if (next != null &&
          !next.isAnonymous &&
          (previous == null || previous.isAnonymous || previous.id != next.id)) {
        unawaited(syncIfLinkedAndOnline());
      }
    });

    _ref.listen(scheduledAutoSyncProvider, (_, next) {
      _configureForUser();
      if (next) {
        unawaited(syncIfLinkedAndOnline());
      }
    });

    _ref.listen(isProProvider, (_, next) {
      _configureForUser();
      if (next) {
        unawaited(syncIfLinkedAndOnline());
      }
    });

    _ref.listen(themeModeProvider, (_, _) => _schedulePrefsSync());
    _ref.listen(darkStageHudModeProvider, (_, _) => _schedulePrefsSync());
    _ref.listen(speakerNameProvider, (_, _) => _schedulePrefsSync());
    _ref.listen(userAvatarProvider, (_, _) => _schedulePrefsSync());
  }

  bool get _isLinkedAndConfigured {
    final isPro = _ref.read(isProProvider);
    final client = _ref.read(supabaseClientProvider);
    final user = _ref.read(currentUserProvider);
    final enabled = _ref.read(scheduledAutoSyncProvider);
    return isPro && enabled && client != null && user != null && !user.isAnonymous;
  }

  void _configureForUser() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _lifecycleListener?.dispose();
    _lifecycleListener = null;

    if (_disposed || !_isLinkedAndConfigured) return;

    _periodicTimer = Timer.periodic(syncInterval, (_) {
      unawaited(syncIfLinkedAndOnline());
    });

    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        unawaited(syncIfLinkedAndOnline());
      },
    );
  }

  void _schedulePrefsSync() {
    if (_disposed || !_isLinkedAndConfigured) return;
    _prefsDebounceTimer?.cancel();
    _prefsDebounceTimer = Timer(_preferenceDebounce, () {
      unawaited(syncIfLinkedAndOnline());
    });
  }

  Future<bool> syncIfLinkedAndOnline() async {
    if (_disposed || !_isLinkedAndConfigured) return false;
    if (!await _hasInternetConnection()) return false;
    return _ref.read(syncServiceProvider).syncAll();
  }

  Future<bool> _hasInternetConnection() async {
    if (kIsWeb) return true;
    final host = Uri.tryParse(_supabaseUrl)?.host;
    if (host == null || host.isEmpty) return false;
    try {
      final result = await InternetAddress.lookup(host).timeout(
        const Duration(seconds: 2),
      );
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    _disposed = true;
    _periodicTimer?.cancel();
    _prefsDebounceTimer?.cancel();
    _lifecycleListener?.dispose();
  }
}
