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

Uint8List _pcm100MsFrames({
  required int sampleAmplitude,
  required int frameCount,
  bool appendTrailingOddByte = false,
}) {
  final int totalSamples = 1600 * frameCount;
  final int extra = appendTrailingOddByte ? 1 : 0;
  final bd = ByteData(totalSamples * 2 + extra);
  for (int i = 0; i < totalSamples; i++) {
    bd.setInt16(i * 2, sampleAmplitude, Endian.little);
  }
  return bd.buffer.asUint8List();
}

class _FakeSpeechGateway implements SpeechCaptureGateway {
  final MicrophoneAccessResult accessResult;
  final Completer<void>? modelInitCompleter;
  final StreamController<Uint8List> streamController =
      StreamController<Uint8List>.broadcast();
  final List<int> writtenSlots = <int>[];
  final List<int> writtenWavLengths = <int>[];
  final List<String> queuedTranscripts = <String>[];
  int transcribeCallCount = 0;

  _FakeSpeechGateway({
    this.accessResult = MicrophoneAccessResult.granted,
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
  Future<String> writeWavChunk(
    Uint8List wavBytes, {
    required int slotIndex,
  }) async {
    writtenSlots.add(slotIndex);
    writtenWavLengths.add(wavBytes.length);
    return slotIndex % 2 == 0 ? '/tmp/chunk_a.wav' : '/tmp/chunk_b.wav';
  }

  @override
  Future<String?> transcribeWavFile(String wavPath) async {
    transcribeCallCount += 1;
    if (queuedTranscripts.isEmpty) return '';
    return queuedTranscripts.removeAt(0);
  }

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

  testWidgets(
      'HudScreen adapts to Dark/Light Mode, removes simulation UI, and shows transcript box',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final gateway = _FakeSpeechGateway();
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
      '2.5s PCM slicer enforces 2-byte alignment, updates 7s WPM window, and decays naturally on silence',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final gateway = _FakeSpeechGateway();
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

    gateway.streamController.add(
      _pcm100MsFrames(sampleAmplitude: 10, frameCount: 10),
    );
    await tester.pump(const Duration(milliseconds: 2500));
    expect(gateway.transcribeCallCount, 0);

    gateway.queuedTranscripts.add(
      "[BLANK_AUDIO] We're thrilled to share today.",
    );
    gateway.streamController.add(
      _pcm100MsFrames(
        sampleAmplitude: 4200,
        frameCount: 12,
        appendTrailingOddByte: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 1250));
    gateway.streamController.add(
      _pcm100MsFrames(
        sampleAmplitude: 4200,
        frameCount: 13,
      ),
    );
    await tester.pump(const Duration(milliseconds: 1250));
    await tester.pump();

    expect(gateway.transcribeCallCount, 1);
    expect(gateway.writtenSlots, [0]);
    expect((gateway.writtenWavLengths.first - 44).isEven, isTrue);
    expect(find.text("We're thrilled to share today"), findsOneWidget);
    expect(find.text('6 words'), findsOneWidget);
    expect(find.text('TARGET ZONE'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('PAUSE +1'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceTargetGreen.withValues(alpha: 0.65),
    );

    gateway.queuedTranscripts.add(
      "And don't forget we're building fast real time speech feedback for speakers everywhere right now for everyone on stage.",
    );
    gateway.streamController.add(
      _pcm100MsFrames(
        sampleAmplitude: 5000,
        frameCount: 12,
        appendTrailingOddByte: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 1250));
    gateway.streamController.add(
      _pcm100MsFrames(
        sampleAmplitude: 5000,
        frameCount: 13,
      ),
    );
    await tester.pump(const Duration(milliseconds: 1250));
    await tester.pump();

    expect(gateway.writtenSlots, [0, 1]);
    expect((gateway.writtenWavLengths.last - 44).isEven, isTrue);
    expect(find.text('SLOW DOWN'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceRushRed.withValues(alpha: 0.75),
    );

    await tester.pump(const Duration(seconds: 8));
    expect(find.text('SPEED UP'), findsOneWidget);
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
    final loadingGateway = _FakeSpeechGateway(
      accessResult: MicrophoneAccessResult.granted,
      modelInitCompleter: initCompleter,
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

    expect(find.text('Preparing speech model...'), findsOneWidget);
    initCompleter.complete();
    await tester.pump();
    expect(find.text('Preparing speech model...'), findsNothing);
  });

  testWidgets(
      'Short session (<10s) prompts Save or Discard and saves live words & WPM to SQLite',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({
      AppPrefsKeys.speakerName: 'Josh',
    });
    final dbHelper = await _openTestSqliteDb();
    addTearDown(() => dbHelper.close());

    final gateway = _FakeSpeechGateway();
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
    await tester.pumpAndSettle();

    expect(find.text('Good day, Josh!'), findsOneWidget);
    expect(find.text('0 Runs'), findsOneWidget);

    await tester.tap(find.text('Start Practice Session'));
    await tester.pumpAndSettle();

    expect(find.byType(HudScreen), findsOneWidget);
    expect(find.text('Profiles'), findsNothing);

    gateway.queuedTranscripts.add(
      "We're excited to present our capstone defense today.",
    );
    gateway.streamController.add(
      _pcm100MsFrames(sampleAmplitude: 4200, frameCount: 25),
    );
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
    expect(find.text('135 WPM'), findsWidgets);
  });

  testWidgets(
      'HomeScreen switches active profile and scopes stats, sessions, and Settings',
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

    final gateway = _FakeSpeechGateway();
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
}
