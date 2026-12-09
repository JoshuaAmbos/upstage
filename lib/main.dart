import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/providers/app_preferences_provider.dart';
import 'core/providers/auth_provider.dart';
import 'core/services/auto_sync_service.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/supabase_auth_dialog.dart';
import 'screens/splash_screen.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['alohe/avatars'],
      'Predefined speaker profile avatars in assets/user_avatars/ are sourced from https://github.com/alohe/avatars.',
    );
  });
  await AppPrefsCache.preload();
  if (_supabaseUrl.isNotEmpty && _supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabaseAnonKey,
    );
  } else if (kDebugMode) {
    debugPrint(
      'Supabase not initialized: pass --dart-define-from-file=.env to enable cloud sync.',
    );
  }
  runApp(
    const ProviderScope(
      child: UpstageApp(),
    ),
  );
}

class UpstageApp extends StatelessWidget {
  const UpstageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const EnsureProviderScope(
      child: _UpstageMaterialApp(),
    );
  }
}

class _UpstageMaterialApp extends ConsumerStatefulWidget {
  const _UpstageMaterialApp();

  @override
  ConsumerState<_UpstageMaterialApp> createState() =>
      _UpstageMaterialAppState();
}

class _UpstageMaterialAppState extends ConsumerState<_UpstageMaterialApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final _SplashCompletionObserver _navObserver;
  String? _lastUserId;
  bool _hasPassedSplash = false;
  bool _pendingPasswordRecovery = false;
  bool _isRecoverySheetOpen = false;

  @override
  void initState() {
    super.initState();
    _lastUserId = ref.read(currentUserProvider)?.id;
    _navObserver = _SplashCompletionObserver(onSplashReplaced: () {
      _hasPassedSplash = true;
      _maybeOpenRecoverySheet();
    });
  }

  Future<void> _onPasswordRecovery(
    String? previousUserId,
    String? recoveredUserId,
  ) async {
    await ref
        .read(authControllerProvider)
        .resetLocalDataIfUserChanged(previousUserId, recoveredUserId);
    if (!mounted) return;
    _pendingPasswordRecovery = true;
    _maybeOpenRecoverySheet();
  }

  void _maybeOpenRecoverySheet() {
    if (!mounted ||
        !_hasPassedSplash ||
        !_pendingPasswordRecovery ||
        _isRecoverySheetOpen) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navContext = _navigatorKey.currentContext;
      if (!mounted ||
          navContext == null ||
          !navContext.mounted ||
          !_pendingPasswordRecovery ||
          _isRecoverySheetOpen) {
        return;
      }
      _pendingPasswordRecovery = false;
      _isRecoverySheetOpen = true;
      try {
        await showUpdatePasswordDialog(navContext, ref);
      } finally {
        _isRecoverySheetOpen = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(autoSyncServiceProvider);
    ref.listen<AsyncValue<AuthState>>(authStateProvider, (_, next) {
      final authState = next.value;
      if (authState == null) return;
      if (authState.event == AuthChangeEvent.signedOut) {
        _lastUserId = null;
        return;
      }
      if (authState.event == AuthChangeEvent.passwordRecovery) {
        final previousUserId = _lastUserId;
        final recoveredUserId = authState.session?.user.id;
        _lastUserId = recoveredUserId;
        unawaited(_onPasswordRecovery(previousUserId, recoveredUserId));
        return;
      }
      if (authState.session?.user != null) {
        _lastUserId = authState.session!.user.id;
      }
    });

    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [_navObserver],
      title: 'Upstage',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const SplashScreen(),
    );
  }
}

class _SplashCompletionObserver extends NavigatorObserver {
  final VoidCallback onSplashReplaced;

  _SplashCompletionObserver({required this.onSplashReplaced});

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute?.settings.name == Navigator.defaultRouteName) {
      onSplashReplaced();
    }
  }
}
