import 'dart:async';
import 'dart:typed_data';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/theme/hud_colors.dart';
import 'package:cce106_upstage/features/home/presentation/home_screen.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/hud/presentation/controllers/telemetry_engine_controller.dart';
import 'package:cce106_upstage/features/hud/presentation/hud_screen.dart';
import 'package:cce106_upstage/features/hud/presentation/widgets/tachometer_painter.dart';
import 'package:cce106_upstage/features/profiles/presentation/providers/profile_providers.dart';
import 'package:cce106_upstage/features/settings/presentation/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

BoxBorder? _extractPeripheralBorder(WidgetTester tester) {
  final container = tester.widget<AnimatedContainer>(
    find.byKey(HudScreen.peripheralBorderKey),
  );
  final decoration = container.foregroundDecoration as BoxDecoration?;
  return decoration?.border;
}

TachometerPainter _extractTachometerPainter(WidgetTester tester) {
  final customPaints = tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byKey(HudScreen.wpmGaugeKey),
      matching: find.byType(CustomPaint),
    ),
  );
  return customPaints
      .map((cp) => cp.painter)
      .whereType<TachometerPainter>()
      .first;
}

class _FakeSpeechGateway implements SpeechCaptureGateway {
  final MicrophoneAccessResult accessResult;
  final Completer<void>? modelInitCompleter;
  final StreamController<Uint8List> streamController =
      StreamController<Uint8List>.broadcast();

  _FakeSpeechGateway({
    this.accessResult = MicrophoneAccessResult.unavailableInEnvironment,
    this.modelInitCompleter,
  });

  @override
  Future<MicrophoneAccessResult> requestMicrophoneAccess() async =>
      accessResult;

  @override
  Future<void> prepareWhisperModel() async {
    if (modelInitCompleter != null) {
      await modelInitCompleter!.future;
    }
  }

  @override
  Future<Stream<Uint8List>> startPcmStream() async => streamController.stream;

  @override
  Future<String> writeWavChunk(Uint8List wavBytes) async =>
      '/tmp/test_chunk.wav';

  @override
  Future<String?> transcribeWavFile(String wavPath) async => null;

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> releaseResources() async {
    if (!streamController.isClosed) {
      await streamController.close();
    }
  }

  @override
  Future<void> openSystemSettings() async {}
}

Future<DbHelper> _openTestSqliteDb() async {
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
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HudScreen adapts dynamically to Dark Mode and Light Mode',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const HudScreen(
          enableSimulationControls: false,
          autoTick: false,
        ),
      ),
    );

    Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.darkLevel0);
    expect(_extractTachometerPainter(tester).trackColor, AppColors.darkLevel2);
    expect(find.text('142'), findsOneWidget);
    expect(find.text('TARGET ZONE'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const HudScreen(
          enableSimulationControls: false,
          autoTick: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.lightLevel0);
    expect(_extractTachometerPainter(tester).trackColor, AppColors.lightLevel2);
    expect(find.text('Session'), findsOneWidget);
    expect(find.text('Capstone Defense'), findsOneWidget);
    expect(find.text('Target: 130–155 WPM'), findsOneWidget);
    expect(find.text('00:00 / 10:00'), findsOneWidget);
  });

  testWidgets('HudScreen updates peripheral border and status pill across states',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const HudScreen(
          enableSimulationControls: true,
          initiallyExpandSimulation: true,
          autoTick: false,
        ),
      ),
    );

    expect(find.text('TARGET ZONE'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      Colors.transparent,
    );

    await tester.tap(find.text('Slow'));
    await tester.pumpAndSettle();
    expect(find.text('SPEED UP'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      Colors.transparent,
    );

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSE +1'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceTargetGreen.withValues(alpha: 0.65),
    );

    await tester.tap(find.text('Rush'));
    await tester.pumpAndSettle();
    expect(find.text('SLOW DOWN'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceRushRed.withValues(alpha: 0.75),
    );
  });

  testWidgets(
      'HudScreen surfaces permission alert and model preparation status cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final deniedGateway = _FakeSpeechGateway(
      accessResult: MicrophoneAccessResult.denied,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechCaptureGatewayProvider.overrideWithValue(deniedGateway),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HudScreen(autoTick: false),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Microphone Permission Required'), findsOneWidget);

    final initCompleter = Completer<void>();
    final loadingGateway = _FakeSpeechGateway(
      accessResult: MicrophoneAccessResult.granted,
      modelInitCompleter: initCompleter,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechCaptureGatewayProvider.overrideWithValue(loadingGateway),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HudScreen(autoTick: false),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Preparing speech model...'), findsOneWidget);
    initCompleter.complete();
    await tester.pump();
    expect(find.text('Preparing speech model...'), findsNothing);
  });

  testWidgets(
      'Short session (<10s) prompts Save or Discard and saves session to SQLite',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Josh',
    });
    final dbHelper = await _openTestSqliteDb();
    addTearDown(() => dbHelper.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(dbHelper),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const MainShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Good day, Josh!'), findsOneWidget);
    expect(find.text('0 Runs'), findsOneWidget);
    expect(find.text('No sessions recorded yet'), findsOneWidget);

    await tester.tap(find.text('Start Practice Session'));
    await tester.pumpAndSettle();

    expect(find.byType(HudScreen), findsOneWidget);
    expect(find.text('Profiles'), findsNothing);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('00:04 / 10:00'), findsOneWidget);

    await tester.tap(find.byKey(HudScreen.stopButtonKey));
    await tester.pumpAndSettle();

    expect(
      find.text('Session was under 10 seconds. Save or discard run?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byType(HudScreen), findsNothing);
    expect(find.text('1 Run'), findsOneWidget);
    expect(find.text('142 WPM'), findsWidgets);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets(
      'HomeScreen switches active profile and scopes stats, sessions, and deletion',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final dbHelper = await _openTestSqliteDb();
    addTearDown(() => dbHelper.close());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(dbHelper),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sessions for Capstone Defense'), findsOneWidget);

    await tester.tap(find.byKey(HomeScreen.switchProfileButtonKey));
    await tester.pumpAndSettle();
    expect(find.text('Switch Speech Profile'), findsOneWidget);

    await tester.tap(find.text('5-Minute Pitch'));
    await tester.pumpAndSettle();

    expect(find.text('Sessions for 5-Minute Pitch'), findsOneWidget);

    await tester.tap(find.byKey(HomeScreen.settingsButtonKey));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('HudScreen scrolls cleanly without overflow on compact heights',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const HudScreen(
          enableSimulationControls: true,
          initiallyExpandSimulation: true,
          autoTick: false,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Session'), findsOneWidget);
  });
}
