import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../profiles/domain/speech_profile.dart';
import '../../../profiles/presentation/providers/profile_providers.dart';
import '../../../sessions/domain/rehearsal_session.dart';
import '../../../sessions/domain/telemetry_point.dart';
import '../../../sessions/presentation/providers/session_providers.dart';
import '../../domain/telemetry_calculator.dart';
import 'speech_capture_gateway.dart';

export 'speech_capture_gateway.dart'
    show MicrophoneAccessResult, SpeechCaptureGateway;

final speechCaptureGatewayProvider = Provider<SpeechCaptureGateway>((ref) {
  return createSpeechCaptureGateway();
});

@immutable
class HudSessionSeed {
  final SpeechProfile? profile;
  final int? initialWpm;
  final Duration initialElapsed;
  final int initialPauseCount;
  final int? initialInZonePercent;
  final bool initialIsIntentionalPause;
  final bool autoTick;
  final bool enableLiveAudio;

  const HudSessionSeed({
    this.profile,
    this.initialWpm,
    this.initialElapsed = Duration.zero,
    this.initialPauseCount = 0,
    this.initialInZonePercent,
    this.initialIsIntentionalPause = false,
    this.autoTick = true,
    this.enableLiveAudio = true,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HudSessionSeed &&
            other.profile == profile &&
            other.initialWpm == initialWpm &&
            other.initialElapsed == initialElapsed &&
            other.initialPauseCount == initialPauseCount &&
            other.initialInZonePercent == initialInZonePercent &&
            other.initialIsIntentionalPause == initialIsIntentionalPause &&
            other.autoTick == autoTick &&
            other.enableLiveAudio == enableLiveAudio);
  }

  @override
  int get hashCode => Object.hash(
        profile,
        initialWpm,
        initialElapsed,
        initialPauseCount,
        initialInZonePercent,
        initialIsIntentionalPause,
        autoTick,
        enableLiveAudio,
      );
}

final hudSessionSeedProvider = Provider<HudSessionSeed>((ref) {
  return const HudSessionSeed();
});

@immutable
class TelemetryEngineState {
  final SpeechProfile profile;
  final bool isInitializingModel;
  final bool isRecording;
  final bool permissionDenied;
  final String? statusBannerText;
  final double currentWpm;
  final int elapsedSeconds;
  final int totalWords;
  final int pauseCount;
  final bool isIntentionalPause;
  final double? paceConsistencyScore;
  final List<TelemetryPoint> telemetryPoints;
  final bool pulseAltPhase;
  final bool isSimulationOverride;

  const TelemetryEngineState({
    required this.profile,
    this.isInitializingModel = false,
    this.isRecording = false,
    this.permissionDenied = false,
    this.statusBannerText,
    this.currentWpm = 0.0,
    this.elapsedSeconds = 0,
    this.totalWords = 0,
    this.pauseCount = 0,
    this.isIntentionalPause = false,
    this.paceConsistencyScore,
    this.telemetryPoints = const [],
    this.pulseAltPhase = false,
    this.isSimulationOverride = false,
  });

  int get displayWpm => currentWpm.round();

  double get peakWpm {
    double peak = currentWpm;
    for (final p in telemetryPoints) {
      if (p.instantWpm > peak) peak = p.instantWpm;
    }
    return peak;
  }

  TelemetryEngineState copyWith({
    SpeechProfile? profile,
    bool? isInitializingModel,
    bool? isRecording,
    bool? permissionDenied,
    String? statusBannerText,
    bool clearStatusBanner = false,
    double? currentWpm,
    int? elapsedSeconds,
    int? totalWords,
    int? pauseCount,
    bool? isIntentionalPause,
    double? paceConsistencyScore,
    bool resetConsistency = false,
    List<TelemetryPoint>? telemetryPoints,
    bool? pulseAltPhase,
    bool? isSimulationOverride,
  }) {
    return TelemetryEngineState(
      profile: profile ?? this.profile,
      isInitializingModel: isInitializingModel ?? this.isInitializingModel,
      isRecording: isRecording ?? this.isRecording,
      permissionDenied: permissionDenied ?? this.permissionDenied,
      statusBannerText: clearStatusBanner
          ? null
          : (statusBannerText ?? this.statusBannerText),
      currentWpm: currentWpm ?? this.currentWpm,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      totalWords: totalWords ?? this.totalWords,
      pauseCount: pauseCount ?? this.pauseCount,
      isIntentionalPause: isIntentionalPause ?? this.isIntentionalPause,
      paceConsistencyScore: resetConsistency
          ? null
          : (paceConsistencyScore ?? this.paceConsistencyScore),
      telemetryPoints: telemetryPoints ?? this.telemetryPoints,
      pulseAltPhase: pulseAltPhase ?? this.pulseAltPhase,
      isSimulationOverride: isSimulationOverride ?? this.isSimulationOverride,
    );
  }
}

final telemetryEngineProvider = NotifierProvider<TelemetryEngineController,
    TelemetryEngineState>(
  TelemetryEngineController.new,
  isAutoDispose: true,
  dependencies: [
    hudSessionSeedProvider,
    activeProfileProvider,
    speechCaptureGatewayProvider,
    sessionRepositoryProvider,
  ],
);

class TelemetryEngineController extends Notifier<TelemetryEngineState> {
  final BytesBuilder _pcmBuffer = BytesBuilder(copy: false);
  final List<DateTime> _wordTimestamps = <DateTime>[];
  final List<TelemetryPoint> _recordedPoints = <TelemetryPoint>[];

  StreamSubscription<Uint8List>? _audioStreamSub;
  SpeechCaptureGateway? _gateway;
  Timer? _chunkTimer;
  Timer? _slidingWindowTimer;
  Timer? _secondTimer;

  DateTime? _lastWordTimestamp;
  DateTime? _sessionStartedAt;
  bool _pauseCountedForSilence = false;
  bool _isTranscribingChunk = false;
  bool _disposed = false;
  bool _sessionActive = false;

  @override
  TelemetryEngineState build() {
    _disposed = false;
    _gateway = ref.watch(speechCaptureGatewayProvider);
    ref.onDispose(_disposeInternal);

    final seed = ref.watch(hudSessionSeedProvider);
    final activeProfileAsync = ref.read(activeProfileProvider);
    final resolvedProfile = seed.profile ??
        activeProfileAsync.value ??
        SpeechProfile.defaultCapstone();

    _cancelTimersAndStream();
    _pcmBuffer.clear();
    _wordTimestamps.clear();
    _recordedPoints.clear();
    _lastWordTimestamp = null;
    _pauseCountedForSilence = false;
    _isTranscribingChunk = false;
    _sessionStartedAt = DateTime.now().subtract(seed.initialElapsed);
    _sessionActive = true;

    final int defaultMidpoint =
        (resolvedProfile.minWpm + resolvedProfile.maxWpm) ~/ 2;
    final double startingWpm =
        (seed.initialWpm ?? defaultMidpoint).toDouble();
    final bool hasExplicitOverride =
        seed.initialWpm != null || seed.initialIsIntentionalPause;

    _enableWakelock();
    if (seed.autoTick) {
      _startSecondTicker();
    }
    if (seed.enableLiveAudio) {
      Future.microtask(() => _bootAudioPipeline(seed, hasExplicitOverride));
    }

    return TelemetryEngineState(
      profile: resolvedProfile,
      currentWpm: startingWpm,
      elapsedSeconds: seed.initialElapsed.inSeconds,
      pauseCount: seed.initialPauseCount,
      isIntentionalPause: seed.initialIsIntentionalPause,
      paceConsistencyScore: seed.initialInZonePercent?.toDouble(),
      isSimulationOverride: hasExplicitOverride,
    );
  }

  Future<void> _bootAudioPipeline(
    HudSessionSeed seed,
    bool hasExplicitOverride,
  ) async {
    if (_disposed || !_sessionActive) return;

    final gateway = ref.read(speechCaptureGatewayProvider);
    final access = await gateway.requestMicrophoneAccess();
    if (_disposed || !_sessionActive) return;

    if (access == MicrophoneAccessResult.denied) {
      _secondTimer?.cancel();
      state = state.copyWith(
        currentWpm: hasExplicitOverride ? state.currentWpm : 0.0,
        permissionDenied: true,
        isInitializingModel: false,
        isRecording: false,
        clearStatusBanner: true,
      );
      return;
    }

    if (access == MicrophoneAccessResult.unavailableInEnvironment) {
      state = state.copyWith(isSimulationOverride: true);
      return;
    }

    state = state.copyWith(
      currentWpm: hasExplicitOverride ? state.currentWpm : 0.0,
      permissionDenied: false,
      isInitializingModel: true,
      statusBannerText: 'Preparing speech model...',
    );

    try {
      await gateway.prepareWhisperModel();
      if (_disposed || !_sessionActive) return;

      final stream = await gateway.startPcmStream();
      if (_disposed || !_sessionActive) return;

      _audioStreamSub = stream.listen((Uint8List chunk) {
        if (_sessionActive && chunk.isNotEmpty) {
          _pcmBuffer.add(chunk);
        }
      });

      state = state.copyWith(
        isInitializingModel: false,
        isRecording: true,
        clearStatusBanner: true,
      );

      if (seed.autoTick) {
        _startSlidingWindowTicker();
        _startSecondTicker();
        _startChunkSlicer();
      }
    } catch (_) {
      if (_disposed || !_sessionActive) return;
      state = state.copyWith(
        isInitializingModel: false,
        isRecording: false,
        statusBannerText: 'Live mic unavailable — preview mode active',
      );
    }
  }

  void _startChunkSlicer() {
    _chunkTimer?.cancel();
    _chunkTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _processBufferedAudioChunk();
    });
  }

  Future<void> _processBufferedAudioChunk() async {
    if (_disposed || !_sessionActive || _isTranscribingChunk) return;
    if (_pcmBuffer.length == 0) return;

    _isTranscribingChunk = true;
    final Uint8List rawPcm = _pcmBuffer.takeBytes();

    try {
      final gateway = ref.read(speechCaptureGatewayProvider);
      final wavBytes = TelemetryCalculator.wrapPcm16AsWav(rawPcm);
      final wavPath = await gateway.writeWavChunk(wavBytes);

      final rawTranscript = await gateway.transcribeWavFile(wavPath);
      if (_disposed || !_sessionActive || rawTranscript == null) return;

      final words = TelemetryCalculator.extractSpokenWords(rawTranscript);
      if (words.isNotEmpty) {
        final now = DateTime.now();
        final newTimestamps = TelemetryCalculator.distributeWordTimestamps(
          wordCount: words.length,
          chunkEnd: now,
        );
        _wordTimestamps.addAll(newTimestamps);
        _lastWordTimestamp = newTimestamps.last;
        _pauseCountedForSilence = false;

        state = state.copyWith(
          totalWords: state.totalWords + words.length,
          isSimulationOverride: false,
        );
      }
    } catch (_) {
    } finally {
      _isTranscribingChunk = false;
    }
  }

  void _startSlidingWindowTicker() {
    _slidingWindowTimer?.cancel();
    _slidingWindowTimer =
        Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_disposed || !_sessionActive || state.isSimulationOverride) return;

      final evaluation = TelemetryCalculator.evaluateWindow(
        wordTimestamps: _wordTimestamps,
        now: DateTime.now(),
        lastWordTimestamp: _lastWordTimestamp,
        pauseAlreadyCountedForSilence: _pauseCountedForSilence,
      );

      int nextPauses = state.pauseCount;
      if (evaluation.didIncrementPause) {
        _pauseCountedForSilence = true;
        nextPauses += 1;
      }

      final wpmChanged =
          (evaluation.currentWpm - state.currentWpm).abs() >= 0.25;
      final pauseStateChanged =
          evaluation.isIntentionalPause != state.isIntentionalPause;
      final pauseCountChanged = nextPauses != state.pauseCount;

      if (wpmChanged || pauseStateChanged || pauseCountChanged) {
        state = state.copyWith(
          currentWpm: evaluation.currentWpm,
          isIntentionalPause: evaluation.isIntentionalPause,
          pauseCount: nextPauses,
        );
      }
    });
  }

  void _startSecondTicker() {
    _secondTimer?.cancel();
    _secondTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !_sessionActive) return;

      final nextElapsed = state.elapsedSeconds + 1;
      final recordedWpm = state.isIntentionalPause ? 0.0 : state.currentWpm;
      final point = TelemetryPoint(
        secondOffset: nextElapsed,
        instantWpm: recordedWpm,
        isPauseEvent: state.isIntentionalPause,
      );
      _recordedPoints.add(point);

      final liveConsistency = TelemetryCalculator.computeLiveConsistency(
        points: _recordedPoints,
        profile: state.profile,
      );

      state = state.copyWith(
        elapsedSeconds: nextElapsed,
        paceConsistencyScore: liveConsistency,
        telemetryPoints: List<TelemetryPoint>.unmodifiable(_recordedPoints),
        pulseAltPhase: !state.pulseAltPhase,
      );
    });
  }

  void applySimulatedPace({
    required int wpm,
    bool intentionalPause = false,
  }) {
    final nextPauseCount = (intentionalPause && !state.isIntentionalPause)
        ? state.pauseCount + 1
        : state.pauseCount;

    double? nextConsistency = state.paceConsistencyScore;
    if (!intentionalPause && nextConsistency == null) {
      nextConsistency =
          (wpm >= state.profile.minWpm && wpm <= state.profile.maxWpm)
              ? 88.0
              : 64.0;
    }

    state = state.copyWith(
      currentWpm: wpm.toDouble(),
      isIntentionalPause: intentionalPause,
      pauseCount: nextPauseCount,
      paceConsistencyScore: nextConsistency,
      isSimulationOverride: true,
    );
  }

  Future<void> retryMicrophonePermission() async {
    final seed = ref.read(hudSessionSeedProvider);
    _sessionActive = true;
    await _bootAudioPipeline(seed, false);
  }

  Future<void> openMicrophoneSettings() async {
    await ref.read(speechCaptureGatewayProvider).openSystemSettings();
  }

  Future<void> haltCapture() async {
    _sessionActive = false;
    _cancelTimersAndStream();
    _disableWakelock();
    final gateway = ref.read(speechCaptureGatewayProvider);
    await gateway.stopRecording();
    await gateway.releaseResources();
    if (!_disposed) {
      state = state.copyWith(
        isRecording: false,
        isInitializingModel: false,
      );
    }
  }

  Future<RehearsalSession> persistCompletedSession({
    String? reflectionNotes,
  }) async {
    final profile = state.profile;
    final stats = TelemetryCalculator.computeSessionStats(
      points: _recordedPoints,
      profile: profile,
      totalWords: state.totalWords,
      elapsedSeconds: state.elapsedSeconds,
      fallbackWpm: state.currentWpm,
    );

    final effectiveTotalWords = state.totalWords > 0
        ? state.totalWords
        : math.max(
            0,
            ((stats.averageWpm * state.elapsedSeconds) / 60.0).round(),
          );

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final startMs = _sessionStartedAt?.millisecondsSinceEpoch ??
        (nowMs - (state.elapsedSeconds * 1000));

    final session = RehearsalSession(
      id: 'session_${nowMs}_${profile.id.hashCode.abs()}',
      profileId: profile.id,
      startTimestamp: startMs,
      actualDurationSeconds: state.elapsedSeconds,
      totalWords: effectiveTotalWords,
      averageWpm: stats.averageWpm,
      pauseCount: state.pauseCount,
      paceConsistencyScore: stats.paceConsistencyScore,
      reflectionNotes: reflectionNotes,
    );

    await ref.read(sessionRepositoryProvider).saveSession(
          session: session,
          telemetryPoints: List<TelemetryPoint>.from(_recordedPoints),
        );
    return session;
  }

  void _enableWakelock() {
    try {
      WakelockPlus.enable().catchError((Object _) {});
    } catch (_) {}
  }

  void _disableWakelock() {
    try {
      WakelockPlus.disable().catchError((Object _) {});
    } catch (_) {}
  }

  void _cancelTimersAndStream() {
    _chunkTimer?.cancel();
    _chunkTimer = null;
    _slidingWindowTimer?.cancel();
    _slidingWindowTimer = null;
    _secondTimer?.cancel();
    _secondTimer = null;
    _audioStreamSub?.cancel();
    _audioStreamSub = null;
  }

  void _disposeInternal() {
    _disposed = true;
    _sessionActive = false;
    _cancelTimersAndStream();
    _disableWakelock();
    final gateway = _gateway;
    _gateway = null;
    gateway?.stopRecording();
    gateway?.releaseResources();
  }
}
