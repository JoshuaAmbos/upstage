import 'dart:async';
import 'dart:collection';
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
  final bool autoTick;

  const HudSessionSeed({
    this.profile,
    this.autoTick = true,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HudSessionSeed &&
            other.profile == profile &&
            other.autoTick == autoTick);
  }

  @override
  int get hashCode => Object.hash(profile, autoTick);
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
  final double rawWpm;
  final double smoothedWpm;
  final double voiceRmsLevel;
  final int elapsedSeconds;
  final int totalWords;
  final int pauseCount;
  final bool isIntentionalPause;
  final double? paceConsistencyScore;
  final List<TelemetryPoint> telemetryPoints;
  final String liveTranscript;
  final String recentTranscript;
  final bool pulseAltPhase;

  const TelemetryEngineState({
    required this.profile,
    this.isInitializingModel = false,
    this.isRecording = false,
    this.permissionDenied = false,
    this.statusBannerText,
    this.rawWpm = 0.0,
    this.smoothedWpm = 0.0,
    this.voiceRmsLevel = 0.0,
    this.elapsedSeconds = 0,
    this.totalWords = 0,
    this.pauseCount = 0,
    this.isIntentionalPause = false,
    this.paceConsistencyScore,
    this.telemetryPoints = const [],
    this.liveTranscript = '',
    this.recentTranscript = '',
    this.pulseAltPhase = false,
  });

  double get currentWpm => smoothedWpm;

  int get displayWpm => smoothedWpm.round();

  double get peakWpm {
    double peak = smoothedWpm;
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
    double? rawWpm,
    double? smoothedWpm,
    double? voiceRmsLevel,
    int? elapsedSeconds,
    int? totalWords,
    int? pauseCount,
    bool? isIntentionalPause,
    double? paceConsistencyScore,
    List<TelemetryPoint>? telemetryPoints,
    String? liveTranscript,
    String? recentTranscript,
    bool? pulseAltPhase,
  }) {
    return TelemetryEngineState(
      profile: profile ?? this.profile,
      isInitializingModel: isInitializingModel ?? this.isInitializingModel,
      isRecording: isRecording ?? this.isRecording,
      permissionDenied: permissionDenied ?? this.permissionDenied,
      statusBannerText: clearStatusBanner
          ? null
          : (statusBannerText ?? this.statusBannerText),
      rawWpm: rawWpm ?? this.rawWpm,
      smoothedWpm: smoothedWpm ?? this.smoothedWpm,
      voiceRmsLevel: voiceRmsLevel ?? this.voiceRmsLevel,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      totalWords: totalWords ?? this.totalWords,
      pauseCount: pauseCount ?? this.pauseCount,
      isIntentionalPause: isIntentionalPause ?? this.isIntentionalPause,
      paceConsistencyScore: paceConsistencyScore ?? this.paceConsistencyScore,
      telemetryPoints: telemetryPoints ?? this.telemetryPoints,
      liveTranscript: liveTranscript ?? this.liveTranscript,
      recentTranscript: recentTranscript ?? this.recentTranscript,
      pulseAltPhase: pulseAltPhase ?? this.pulseAltPhase,
    );
  }
}

class _CapturedPcmChunk {
  final Uint8List pcmBytes;
  final DateTime chunkStart;
  final DateTime chunkEnd;
  final PcmVoiceMetrics voiceMetrics;

  const _CapturedPcmChunk({
    required this.pcmBytes,
    required this.chunkStart,
    required this.chunkEnd,
    required this.voiceMetrics,
  });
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
  final Queue<_CapturedPcmChunk> _pendingChunks = Queue<_CapturedPcmChunk>();
  final List<DateTime> _wordTimestamps = <DateTime>[];
  final List<TelemetryPoint> _recordedPoints = <TelemetryPoint>[];
  final StringBuffer _transcriptBuffer = StringBuffer();

  StreamSubscription<Uint8List>? _audioStreamSub;
  SpeechCaptureGateway? _gateway;
  Timer? _chunkTimer;
  Timer? _smoothingTimer;
  Timer? _secondTimer;

  DateTime? _currentChunkStartedAt;
  DateTime? _firstSpeechTimestamp;
  DateTime? _lastVoiceActivityTime;
  DateTime? _sessionStartedAt;
  DateTime _clockAnchor = DateTime.now();
  int _virtualElapsedMs = 0;
  int _nextChunkSlot = 0;
  bool _hasDetectedSpeech = false;
  bool _pauseCountedForSilence = false;
  bool _isDrainingQueue = false;
  bool _disposed = false;
  bool _sessionActive = false;

  DateTime _now() {
    final wall = DateTime.now();
    final virtualTime =
        _clockAnchor.add(Duration(milliseconds: _virtualElapsedMs));
    return wall.isAfter(virtualTime) ? wall : virtualTime;
  }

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

    _resetSessionBuffers();
    _clockAnchor = DateTime.now();
    _virtualElapsedMs = 0;
    _sessionStartedAt = _clockAnchor;
    _sessionActive = true;

    _enableWakelock();
    Future.microtask(() => _bootAudioPipeline(seed));

    return TelemetryEngineState(
      profile: resolvedProfile,
    );
  }

  void _resetSessionBuffers() {
    _cancelTimersAndStream();
    _pcmBuffer.clear();
    _pendingChunks.clear();
    _wordTimestamps.clear();
    _recordedPoints.clear();
    _transcriptBuffer.clear();
    _currentChunkStartedAt = null;
    _firstSpeechTimestamp = null;
    _lastVoiceActivityTime = null;
    _nextChunkSlot = 0;
    _hasDetectedSpeech = false;
    _pauseCountedForSilence = false;
    _isDrainingQueue = false;
  }

  Future<void> _bootAudioPipeline(HudSessionSeed seed) async {
    if (_disposed || !_sessionActive) return;

    final gateway = ref.read(speechCaptureGatewayProvider);
    final access = await gateway.requestMicrophoneAccess();
    if (_disposed || !_sessionActive) return;

    if (access == MicrophoneAccessResult.denied) {
      state = state.copyWith(
        permissionDenied: true,
        isInitializingModel: false,
        isRecording: false,
        clearStatusBanner: true,
      );
      return;
    }

    if (access == MicrophoneAccessResult.unavailableInEnvironment) {
      state = state.copyWith(
        permissionDenied: false,
        isInitializingModel: false,
        isRecording: false,
        statusBannerText:
            'Offline Whisper speech capture requires a native mobile or desktop build.',
      );
      if (seed.autoTick) {
        _startSecondTicker();
      }
      return;
    }

    state = state.copyWith(
      permissionDenied: false,
      isInitializingModel: true,
      statusBannerText: 'Preparing speech model...',
    );

    try {
      await gateway.prepareWhisperModel();
      if (_disposed || !_sessionActive) return;

      final stream = await gateway.startPcmStream();
      if (_disposed || !_sessionActive) return;

      _currentChunkStartedAt = _now();
      _audioStreamSub = stream.listen(_onPcmFrame);

      state = state.copyWith(
        isInitializingModel: false,
        isRecording: true,
        clearStatusBanner: true,
      );

      if (seed.autoTick) {
        _startSmoothingAndPauseTicker();
        _startSecondTicker();
        _startChunkSlicer();
      }
    } catch (_) {
      if (_disposed || !_sessionActive) return;
      state = state.copyWith(
        isInitializingModel: false,
        isRecording: false,
        statusBannerText: 'Unable to start microphone stream.',
      );
    }
  }

  void _onPcmFrame(Uint8List frame) {
    if (_disposed || !_sessionActive || frame.isEmpty) return;

    final now = _now();
    _currentChunkStartedAt ??= now;
    _pcmBuffer.add(frame);

    final double frameRms = TelemetryCalculator.computePcm16Rms(frame);
    if (frameRms >= TelemetryCalculator.speechRmsThreshold) {
      _lastVoiceActivityTime = now;
      _firstSpeechTimestamp ??= now;
      _hasDetectedSpeech = true;
      _pauseCountedForSilence = false;

      if (state.isIntentionalPause) {
        state = state.copyWith(
          isIntentionalPause: false,
          voiceRmsLevel: frameRms,
        );
        return;
      }
    }

    if ((frameRms - state.voiceRmsLevel).abs() >= 0.015) {
      state = state.copyWith(voiceRmsLevel: frameRms);
    }
  }

  void _startChunkSlicer() {
    _chunkTimer?.cancel();
    _chunkTimer = Timer.periodic(TelemetryCalculator.chunkDuration, (_) {
      _sliceAndQueueCurrentChunk();
    });
  }

  void _sliceAndQueueCurrentChunk() {
    if (_disposed || !_sessionActive) return;
    if (_pcmBuffer.length == 0) {
      _currentChunkStartedAt = _now();
      return;
    }

    final DateTime now = _now();
    final DateTime chunkStart =
        _currentChunkStartedAt ?? now.subtract(TelemetryCalculator.chunkDuration);
    final Uint8List drainedPcm = _pcmBuffer.takeBytes();
    _currentChunkStartedAt = now;

    final PcmVoiceMetrics voiceMetrics =
        TelemetryCalculator.analyzeChunkVoiceActivity(drainedPcm);
    if (!voiceMetrics.hasSpeech) {
      return;
    }

    if (_pendingChunks.length >= 3) {
      _pendingChunks.removeFirst();
    }
    _pendingChunks.addLast(
      _CapturedPcmChunk(
        pcmBytes: drainedPcm,
        chunkStart: chunkStart,
        chunkEnd: now,
        voiceMetrics: voiceMetrics,
      ),
    );

    _drainTranscriptionQueue();
  }

  Future<void> _drainTranscriptionQueue() async {
    if (_isDrainingQueue || _disposed || !_sessionActive) return;
    _isDrainingQueue = true;

    try {
      while (_pendingChunks.isNotEmpty && !_disposed && _sessionActive) {
        final chunk = _pendingChunks.removeFirst();
        final int slot = _nextChunkSlot;
        _nextChunkSlot = (_nextChunkSlot + 1) % 2;

        final gateway = ref.read(speechCaptureGatewayProvider);
        final wavBytes = TelemetryCalculator.wrapPcm16AsWav(chunk.pcmBytes);
        final wavPath = await gateway.writeWavChunk(wavBytes, slotIndex: slot);
        if (_disposed || !_sessionActive) break;

        final rawTranscript = await gateway.transcribeWavFile(wavPath);
        if (_disposed || !_sessionActive || rawTranscript == null) continue;

        final words = TelemetryCalculator.extractSpokenWords(
          rawTranscript,
          chunkPeakRms: chunk.voiceMetrics.peakFrameRms,
        );
        if (words.isEmpty) continue;

        final phrase = words.join(' ');
        if (_transcriptBuffer.isNotEmpty) {
          _transcriptBuffer.write(' ');
        }
        _transcriptBuffer.write(phrase);
        final fullTranscript = _transcriptBuffer.toString();

        _firstSpeechTimestamp ??= chunk.chunkStart;
        final timestamps = TelemetryCalculator.distributeWordTimestamps(
          wordCount: words.length,
          chunkStart: chunk.chunkStart,
          chunkEnd: chunk.chunkEnd,
          firstVoicedFraction: chunk.voiceMetrics.firstVoicedFraction,
          lastVoicedFraction: chunk.voiceMetrics.lastVoicedFraction,
        );
        _wordTimestamps.addAll(timestamps);

        state = state.copyWith(
          totalWords: state.totalWords + words.length,
          liveTranscript: fullTranscript,
          recentTranscript: phrase,
        );
      }
    } catch (_) {
    } finally {
      _isDrainingQueue = false;
    }
  }

  void _startSmoothingAndPauseTicker() {
    _smoothingTimer?.cancel();
    _smoothingTimer =
        Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_disposed || !_sessionActive) return;

      _virtualElapsedMs += 200;
      final now = _now();
      final double rawWpm = TelemetryCalculator.computeAdaptiveRawWpm(
        wordTimestamps: _wordTimestamps,
        now: now,
        firstSpeechTimestamp: _firstSpeechTimestamp,
      );
      final double nextSmoothed = TelemetryCalculator.applyEmaSmoothing(
        currentSmoothedWpm: state.smoothedWpm,
        targetRawWpm: rawWpm,
      );

      final pauseEval = TelemetryCalculator.evaluateVoicePause(
        now: now,
        lastVoiceActivityTime: _lastVoiceActivityTime,
        hasDetectedSpeech: _hasDetectedSpeech,
        pauseAlreadyCountedForSilence: _pauseCountedForSilence,
      );

      int nextPauseCount = state.pauseCount;
      if (pauseEval.didIncrementPause) {
        _pauseCountedForSilence = true;
        nextPauseCount += 1;
      }

      final bool wpmChanged =
          (nextSmoothed - state.smoothedWpm).abs() >= 0.05 ||
              (rawWpm - state.rawWpm).abs() >= 0.05;
      final bool pauseStateChanged =
          pauseEval.isIntentionalPause != state.isIntentionalPause;
      final bool pauseCountChanged = nextPauseCount != state.pauseCount;

      if (wpmChanged || pauseStateChanged || pauseCountChanged) {
        state = state.copyWith(
          rawWpm: rawWpm,
          smoothedWpm: nextSmoothed,
          isIntentionalPause: pauseEval.isIntentionalPause,
          pauseCount: nextPauseCount,
        );
      }
    });
  }

  void _startSecondTicker() {
    _secondTimer?.cancel();
    _secondTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || !_sessionActive) return;

      final nextElapsed = state.elapsedSeconds + 1;
      final recordedWpm = state.isIntentionalPause ? 0.0 : state.smoothedWpm;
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

  Future<void> retryMicrophonePermission() async {
    final seed = ref.read(hudSessionSeedProvider);
    _sessionActive = true;
    await _bootAudioPipeline(seed);
  }

  Future<void> openMicrophoneSettings() async {
    await ref.read(speechCaptureGatewayProvider).openSystemSettings();
  }

  Future<void> haltCapture() async {
    if (_sessionActive && _pcmBuffer.length > 0) {
      _sliceAndQueueCurrentChunk();
    }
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
      fallbackWpm: state.smoothedWpm,
    );

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final startMs = _sessionStartedAt?.millisecondsSinceEpoch ??
        (nowMs - (state.elapsedSeconds * 1000));

    final session = RehearsalSession(
      id: 'session_${nowMs}_${profile.id.hashCode.abs()}',
      profileId: profile.id,
      startTimestamp: startMs,
      actualDurationSeconds: state.elapsedSeconds,
      totalWords: state.totalWords,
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
    _smoothingTimer?.cancel();
    _smoothingTimer = null;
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
