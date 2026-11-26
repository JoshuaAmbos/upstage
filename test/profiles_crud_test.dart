import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/profiles/presentation/profiles_screen.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:cce106_upstage/features/profiles/presentation/widgets/profile_editor_sheet.dart';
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
      'Updating a profile preserves recorded sessions while deleting cascades and guards last profile',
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

    final initial = await container.read(activeProfileProvider.future);
    expect(initial.title, 'Capstone Defense');
    expect(await ActiveProfileIdStore.read(), initial.id);

    // Prevent deleting the sole remaining profile.
    final deletedSole = await container
        .read(activeProfileProvider.notifier)
        .deleteProfile(initial.id);
    expect(deletedSole, isFalse);
    expect((await container.read(profilesListProvider.future)).length, 1);

    // Record a session + telemetry under Capstone Defense.
    await container.read(sessionRepositoryProvider).saveSession(
          session: RehearsalSession(
            id: 'run_preserve_1',
            profileId: initial.id,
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
        .read(activeProfileProvider.notifier)
        .updateProfile(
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
        await container.read(activeProfileSessionsProvider.future);
    expect(survivingSessions.length, 1);
    expect(survivingSessions.first.id, 'run_preserve_1');
    expect((await db.getTelemetryForSession('run_preserve_1')).length, 2);

    // Create a second profile, then delete the active profile -> cascades sessions
    // and promotes the remaining profile to active.
    final second = await container
        .read(activeProfileProvider.notifier)
        .createProfile(
          updated.toTargetProfile(),
          setActive: false,
        );
    expect((await container.read(profilesListProvider.future)).length, 2);

    final deletedFirst = await container
        .read(activeProfileProvider.notifier)
        .deleteProfile(updated.id);
    expect(deletedFirst, isTrue);

    expect(await db.getSessionsForProfile(updated.id), isEmpty);
    expect(await db.getTelemetryForSession('run_preserve_1'), isEmpty);

    final nextActive = await container.read(activeProfileProvider.future);
    expect(nextActive.id, second.id);
    expect(nextActive.isActive, isTrue);
    expect(await ActiveProfileIdStore.read(), second.id);
  });

  testWidgets(
      'ProfilesScreen supports creating, validating, editing, switching, and cascade-deleting profiles',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final rawDb = await _createTestSqliteDb();
    final db = DbHelper.withDatabase(rawDb);
    addTearDown(db.close);

    final seeded = await db.getActiveProfile();
    await db.saveSessionWithTelemetry(
      session: RehearsalSession(
        id: 'seed_run_1',
        profileId: seeded.id,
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

    // Navigate to Profiles tab.
    await tester.tap(find.text('Profiles'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ProfilesScreen), findsOneWidget);
    expect(find.text('Target Cadence'), findsOneWidget);
    expect(find.text('Duration & Rush Limit'), findsOneWidget);
    expect(find.text('Saved Profiles'), findsOneWidget);

    // Open New Speech Profile editor sheet.
    await tester.tap(find.byKey(ProfilesScreen.createProfileButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('New Speech Profile'), findsOneWidget);

    // Validate duplicate title & invalid WPM bounds.
    await tester.enterText(
      find.byKey(ProfileEditorSheet.titleFieldKey),
      'capstone defense',
    );
    await tester.enterText(find.byKey(ProfileEditorSheet.minWpmFieldKey), '150');
    await tester.enterText(find.byKey(ProfileEditorSheet.maxWpmFieldKey), '140');
    await tester.enterText(find.byKey(ProfileEditorSheet.rushFieldKey), '135');
    await tester.ensureVisible(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('A profile with this title already exists.'),
      findsOneWidget,
    );
    expect(find.text('Must be > Min'), findsOneWidget);
    expect(find.text('Must be > Max'), findsOneWidget);

    // Fix fields, toggle Set Target Duration OFF (Open-Ended), and create.
    await tester.enterText(
      find.byKey(ProfileEditorSheet.titleFieldKey),
      'Investor Demo',
    );
    await tester.enterText(find.byKey(ProfileEditorSheet.minWpmFieldKey), '135');
    await tester.enterText(find.byKey(ProfileEditorSheet.maxWpmFieldKey), '160');
    await tester.enterText(find.byKey(ProfileEditorSheet.rushFieldKey), '175');
    await tester.ensureVisible(find.byKey(ProfileEditorSheet.durationToggleKey));
    await tester.tap(find.byKey(ProfileEditorSheet.durationToggleKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Open-Ended / No Limit'), findsOneWidget);

    await tester.ensureVisible(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Investor Demo'), findsWidgets);
    expect(find.text('Open-Ended'), findsOneWidget);
    expect(find.text('135–160 WPM • Open'), findsOneWidget);

    // Edit Capstone Defense via popup menu and verify its session remains intact.
    await tester.ensureVisible(find.byKey(ValueKey('profile_menu_${seeded.id}')));
    await tester.tap(find.byKey(ValueKey('profile_menu_${seeded.id}')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Edit'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Edit Speech Profile'), findsOneWidget);

    await tester.enterText(
      find.byKey(ProfileEditorSheet.titleFieldKey),
      'Capstone Final',
    );
    await tester.ensureVisible(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.tap(find.byKey(ProfileEditorSheet.submitButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Capstone Final'), findsOneWidget);
    expect((await db.getSessionsForProfile(seeded.id)).length, 1);

    // Delete Capstone Final via popup menu and confirm cascade warning.
    await tester.ensureVisible(find.byKey(ValueKey('profile_menu_${seeded.id}')));
    await tester.tap(find.byKey(ValueKey('profile_menu_${seeded.id}')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Delete Profile?'), findsOneWidget);
    expect(
      find.textContaining('1 recorded rehearsal session'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Capstone Final'), findsNothing);
    expect(await db.getSessionsForProfile(seeded.id), isEmpty);

    // Switch back to Home and verify Investor Demo is the active profile.
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Investor Demo'), findsOneWidget);
  });
}
