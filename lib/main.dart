import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/providers/app_preferences_provider.dart';
import 'core/services/auto_sync_service.dart';
import 'core/theme/app_theme.dart';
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

class _UpstageMaterialApp extends ConsumerWidget {
  const _UpstageMaterialApp();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(autoSyncServiceProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'Upstage',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      home: const SplashScreen(),
    );
  }
}
