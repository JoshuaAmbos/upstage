import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/models/target_profile.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/providers/plan_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/widgets/paywall_sheet.dart';
import 'package:cce106_upstage/features/home/presentation/home_screen.dart';
import 'package:cce106_upstage/features/profiles/presentation/profiles_screen.dart';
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
      AppPrefsKeys.speakerName: 'Test Speaker',
      AppPrefsKeys.onboardingCompleted: true,
    });
  });

  test('isProProvider defaults to false, persists updates, and gates effectiveDarkStageHudProvider', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(isProProvider), isFalse);
    expect(container.read(effectiveDarkStageHudProvider), isFalse);

    await container.read(darkStageHudModeProvider.notifier).setEnabled(true);
    expect(container.read(effectiveDarkStageHudProvider), isFalse);

    await container.read(isProProvider.notifier).setPro(true);
    expect(container.read(isProProvider), isTrue);
    expect(AppPrefsCache.isPro, isTrue);
    expect(container.read(effectiveDarkStageHudProvider), isTrue);

    await container.read(isProProvider.notifier).toggle();
    expect(container.read(isProProvider), isFalse);
    expect(container.read(effectiveDarkStageHudProvider), isFalse);
  });

  testWidgets('SettingsScreen toggles between Free and Pro versions cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Upstage Free'), findsOneWidget);
    expect(find.text('Unlock Cloud Backup & Sync'), findsOneWidget);

    await tester.tap(find.byKey(SettingsScreen.proPlanOptionKey));
    await tester.pumpAndSettle();

    expect(AppPrefsCache.isPro, isTrue);
    expect(find.text('Upstage Pro'), findsOneWidget);
    expect(find.text('Unlock Cloud Backup & Sync'), findsNothing);

    await tester.tap(find.byKey(SettingsScreen.freePlanOptionKey));
    await tester.pumpAndSettle();

    expect(AppPrefsCache.isPro, isFalse);
    expect(find.text('Upstage Free'), findsOneWidget);
  });

  testWidgets('ProfilesScreen gates creating a 3rd profile on Free and unlocks via PaywallSheet',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await _openTestDb();
    addTearDown(db.close);

    // Seed a 2nd profile (default Capstone Defense + 5-Minute Pitch = 2/2 Free).
    final container = ProviderContainer(
      overrides: [dbHelperProvider.overrideWithValue(db)],
    );
    await container.read(activeProfileProvider.future);
    await container
        .read(activeProfileProvider.notifier)
        .createProfile(TargetProfile.presets[1], setActive: false);
    container.dispose();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const ProfilesScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('2/2'), findsOneWidget);

    await tester.tap(find.byKey(ProfilesScreen.createProfileButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Unlock Unlimited Profiles'), findsOneWidget);

    await tester.tap(find.byKey(PaywallSheet.activateProButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(AppPrefsCache.isPro, isTrue);
    expect(find.text('New Speech Profile'), findsOneWidget);
  });

  testWidgets('HomeScreen All Runs sheet locks sessions beyond 5 on Free and unlocks on Pro',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await _openTestDb();
    addTearDown(db.close);

    final active = await db.getActiveProfile();
    for (int i = 0; i < 6; i++) {
      await db.saveSessionWithTelemetry(
        session: RehearsalSession(
          id: 'session_limit_$i',
          profileId: active.id,
          startTimestamp: 1700000000000 + (i * 60000),
          actualDurationSeconds: 60,
          totalWords: 140,
          averageWpm: 140.0,
          pauseCount: 2,
          paceConsistencyScore: 90.0,
        ),
        telemetryPoints: const [],
      );
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.byKey(HomeScreen.viewAllRunsButtonKey));
    await tester.tap(find.byKey(HomeScreen.viewAllRunsButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('5 of 6 runs unlocked on Free'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);

    // Tapping the locked 6th session opens the PaywallSheet.
    await tester.ensureVisible(find.byIcon(Icons.lock_outline_rounded));
    await tester.tap(find.byIcon(Icons.lock_outline_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Unlock Full Session History'), findsOneWidget);

    await tester.tap(find.byKey(PaywallSheet.activateProButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(AppPrefsCache.isPro, isTrue);
    expect(find.text('6 runs recorded'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
  });
}
