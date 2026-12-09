import 'dart:async';
import 'dart:typed_data';
import 'package:cce106_upstage/core/database/db_helper.dart';
import 'package:cce106_upstage/core/providers/app_preferences_provider.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/theme/hud_colors.dart';
import 'package:cce106_upstage/features/home/presentation/home_screen.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/hud/domain/telemetry_calculator.dart';
import 'package:cce106_upstage/features/hud/presentation/controllers/telemetry_engine_controller.dart';
import 'package:cce106_upstage/features/hud/presentation/hud_screen.dart';
import 'package:cce106_upstage/features/hud/presentation/widgets/tachometer_painter.dart';
import 'package:cce106_upstage/features/presets/presentation/providers/preset_providers.dart';
import 'package:cce106_upstage/features/sessions/presentation/widgets/session_detail_sheet.dart';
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

Uint8List _pcmSamples({
  required int sampleAmplitude,
  int sampleCount = 1600,
  bool appendTrailingOddByte = false,
}) {
  final int extra = appendTrailingOddByte ? 1 : 0;
  final bd = ByteData(sampleCount * 2 + extra);
  for (int i = 0; i < sampleCount; i++) {
    bd.setInt16(i * 2, sampleAmplitude, Endian.little);
  }
  return bd.buffer.asUint8List();
}

class _FakeSherpaGateway implements SpeechCaptureGateway {
  final MicrophoneAccessResult accessResult;
  final Completer<void>? recognizerInitCompleter;
  final StreamController<Uint8List> streamController =
      StreamController<Uint8List>.broadcast();
  final StreamController<SherpaDecodeOutcome> outcomeController =
      StreamController<SherpaDecodeOutcome>.broadcast();
  final List<SherpaDecodeOutcome> scriptedOutcomes = <SherpaDecodeOutcome>[];
  int totalSamplesAccepted = 0;
  int? _carryByte;
  double _prevSample = 0.0;
  double? _agcGain;
  bool wasReleased = false;

  _FakeSherpaGateway({
    this.accessResult = MicrophoneAccessResult.granted,
    this.recognizerInitCompleter,
  });

  @override
  Stream<SherpaDecodeOutcome> get decodeOutcomes => outcomeController.stream;

  @override
  Future<MicrophoneAccessResult> requestMicrophoneAccess() async =>
      accessResult;

  @override
  Future<void> initializeStreamingRecognizer() async {
    if (recognizerInitCompleter != null) {
      await recognizerInitCompleter!.future;
    }
  }

  @override
  Future<Stream<Uint8List>> startPcmStream() async => streamController.stream;

  @override
  void feedPcmChunk(Uint8List pcmBytes) {
    final conversion = TelemetryCalculator.convertPcm16ToFloat32(
      pcmBytes,
      carryByte: _carryByte,
      previousSample: _prevSample,
      previousAgcGain: _agcGain,
    );
    _carryByte = conversion.trailingOddByte;
    _prevSample = conversion.trailingSample;
    _agcGain = conversion.appliedGain;
    totalSamplesAccepted += conversion.samples.length;

    if (outcomeController.isClosed || conversion.samples.isEmpty) return;

    SherpaDecodeOutcome next;
    if (scriptedOutcomes.isEmpty) {
      next = SherpaDecodeOutcome(
        partialText: '',
        isEndpoint: false,
        rms: conversion.rms,
      );
    } else if (scriptedOutcomes.length == 1) {
      next = scriptedOutcomes.first;
    } else {
      next = scriptedOutcomes.removeAt(0);
    }

    final committed = next.isEndpoint && next.partialText.isNotEmpty
        ? TelemetryCalculator.normalizeRecognizedSegment(
            next.partialText,
            capitalizeFirstLetter: true,
          )
        : next.committedSegment;

    outcomeController.add(
      SherpaDecodeOutcome(
        partialText: next.partialText,
        committedSegment: committed,
        isEndpoint: next.isEndpoint,
        rms: conversion.rms,
      ),
    );
  }

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> releaseResources() async {
    wasReleased = true;
    if (!streamController.isClosed) {
      await streamController.close();
    }
    if (!outcomeController.isClosed) {
      await outcomeController.close();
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

  testWidgets(
      'HudScreen adapts to Dark/Light Mode, removes simulation UI, and shows transcript box',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final gateway = _FakeSherpaGateway();
    addTearDown(gateway.releaseResources);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechCaptureGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HudScreen(autoTick: false),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Preview'), findsNothing);
    expect(find.byType(Slider), findsNothing);
    expect(find.text('LIVE TRANSCRIPT'), findsOneWidget);
    expect(
      find.text('Start speaking to see live transcript...'),
      findsOneWidget,
    );

    Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.darkLevel0);
    expect(_extractTachometerPainter(tester).trackColor, AppColors.darkLevel2);
    expect(find.text('LISTENING'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechCaptureGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const HudScreen(autoTick: false),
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

  testWidgets(
      'Streaming sherpa_onnx updates word-by-word in RAM, handles endpoints, pauses, and rushing',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final gateway = _FakeSherpaGateway();
    addTearDown(gateway.releaseResources);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechCaptureGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HudScreen(),
        ),
      ),
    );
    await tester.pump();

    gateway.scriptedOutcomes
      ..clear()
      ..add(
        const SherpaDecodeOutcome(
          partialText: 'GOOD MORNING EVERYONE',
          isEndpoint: false,
        ),
      );
    gateway.streamController.add(
      _pcmSamples(sampleAmplitude: 4000, appendTrailingOddByte: true),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(gateway.totalSamplesAccepted, 1600);
    expect(find.text('Good morning everyone'), findsOneWidget);
    expect(find.text('3 words'), findsOneWidget);

    gateway.scriptedOutcomes
      ..clear()
      ..add(
        const SherpaDecodeOutcome(
          partialText: 'GOOD MORNING EVERYONE WELCOME TODAY',
          isEndpoint: true,
        ),
      )
      ..add(
        const SherpaDecodeOutcome(
          partialText: '',
          isEndpoint: false,
        ),
      );
    gateway.streamController.add(
      _pcmSamples(sampleAmplitude: 4000, appendTrailingOddByte: true),
    );
    await tester.pump(const Duration(milliseconds: 250));

    expect(gateway.totalSamplesAccepted, 3201);
    expect(find.text('Good morning everyone welcome today'), findsOneWidget);
    expect(find.text('5 words'), findsOneWidget);
    expect(find.text('TARGET ZONE'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2250));
    expect(find.text('PAUSE +1'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceTargetGreen.withValues(alpha: 0.65),
    );

    gateway.scriptedOutcomes
      ..clear()
      ..add(
        const SherpaDecodeOutcome(
          partialText:
              "WE'RE STREAMING REAL TIME FRAMES DIRECTLY IN MEMORY WITH SUB QUARTER SECOND LATENCY FOR SPEAKERS",
          isEndpoint: false,
        ),
      );
    gateway.streamController.add(_pcmSamples(sampleAmplitude: 5000));
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.text(
        "Good morning everyone welcome today We're streaming real time frames directly in memory with sub quarter second latency for speakers",
      ),
      findsOneWidget,
    );
    expect(find.text('20 words'), findsOneWidget);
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

    final deniedGateway = _FakeSherpaGateway(
      accessResult: MicrophoneAccessResult.denied,
    );
    addTearDown(deniedGateway.releaseResources);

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
    final loadingGateway = _FakeSherpaGateway(
      accessResult: MicrophoneAccessResult.granted,
      recognizerInitCompleter: initCompleter,
    );
    addTearDown(loadingGateway.releaseResources);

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

    expect(find.text('Initializing speech engine...'), findsOneWidget);
    initCompleter.complete();
    await tester.pump();
    expect(find.text('Initializing speech engine...'), findsNothing);
    expect(
      find.text('Start speaking to see live transcript...'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Short session (<10s) prompts Save or Discard, frees ONNX resources, and saves to SQLite',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Josh',
    });
    final dbHelper = await _openTestSqliteDb();
    addTearDown(() => dbHelper.close());

    final gateway = _FakeSherpaGateway();
    addTearDown(gateway.releaseResources);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(dbHelper),
          speechCaptureGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const MainShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('Josh!'), findsOneWidget);
    expect(find.text('Sessions for Capstone Defense'), findsOneWidget);
    expect(find.byKey(const Key('home_sessions_count_pill')), findsOneWidget);
    expect(find.text('0'), findsOneWidget);

    await tester.tap(find.byKey(HomeScreen.startPracticeButtonKey));
    await tester.pumpAndSettle();

    expect(find.byType(HudScreen), findsOneWidget);

    gateway.scriptedOutcomes
      ..clear()
      ..add(
        const SherpaDecodeOutcome(
          partialText: 'WE ARE EXCITED TO PRESENT OUR CAPSTONE DEFENSE TODAY',
          isEndpoint: true,
        ),
      )
      ..add(
        const SherpaDecodeOutcome(
          partialText: '',
          isEndpoint: false,
        ),
      );
    gateway.streamController.add(_pcmSamples(sampleAmplitude: 4200));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('00:04 / 10:00'), findsOneWidget);

    await tester.tap(find.byKey(HudScreen.stopButtonKey));
    await tester.pumpAndSettle();

    expect(gateway.wasReleased, isTrue);
    expect(
      find.text('Session was under 10 seconds. Save or discard run?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Session Reflection'), findsOneWidget);
    await tester.tap(find.text('Save Session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(HudScreen), findsNothing);
    expect(find.text('Avg. Words-per-minute'), findsOneWidget);
    expect(find.text('Pace Consistency %'), findsOneWidget);
    expect(find.text('135 WPM'), findsOneWidget);
    expect(find.text('135'), findsOneWidget);
    expect(find.text('WPM'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets(
      'HomeScreen switches active preset and scopes stats, sessions, and Settings',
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Sessions for Capstone Defense'), findsOneWidget);
    expect(find.byKey(const Key('home_sessions_count_pill')), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(
      find.text(
        'No sessions recorded yet — tap the microphone button to start a practice run.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(HomeScreen.switchPresetButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Switch Speech Preset'), findsOneWidget);

    await tester.tap(find.text('5-Minute Pitch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Sessions for 5-Minute Pitch'), findsOneWidget);

    await tester.tap(find.byKey(HomeScreen.settingsButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('HudScreen scrolls cleanly without overflow on compact heights',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final gateway = _FakeSherpaGateway();
    addTearDown(gateway.releaseResources);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechCaptureGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const HudScreen(autoTick: false),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Session'), findsOneWidget);
    expect(find.text('LIVE TRANSCRIPT'), findsOneWidget);
  });

  testWidgets(
      'SessionDetailSheet edits reflectionNotes after session ends and toggles hidden transcript on tap',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    AppPrefsCache.resetForTesting();
    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Josh',
    });
    final dbHelper = await _openTestSqliteDb();
    addTearDown(() => dbHelper.close());

    final gateway = _FakeSherpaGateway();
    addTearDown(gateway.releaseResources);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbHelperProvider.overrideWithValue(dbHelper),
          speechCaptureGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShell(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    // Record and save a session with a transcript and initial reflection note.
    await tester.tap(find.byKey(HomeScreen.startPracticeButtonKey));
    await tester.pumpAndSettle();

    gateway.scriptedOutcomes
      ..clear()
      ..add(
        const SherpaDecodeOutcome(
          partialText: 'WE ARE EXCITED TO PRESENT OUR CAPSTONE DEFENSE TODAY',
          isEndpoint: true,
        ),
      );
    gateway.streamController.add(_pcmSamples(sampleAmplitude: 4200));
    await tester.pump(const Duration(seconds: 4));

    await tester.tap(find.byKey(HudScreen.stopButtonKey));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextFormField),
      'Initial reflection note',
    );
    await tester.tap(find.text('Save Session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    // Open session detail sheet: Analysis opens first, then switch to Notes & Transcript.
    await tester.tap(find.text('135'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('PACING TIMELINE'), findsOneWidget);
    expect(find.text('COACHING TAKEAWAYS'), findsOneWidget);
    await tester.tap(find.byKey(SessionDetailSheet.notesTranscriptTabKey));
    await tester.pump();

    expect(find.text('REFLECTION NOTES'), findsOneWidget);
    expect(find.text('Initial reflection note'), findsOneWidget);
    expect(find.text('TRANSCRIPT'), findsOneWidget);
    expect(find.text('Transcript hidden • Tap to show'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);

    // Edit reflectionNotes after session ends.
    await tester.enterText(
      find.byType(TextFormField),
      'Updated reflection note',
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Save Notes'));
    await tester.tap(find.text('Save Notes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Tap to reveal transcript, verify text, then tap to hide again.
    await tester.ensureVisible(
      find.byKey(SessionDetailSheet.transcriptToggleKey),
    );
    await tester.tap(find.byKey(SessionDetailSheet.transcriptToggleKey));
    await tester.pump();

    final transcriptWidget = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    expect(
      transcriptWidget.data,
      'We are excited to present our capstone defense today',
    );

    await tester.ensureVisible(
      find.byKey(SessionDetailSheet.transcriptToggleKey),
    );
    await tester.tap(find.byKey(SessionDetailSheet.transcriptToggleKey));
    await tester.pump();
    expect(find.text('Transcript hidden • Tap to show'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Show Session Transcript setting is no longer in Settings.
    await tester.tap(find.byKey(HomeScreen.settingsButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Show Session Transcript'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Re-open session detail sheet: updated notes persisted and transcript starts hidden again.
    await tester.tap(find.text('135'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('PACING TIMELINE'), findsOneWidget);
    await tester.tap(find.byKey(SessionDetailSheet.notesTranscriptTabKey));
    await tester.pump();

    expect(find.text('Updated reflection note'), findsOneWidget);
    expect(find.text('Transcript hidden • Tap to show'), findsOneWidget);
  });
}
