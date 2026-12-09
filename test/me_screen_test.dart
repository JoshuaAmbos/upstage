import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/theme/hud_colors.dart';
import 'package:cce106_upstage/core/widgets/paywall_sheet.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/hud/presentation/hud_screen.dart';
import 'package:cce106_upstage/features/me/presentation/me_screen.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<DbHelper> _openTestDb() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: DbHelper.configureDatabase,
      onCreate: DbHelper.createSchema,
    ),
  );
  return DbHelper.withDatabase(db);
}

void main() {
  setUp(() {
    AppPrefsCache.resetForTesting();
    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Joshua Ambos',
      AppPrefsKeys.onboardingCompleted: true,
    });
  });

  testWidgets(
      'MeScreen shows account details only and Settings Dark Stage HUD Mode affects Live HUD only',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await _openTestDb();
    addTearDown(db.close);

    final active = await db.getActiveProfile();
    await db.saveSessionWithTelemetry(
      session: RehearsalSession(
        id: 'me_test_run_1',
        profileId: active.id,
        startTimestamp: 1700000100000,
        actualDurationSeconds: 90,
        totalWords: 210,
        averageWpm: 140.0,
        pauseCount: 3,
        paceConsistencyScore: 90.0,
      ),
      telemetryPoints: const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(db),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            final themeMode = ref.watch(themeModeProvider);
            return MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: themeMode,
              home: const MainShell(),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Me'));
    await tester.pumpAndSettle();

    expect(find.byType(MeScreen), findsOneWidget);
    expect(find.text('J'), findsOneWidget);
    expect(find.text('Joshua Ambos'), findsNWidgets(2));
    expect(find.text('Local Speaker Profile'), findsOneWidget);
    expect(find.text('Local'), findsOneWidget);
    expect(find.text('Saved Profiles'), findsOneWidget);
    expect(find.text('Completed Runs'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));

    // Moved settings are no longer on MeScreen.
    expect(find.text('Dark Stage HUD Mode'), findsNothing);
    expect(find.text('Microphone Calibration'), findsNothing);
    expect(find.text('Local Offline Storage'), findsNothing);

    await tester.tap(find.byKey(MeScreen.signInPlaceholderButtonKey));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Cloud backup is not configured. Run with --dart-define-from-file=.env.',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(MeScreen.editNameTileKey));
    await tester.tap(find.byKey(MeScreen.editNameTileKey));
    await tester.pumpAndSettle();
    expect(find.text('Edit Display Name'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Josh');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Josh'), findsNWidgets(2));

    // Open Settings from MeScreen and toggle Dark Stage HUD Mode.
    await tester.tap(find.byKey(MeScreen.settingsButtonKey));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Dark Stage HUD Mode'), findsOneWidget);
    expect(find.text('Privacy & Legal Statement'), findsOneWidget);
    expect(find.text('Open-Source Licenses'), findsOneWidget);
    expect(find.text('1.0.0'), findsOneWidget);
    expect(find.text('Microphone Calibration'), findsNothing);
    expect(find.text('Local Offline Storage'), findsNothing);

    // Tapping Dark Stage HUD Mode while Free opens the Pro paywall; activating
    // Pro preview unlocks and enables Dark Stage HUD Mode while Settings stays Light.
    await tester.tap(find.byKey(SettingsScreen.darkStageHudSwitchKey));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Dark Stage HUD'), findsOneWidget);

    await tester.tap(find.byKey(PaywallSheet.activateProButtonKey));
    await tester.pumpAndSettle();
    expect(AppPrefsCache.isPro, isTrue);
    expect(AppPrefsCache.darkStageHudMode, isTrue);

    // App theme remains Light while Dark Stage HUD Mode is ON.
    final settingsScaffold =
        tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(settingsScaffold.backgroundColor, AppColors.lightLevel0);
  });

  testWidgets('HudScreen uses pure-black OLED dark mode when Dark Stage HUD Mode is enabled',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    AppPrefsCache.isPro = true;
    AppPrefsCache.darkStageHudMode = true;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const HudScreen(autoTick: false),
        ),
      ),
    );
    await tester.pump();

    final hudScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(hudScaffold.backgroundColor, AppColors.darkLevel0);
  });
}
