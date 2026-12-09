import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/features/home/presentation/home_screen.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/me/presentation/me_screen.dart';
import 'package:cce106_upstage/features/presets/domain/speech_preset.dart';
import 'package:cce106_upstage/features/presets/presentation/presets_screen.dart';
import 'package:cce106_upstage/features/presets/presentation/providers/preset_providers.dart';
import 'package:cce106_upstage/features/presets/presentation/widgets/preset_editor_sheet.dart';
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

    // Without sessions, tapping Avg WPM on Home navigates to Presets tab.
    await tester.tap(find.byKey(HomeScreen.avgWpmCardKey));
    await _pumpTransition(tester);
    expect(find.byType(PresetsScreen), findsOneWidget);

    // Go to Me tab and test Saved Presets & Completed Runs stat cards.
    await tester.tap(find.text('Me'));
    await _pumpTransition(tester);
    expect(find.byType(MeScreen), findsOneWidget);

    await tester.tap(find.byKey(MeScreen.savedPresetsCardKey));
    await _pumpTransition(tester);
    expect(find.byType(PresetsScreen), findsOneWidget);

    await tester.tap(find.text('Me'));
    await _pumpTransition(tester);
    await tester.tap(find.byKey(MeScreen.completedRunsCardKey));
    await _pumpTransition(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Seed a recorded session via SessionRepository and verify Home stat cards open runs & detail sheets.
    final active = await db.getActivePreset();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    await container.read(sessionRepositoryProvider).saveSession(
          session: RehearsalSession(
            id: 'stat_card_run_1',
            presetId: active.id,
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
      'SessionDetailSheet auto-saves reflection notes and copies transcript without extra badges',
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

    final preset = SpeechPreset.defaultCapstone();
    final session = RehearsalSession(
      id: 'detail_ui_run_1',
      presetId: preset.id,
      startTimestamp: 1700000100000,
      actualDurationSeconds: 60,
      totalWords: 140,
      averageWpm: 140.0,
      pauseCount: 1,
      paceConsistencyScore: 92.0,
      transcript: 'Hello judges, thank you for your time today.',
    );
    await db.saveSessionWithTelemetry(
      session: session,
      telemetryPoints: const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dbHelperProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SessionDetailSheet(
              session: session,
              preset: preset,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Defaults to Analysis tab with metrics, timeline, and coaching takeaways.
    expect(find.byKey(SessionDetailSheet.analysisTabKey), findsOneWidget);
    expect(find.byKey(SessionDetailSheet.notesTranscriptTabKey), findsOneWidget);
    expect(find.text('PACING TIMELINE'), findsOneWidget);
    expect(find.text('REFLECTION NOTES'), findsNothing);

    // Switch to Notes & Transcript tab.
    await tester.tap(find.byKey(SessionDetailSheet.notesTranscriptTabKey));
    await tester.pump();

    // No 'Tap to add' chip or 'Save Notes' button; notes save automatically.
    expect(find.text('Tap to add'), findsNothing);
    expect(find.text('Save Notes'), findsNothing);
    await tester.enterText(
      find.byKey(SessionDetailSheet.reflectionNotesFieldKey),
      'Auto-saved note for judges',
    );
    await tester.pump(const Duration(milliseconds: 550));
    await tester.pumpAndSettle();

    final savedRuns = await db.getSessionsForPreset(preset.id);
    expect(savedRuns.first.reflectionNotes, 'Auto-saved note for judges');

    // Transcript starts hidden and reveals on tap, then copy button copies text.
    expect(find.text('Transcript hidden • Tap to show'), findsOneWidget);
    expect(find.byKey(SessionDetailSheet.copyTranscriptButtonKey), findsNothing);
    await tester.ensureVisible(
      find.byKey(SessionDetailSheet.transcriptToggleKey),
    );
    await tester.tap(find.byKey(SessionDetailSheet.transcriptToggleKey));
    await tester.pump();

    await tester.ensureVisible(
      find.byKey(SessionDetailSheet.copyTranscriptButtonKey),
    );
    await tester.tap(find.byKey(SessionDetailSheet.copyTranscriptButtonKey));
    await tester.pump();

    expect(copiedText, 'Hello judges, thank you for your time today.');
    expect(find.text('Copied'), findsOneWidget);
    expect(find.text('Transcript copied to clipboard.'), findsOneWidget);
  });

  testWidgets(
      'PresetEditorSheet renders full-width 3-zone pacing validation without clipping on compact width',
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
            body: PresetEditorSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(PresetEditorSheet.titleFieldKey),
      'Compact Test',
    );
    await tester.enterText(find.byKey(PresetEditorSheet.minWpmFieldKey), '160');
    await tester.enterText(find.byKey(PresetEditorSheet.maxWpmFieldKey), '145');
    await tester.enterText(find.byKey(PresetEditorSheet.rushFieldKey), '140');

    await tester.ensureVisible(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Fix pace bounds'), findsOneWidget);
    expect(find.text('Must be > Min'), findsOneWidget);
    expect(find.text('Must be > Max'), findsOneWidget);
  });
}
