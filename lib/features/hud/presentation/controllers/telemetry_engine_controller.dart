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
  final double currentWpm;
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
    this.currentWpm = 0.0,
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

  double get smoothedWpm => currentWpm;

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
      currentWpm: currentWpm ?? this.currentWpm,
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

class _CapturedPcmSlice {
  final Uint8List pcmBytes;
  final DateTime chunkStartTime;
  final DateTime chunkEndTime;
  final PcmVoiceMetrics voiceMetrics;

  const _CapturedPcmSlice({
    required this.pcmBytes,
    required this.chunkStartTime,
    required this.chunkEndTime,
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
  final Queue<_CapturedPcmSlice> _pendingChunks = Queue<_CapturedPcmSlice>();
  final List<DateTime> _wordTimestamps = <DateTime>[];
  final List<TelemetryPoint> _recordedPoints = <TelemetryPoint>[];

  StreamSubscription<Uint8List>? _audioStreamSub;
  SpeechCaptureGateway? _gateway;
  Timer? _chunkTimer;
  Timer? _wpmTicker;
  Timer? _secondTimer;

  DateTime? _currentSliceStartedAt;
  DateTime? _firstSpeechTimestamp;
  DateTime? _lastVoiceActivityTime;
  DateTime? _sessionStartedAt;
  DateTime _clockAnchor = DateTime.now();

  int _virtualElapsedMs = 0;
  int? _carryOddByte;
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
    _currentSliceStartedAt = null;
    _firstSpeechTimestamp = null;
    _lastVoiceActivityTime = null;
    _carryOddByte = null;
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

      _currentSliceStartedAt = _now();
      _audioStreamSub = stream.listen(_onPcmData);

      state = state.copyWith(
        isInitializingModel: false,
        isRecording: true,
        clearStatusBanner: true,
      );

      if (seed.autoTick) {
        _startChunkTimer();
        _startWpmAndPauseTicker();
        _startSecondTicker();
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

  void _onPcmData(Uint8List rawBytes) {
    if (_disposed || !_sessionActive || rawBytes.isEmpty) return;

    final now = _now();
    _currentSliceStartedAt ??= now;

    if (_carryOddByte != null) {
      _pcmBuffer.addByte(_carryOddByte!);
      _carryOddByte = null;
    }
    _pcmBuffer.add(rawBytes);

    final int alignedLen = rawBytes.length & ~1;
    if (alignedLen >= 2) {
      final double rms = TelemetryCalculator.computePcm16Rms(
        Uint8List.sublistView(rawBytes, 0, alignedLen),
      );
      if (rms >= TelemetryCalculator.speechRmsThreshold) {
        _lastVoiceActivityTime = now;
        _firstSpeechTimestamp ??= now;
        _hasDetectedSpeech = true;
        _pauseCountedForSilence = false;

        if (state.isIntentionalPause) {
          state = state.copyWith(
            isIntentionalPause: false,
            voiceRmsLevel: rms,
          );
          return;
        }
      }

      if ((rms - state.voiceRmsLevel).abs() >= 0.015) {
        state = state.copyWith(voiceRmsLevel: rms);
      }
    }
  }

  Uint8List _drainAlignedPcmBytes() {
    if (_pcmBuffer.length == 0) return Uint8List(0);
    final Uint8List raw = _pcmBuffer.takeBytes();
    final int alignedLength = raw.length & ~1;
    if (raw.length > alignedLength) {
      _carryOddByte = raw[raw.length - 1];
    }
    if (alignedLength == 0) return Uint8List(0);
    if (alignedLength == raw.length) return raw;
    return Uint8List.fromList(raw.sublist(0, alignedLength));
  }

  void _startChunkTimer() {
    _chunkTimer?.cancel();
    _chunkTimer = Timer.periodic(TelemetryCalculator.chunkDuration, (_) {
      _sliceCurrentBuffer();
    });
  }

  void _sliceCurrentBuffer() {
    if (_disposed || !_sessionActive) return;

    final now = _now();
    final Uint8List alignedPcm = _drainAlignedPcmBytes();
    final DateTime chunkStart =
        _currentSliceStartedAt ?? now.subtract(TelemetryCalculator.chunkDuration);
    _currentSliceStartedAt = now;

    if (alignedPcm.isEmpty) return;

    final PcmVoiceMetrics voiceMetrics =
        TelemetryCalculator.analyzeChunkVoiceActivity(alignedPcm);
    if (!voiceMetrics.hasSpeech) return;

    if (_pendingChunks.length >= 3) {
      _pendingChunks.removeFirst();
    }
    _pendingChunks.addLast(
      _CapturedPcmSlice(
        pcmBytes: alignedPcm,
        chunkStartTime: chunkStart,
        chunkEndTime: now,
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

        final cleaned = TelemetryCalculator.cleanChunkTranscript(
          rawTranscript: rawTranscript,
          trailingSilenceMs: chunk.voiceMetrics.trailingSilenceMs,
          chunkPeakRms: chunk.voiceMetrics.peakFrameRms,
        );
        if (cleaned.spokenWordCount <= 0 || cleaned.text.isEmpty) continue;

        final updatedTranscript = TelemetryCalculator.appendChunkToTranscript(
          existingTranscript: state.liveTranscript,
          newChunkText: cleaned.text,
        );

        _firstSpeechTimestamp ??= chunk.chunkStartTime;
        final timestamps = TelemetryCalculator.distributeWordTimestamps(
          wordCount: cleaned.spokenWordCount,
          chunkStartTime: chunk.chunkStartTime,
          chunkEndTime: chunk.chunkEndTime,
          trailingSilenceMs: chunk.voiceMetrics.trailingSilenceMs,
        );
        _wordTimestamps.addAll(timestamps);
        _wordTimestamps.sort();

        final now = _now();
        final immediateWpm = TelemetryCalculator.computeWindowedWpm(
          wordTimestamps: _wordTimestamps,
          now: now,
          firstSpeechTimestamp: _firstSpeechTimestamp,
        );

        state = state.copyWith(
          currentWpm: immediateWpm,
          totalWords: state.totalWords + cleaned.spokenWordCount,
          liveTranscript: updatedTranscript,
          recentTranscript: cleaned.text,
        );
      }
    } catch (_) {
    } finally {
      _isDrainingQueue = false;
    }
  }

  void _startWpmAndPauseTicker() {
    _wpmTicker?.cancel();
    _wpmTicker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_disposed || !_sessionActive) return;

      _virtualElapsedMs += 250;
      final now = _now();

      final double nextWpm = TelemetryCalculator.computeWindowedWpm(
        wordTimestamps: _wordTimestamps,
        now: now,
        firstSpeechTimestamp: _firstSpeechTimestamp,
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

      final bool wpmChanged = (nextWpm - state.currentWpm).abs() >= 0.05;
      final bool pauseStateChanged =
          pauseEval.isIntentionalPause != state.isIntentionalPause;
      final bool pauseCountChanged = nextPauseCount != state.pauseCount;

      if (wpmChanged || pauseStateChanged || pauseCountChanged) {
        state = state.copyWith(
          currentWpm: nextWpm,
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

  Future<void> retryMicrophonePermission() async {
    final seed = ref.read(hudSessionSeedProvider);
    _sessionActive = true;
    await _bootAudioPipeline(seed);
  }

  Future<void> openMicrophoneSettings() async {
    await ref.read(speechCaptureGatewayProvider).openSystemSettings();
  }

  Future<void> haltCapture() async {
    if (_sessionActive && _pcmBuffer.length >= 2) {
      _sliceCurrentBuffer();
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
      fallbackWpm: state.currentWpm,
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
    _wpmTicker?.cancel();
    _wpmTicker = null;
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
