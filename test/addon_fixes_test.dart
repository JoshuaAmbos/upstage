import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/features/home/presentation/home_screen.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/me/presentation/me_screen.dart';
import 'package:cce106_upstage/features/profiles/domain/speech_profile.dart';
import 'package:cce106_upstage/features/profiles/presentation/profiles_screen.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:cce106_upstage/features/profiles/presentation/widgets/profile_editor_sheet.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/sessions/domain/telemetry_point.dart';
import 'package:cce106_upstage/features/sessions/presentation/providers/session_providers.dart';
import 'package:cce106_upstage/features/sessions/presentation/widgets/session_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

Future<void> _pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(() {
    AppPrefsCache.resetForTesting();
    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Josh',
      AppPrefsKeys.onboardingCompleted: true,
      AppPrefsKeys.showTranscriptInSessions: true,
    });
  });

  testWidgets('Stat cards navigate to appropriate screens and details',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await _openTestDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShell(),
        ),
      ),
    );
    await _pumpTransition(tester);

    // Without sessions, tapping Avg WPM on Home navigates to Profiles tab.
    await tester.tap(find.byKey(HomeScreen.avgWpmCardKey));
    await _pumpTransition(tester);
    expect(find.byType(ProfilesScreen), findsOneWidget);

    // Go to Me tab and test Saved Profiles & Completed Runs stat cards.
    await tester.tap(find.text('Me'));
    await _pumpTransition(tester);
    expect(find.byType(MeScreen), findsOneWidget);

    await tester.tap(find.byKey(MeScreen.savedProfilesCardKey));
    await _pumpTransition(tester);
    expect(find.byType(ProfilesScreen), findsOneWidget);

    await tester.tap(find.text('Me'));
    await _pumpTransition(tester);
    await tester.tap(find.byKey(MeScreen.completedRunsCardKey));
    await _pumpTransition(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Seed a recorded session via SessionRepository and verify Home stat cards open runs & detail sheets.
    final active = await db.getActiveProfile();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    await container.read(sessionRepositoryProvider).saveSession(
          session: RehearsalSession(
            id: 'stat_card_run_1',
            profileId: active.id,
            startTimestamp: 1700000100000,
            actualDurationSeconds: 75,
            totalWords: 175,
            averageWpm: 140.0,
            pauseCount: 2,
            paceConsistencyScore: 88.0,
            transcript: 'Testing stat navigation.',
          ),
          telemetryPoints: const [
            TelemetryPoint(secondOffset: 1, instantWpm: 140.0),
          ],
        );
    await _pumpTransition(tester);

    // Avg WPM card opens the all-runs sheet.
    await tester.tap(find.byKey(HomeScreen.avgWpmCardKey));
    await _pumpTransition(tester);
    expect(find.text('1 run recorded'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await _pumpTransition(tester);

    // Pace Consistency % card opens the latest session detail sheet.
    await tester.tap(find.byKey(HomeScreen.paceConsistencyCardKey));
    await _pumpTransition(tester);
    expect(find.byType(SessionDetailSheet), findsOneWidget);
    expect(find.text('PACING TIMELINE'), findsOneWidget);
  });

  testWidgets(
      'SessionDetailSheet shows reflection clickability signifier and copies transcript',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        copiedText = args['text'] as String?;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final db = await _openTestDb();
    addTearDown(db.close);
    AppPrefsCache.showTranscriptInSessions = true;

    final profile = SpeechProfile.defaultCapstone();
    final session = RehearsalSession(
      id: 'detail_ui_run_1',
      profileId: profile.id,
      startTimestamp: 1700000100000,
      actualDurationSeconds: 60,
      totalWords: 140,
      averageWpm: 140.0,
      pauseCount: 1,
      paceConsistencyScore: 92.0,
      transcript: 'Hello judges, thank you for your time today.',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SessionDetailSheet(
              session: session,
              profile: profile,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Reflection signifier shows 'Tap to add' and switches to 'Editing' when tapped.
    expect(find.text('Tap to add'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(SessionDetailSheet.reflectionEditChipKey),
    );
    await tester.tap(find.byKey(SessionDetailSheet.reflectionEditChipKey));
    await tester.pump();
    expect(find.text('Editing'), findsOneWidget);

    // Transcript upper-right copy button copies text and confirms visually.
    await tester.ensureVisible(
      find.byKey(SessionDetailSheet.copyTranscriptButtonKey),
    );
    await tester.tap(find.byKey(SessionDetailSheet.copyTranscriptButtonKey));
    await tester.pump();

    expect(copiedText, 'Hello judges, thank you for your time today.');
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('Transcript copied to clipboard.'), findsOneWidget);
  });

  testWidgets(
      'ProfileEditorSheet renders full-width 3-zone pacing validation without clipping on compact width',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = await _openTestDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: ProfileEditorSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(ProfileEditorSheet.titleFieldKey),
      'Compact Test',
    );
    await tester.enterText(find.byKey(ProfileEditorSheet.minWpmFieldKey), '160');
    await tester.enterText(find.byKey(ProfileEditorSheet.maxWpmFieldKey), '145');
    await tester.enterText(find.byKey(ProfileEditorSheet.rushFieldKey), '140');

    await tester.ensureVisible(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Fix pace bounds'), findsOneWidget);
    expect(find.text('Must be > Min'), findsOneWidget);
    expect(find.text('Must be > Max'), findsOneWidget);
  });
}
