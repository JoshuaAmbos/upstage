import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/presets/presentation/presets_screen.dart';
import 'package:cce106_upstage/features/presets/presentation/providers/preset_providers.dart';
import 'package:cce106_upstage/features/presets/presentation/widgets/preset_editor_sheet.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/sessions/domain/telemetry_point.dart';
import 'package:cce106_upstage/features/sessions/presentation/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _createTestSqliteDb() async {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: DbHelper.configureDatabase,
      onCreate: DbHelper.createSchema,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPrefsCache.resetForTesting();
  });

  test(
      'Updating a preset preserves recorded sessions while deleting cascades and guards last preset',
      () async {
    final rawDb = await _createTestSqliteDb();
    final db = DbHelper.withDatabase(rawDb);
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [
        dbHelperProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);

    final initial = await container.read(activePresetProvider.future);
    expect(initial.title, 'Capstone Defense');
    expect(await ActivePresetIdStore.read(), initial.id);

    // Prevent deleting the sole remaining preset.
    final deletedSole = await container
        .read(activePresetProvider.notifier)
        .deletePreset(initial.id);
    expect(deletedSole, isFalse);
    expect((await container.read(presetsListProvider.future)).length, 1);

    // Record a session + telemetry under Capstone Defense.
    await container.read(sessionRepositoryProvider).saveSession(
          session: RehearsalSession(
            id: 'run_preserve_1',
            presetId: initial.id,
            startTimestamp: 1700000050000,
            actualDurationSeconds: 120,
            totalWords: 280,
            averageWpm: 140.0,
            pauseCount: 4,
            paceConsistencyScore: 88.0,
          ),
          telemetryPoints: const [
            TelemetryPoint(secondOffset: 1, instantWpm: 138.0),
            TelemetryPoint(secondOffset: 2, instantWpm: 142.0),
          ],
        );

    // Update Capstone Defense title & pacing bounds; sessions MUST survive!
    final updated = await container
        .read(activePresetProvider.notifier)
        .updatePreset(
          initial.copyWith(
            title: 'Thesis Final Defense',
            minWpm: 125,
            maxWpm: 150,
            rushThreshold: 168,
            targetDurationSeconds: 900,
          ),
        );
    expect(updated.id, initial.id);
    expect(updated.title, 'Thesis Final Defense');
    expect(updated.minWpm, 125);
    expect(updated.targetDurationSeconds, 900);
    expect(updated.isActive, isTrue);

    final survivingSessions =
        await container.read(activePresetSessionsProvider.future);
    expect(survivingSessions.length, 1);
    expect(survivingSessions.first.id, 'run_preserve_1');
    expect((await db.getTelemetryForSession('run_preserve_1')).length, 2);

    // Create a second preset, then delete the active preset -> cascades sessions
    // and promotes the remaining preset to active.
    final second = await container
        .read(activePresetProvider.notifier)
        .createPreset(
          updated.toTargetPreset(),
          setActive: false,
        );
    expect((await container.read(presetsListProvider.future)).length, 2);

    final deletedFirst = await container
        .read(activePresetProvider.notifier)
        .deletePreset(updated.id);
    expect(deletedFirst, isTrue);

    expect(await db.getSessionsForPreset(updated.id), isEmpty);
    expect(await db.getTelemetryForSession('run_preserve_1'), isEmpty);

    final nextActive = await container.read(activePresetProvider.future);
    expect(nextActive.id, second.id);
    expect(nextActive.isActive, isTrue);
    expect(await ActivePresetIdStore.read(), second.id);
  });

  testWidgets(
      'PresetsScreen supports creating, validating, editing, switching, and cascade-deleting presets',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final rawDb = await _createTestSqliteDb();
    final db = DbHelper.withDatabase(rawDb);
    addTearDown(db.close);

    final seeded = await db.getActivePreset();
    await db.saveSessionWithTelemetry(
      session: RehearsalSession(
        id: 'seed_run_1',
        presetId: seeded.id,
        startTimestamp: 1700000100000,
        actualDurationSeconds: 45,
        totalWords: 110,
        averageWpm: 146.0,
        pauseCount: 2,
        paceConsistencyScore: 91.0,
      ),
      telemetryPoints: const [
        TelemetryPoint(secondOffset: 1, instantWpm: 146.0),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const MainShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    // Navigate to Presets tab.
    await tester.tap(find.text('Presets'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(PresetsScreen), findsOneWidget);
    expect(find.text('Target Cadence'), findsOneWidget);
    expect(find.text('Duration & Rush Limit'), findsOneWidget);
    expect(find.text('Saved Presets'), findsOneWidget);

    // Open New Speech Preset editor sheet.
    await tester.tap(find.byKey(PresetsScreen.createPresetButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('New Speech Preset'), findsOneWidget);

    // Validate duplicate title & invalid WPM bounds.
    await tester.enterText(
      find.byKey(PresetEditorSheet.titleFieldKey),
      'capstone defense',
    );
    await tester.enterText(find.byKey(PresetEditorSheet.minWpmFieldKey), '150');
    await tester.enterText(find.byKey(PresetEditorSheet.maxWpmFieldKey), '140');
    await tester.enterText(find.byKey(PresetEditorSheet.rushFieldKey), '135');
    await tester.ensureVisible(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('A preset with this title already exists.'),
      findsOneWidget,
    );
    expect(find.text('Must be > Min'), findsOneWidget);
    expect(find.text('Must be > Max'), findsOneWidget);

    // Fix fields, toggle Set Target Duration OFF (Open-Ended), and create.
    await tester.enterText(
      find.byKey(PresetEditorSheet.titleFieldKey),
      'Investor Demo',
    );
    await tester.enterText(find.byKey(PresetEditorSheet.minWpmFieldKey), '135');
    await tester.enterText(find.byKey(PresetEditorSheet.maxWpmFieldKey), '160');
    await tester.enterText(find.byKey(PresetEditorSheet.rushFieldKey), '175');
    await tester.ensureVisible(find.byKey(PresetEditorSheet.durationToggleKey));
    await tester.tap(find.byKey(PresetEditorSheet.durationToggleKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Open-Ended / No Limit'), findsOneWidget);

    await tester.ensureVisible(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Investor Demo'), findsWidgets);
    expect(find.text('Open-Ended'), findsOneWidget);
    expect(find.text('135–160 WPM • Open'), findsOneWidget);

    // Edit Capstone Defense via popup menu and verify its session remains intact.
    await tester.ensureVisible(find.byKey(ValueKey('preset_menu_${seeded.id}')));
    await tester.tap(find.byKey(ValueKey('preset_menu_${seeded.id}')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Edit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Edit Speech Preset'), findsOneWidget);

    await tester.enterText(
      find.byKey(PresetEditorSheet.titleFieldKey),
      'Capstone Final',
    );
    await tester.ensureVisible(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(PresetEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Capstone Final'), findsOneWidget);
    expect((await db.getSessionsForPreset(seeded.id)).length, 1);

    // Delete Capstone Final via popup menu and confirm cascade warning.
    await tester.ensureVisible(find.byKey(ValueKey('preset_menu_${seeded.id}')));
    await tester.tap(find.byKey(ValueKey('preset_menu_${seeded.id}')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Delete Preset?'), findsOneWidget);
    expect(
      find.textContaining('1 recorded rehearsal session'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Capstone Final'), findsNothing);
    expect(await db.getSessionsForPreset(seeded.id), isEmpty);

    // Active preset uses left indicator bar instead of 'ACTIVE' badge and View All opens full sheet.
    final activePreset = await db.getActivePreset();
    expect(find.text('ACTIVE'), findsNothing);
    expect(
      find.byKey(ValueKey('preset_active_indicator_${activePreset.id}')),
      findsOneWidget,
    );
    expect(find.byKey(PresetsScreen.viewAllPresetsButtonKey), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(PresetsScreen.viewAllPresetsButtonKey),
    );
    await tester.tap(find.byKey(PresetsScreen.viewAllPresetsButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('All Presets'), findsOneWidget);
    expect(
      find.byKey(ValueKey('all_presets_preset_active_indicator_${activePreset.id}')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Switch back to Home and verify Investor Demo is the active preset.
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Investor Demo'), findsOneWidget);
  });
}
