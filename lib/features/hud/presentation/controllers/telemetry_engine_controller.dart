import 'dart:async';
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
    show MicrophoneAccessResult, SherpaDecodeOutcome, SpeechCaptureGateway;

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
  final List<DateTime> _wordTimestamps = <DateTime>[];
  final List<TelemetryPoint> _recordedPoints = <TelemetryPoint>[];

  StreamSubscription<Uint8List>? _audioStreamSub;
  StreamSubscription<SherpaDecodeOutcome>? _decodeOutcomeSub;
  SpeechCaptureGateway? _gateway;
  Timer? _telemetryTicker;
  Timer? _secondTimer;

  DateTime? _firstSpeechTimestamp;
  DateTime? _lastWordTime;
  DateTime? _sessionStartedAt;
  DateTime _clockAnchor = DateTime.now();

  String _committedTranscript = '';
  String _activePartialText = '';
  int _committedWords = 0;
  int _activePartialWords = 0;
  int _lastWordCount = 0;
  int _virtualElapsedMs = 0;
  bool _pauseCountedForSilence = false;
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

    _resetSessionState();
    _clockAnchor = DateTime.now();
    _virtualElapsedMs = 0;
    _sessionStartedAt = _clockAnchor;
    _sessionActive = true;

    _enableWakelock();
    Future.microtask(() => _bootStreamingPipeline(seed));

    return TelemetryEngineState(
      profile: resolvedProfile,
    );
  }

  void _resetSessionState() {
    _cancelTimersAndStream();
    _wordTimestamps.clear();
    _recordedPoints.clear();
    _committedTranscript = '';
    _activePartialText = '';
    _committedWords = 0;
    _activePartialWords = 0;
    _lastWordCount = 0;
    _firstSpeechTimestamp = null;
    _lastWordTime = null;
    _pauseCountedForSilence = false;
  }

  Future<void> _bootStreamingPipeline(HudSessionSeed seed) async {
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
            'Streaming speech recognition requires a native device build.',
      );
      if (seed.autoTick) {
        _startSecondTicker();
      }
      return;
    }

    state = state.copyWith(
      permissionDenied: false,
      isInitializingModel: true,
      clearStatusBanner: true,
    );

    try {
      await _decodeOutcomeSub?.cancel();
      _decodeOutcomeSub = gateway.decodeOutcomes.listen(_onDecodeOutcome);

      await gateway.initializeStreamingRecognizer();
      if (_disposed || !_sessionActive) return;

      final stream = await gateway.startPcmStream();
      if (_disposed || !_sessionActive) return;

      _audioStreamSub = stream.listen(_onPcmBytes);

      state = state.copyWith(
        isInitializingModel: false,
        isRecording: true,
        clearStatusBanner: true,
      );

      if (seed.autoTick) {
        _startTelemetryTicker();
        _startSecondTicker();
      }
    } catch (_) {
      if (_disposed || !_sessionActive) return;
      state = state.copyWith(
        isInitializingModel: false,
        isRecording: false,
        statusBannerText: 'Unable to initialize streaming speech recognizer.',
      );
    }
  }

  void _onPcmBytes(Uint8List rawBytes) {
    if (_disposed || !_sessionActive || rawBytes.isEmpty) return;
    _gateway?.feedPcmChunk(rawBytes);
  }

  void _onDecodeOutcome(SherpaDecodeOutcome outcome) {
    if (_disposed || !_sessionActive) return;

    final whitespace = RegExp(r'\s+');
    final partialText = outcome.partialText.replaceAll(whitespace, ' ').trim();
    final committedSegment =
        outcome.committedSegment.replaceAll(whitespace, ' ').trim();
    final utteranceText =
        partialText.isNotEmpty ? partialText : committedSegment;

    final now = _now();
    final int currentWordCount =
        TelemetryCalculator.countSpokenWords(utteranceText);
    bool wordsAdded = false;

    if (currentWordCount > _lastWordCount) {
      final int delta = currentWordCount - _lastWordCount;
      _lastWordCount = currentWordCount;
      _firstSpeechTimestamp ??= now;
      _lastWordTime = now;
      _pauseCountedForSilence = false;
      for (int i = 0; i < delta; i++) {
        _wordTimestamps.add(now);
      }
      wordsAdded = true;
    }

    if (utteranceText.isNotEmpty) {
      _activePartialText = utteranceText;
      _activePartialWords = currentWordCount;
    } else if (!outcome.isEndpoint) {
      _activePartialText = '';
      _activePartialWords = 0;
    }

    String nextLiveTranscript;
    String recentDisplay;

    if (outcome.isEndpoint) {
      final segmentToCommit =
          committedSegment.isNotEmpty ? committedSegment : _activePartialText;
      if (segmentToCommit.isNotEmpty) {
        _committedTranscript = TelemetryCalculator.combineLiveTranscript(
          committedTranscript: _committedTranscript,
          partialText: segmentToCommit,
        );
        _committedWords +=
            TelemetryCalculator.countSpokenWords(segmentToCommit);
      }
      nextLiveTranscript = _committedTranscript;
      recentDisplay = segmentToCommit.isNotEmpty
          ? TelemetryCalculator.normalizeRecognizedSegment(
              segmentToCommit,
              capitalizeFirstLetter: true,
            )
          : state.recentTranscript;
      _activePartialText = '';
      _activePartialWords = 0;
      _lastWordCount = 0;
    } else {
      nextLiveTranscript = TelemetryCalculator.combineLiveTranscript(
        committedTranscript: _committedTranscript,
        partialText: _activePartialText,
      );
      recentDisplay = _activePartialText.isNotEmpty
          ? TelemetryCalculator.normalizeRecognizedSegment(
              _activePartialText,
              capitalizeFirstLetter: true,
            )
          : state.recentTranscript;
    }

    final int resolvedTotalWords = _committedWords + _activePartialWords;

    double nextWpm = state.currentWpm;
    bool nextPauseState = state.isIntentionalPause;
    if (wordsAdded) {
      nextWpm = TelemetryCalculator.computeWindowedWpm(
        wordTimestamps: _wordTimestamps,
        now: now,
        firstSpeechTimestamp: _firstSpeechTimestamp,
      );
      nextPauseState = false;
    }

    final bool wordsCountChanged = resolvedTotalWords != state.totalWords;
    final bool transcriptChanged = nextLiveTranscript != state.liveTranscript;
    final bool rmsChanged =
        (outcome.rms - state.voiceRmsLevel).abs() >= 0.015;

    if (wordsAdded || wordsCountChanged || transcriptChanged || rmsChanged) {
      state = state.copyWith(
        currentWpm: nextWpm,
        voiceRmsLevel: outcome.rms,
        totalWords: resolvedTotalWords,
        isIntentionalPause: nextPauseState,
        liveTranscript: nextLiveTranscript,
        recentTranscript: recentDisplay,
      );
    }
  }

  void _startTelemetryTicker() {
    _telemetryTicker?.cancel();
    _telemetryTicker =
        Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_disposed || !_sessionActive) return;

      _virtualElapsedMs += 250;
      final now = _now();

      final double nextWpm = TelemetryCalculator.computeWindowedWpm(
        wordTimestamps: _wordTimestamps,
        now: now,
        firstSpeechTimestamp: _firstSpeechTimestamp,
      );

      final pauseEval = TelemetryCalculator.evaluateWordSilencePause(
        now: now,
        lastWordTime: _lastWordTime,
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
    await _bootStreamingPipeline(seed);
  }

  Future<void> openMicrophoneSettings() async {
    await ref.read(speechCaptureGatewayProvider).openSystemSettings();
  }

  Future<void> haltCapture() async {
    _sessionActive = false;
    _cancelTimersAndStream();
    _disableWakelock();

    if (_activePartialText.isNotEmpty || _activePartialWords > 0) {
      _committedTranscript = TelemetryCalculator.combineLiveTranscript(
        committedTranscript: _committedTranscript,
        partialText: _activePartialText,
      );
      _committedWords += _activePartialWords;
      _activePartialText = '';
      _activePartialWords = 0;
      _lastWordCount = 0;
    }

    final gateway = ref.read(speechCaptureGatewayProvider);
    await gateway.stopRecording();
    await gateway.releaseResources();
    if (!_disposed) {
      state = state.copyWith(
        isRecording: false,
        isInitializingModel: false,
        totalWords: _committedWords,
        liveTranscript: _committedTranscript,
      );
    }
  }

  Future<RehearsalSession> persistCompletedSession({
    String? reflectionNotes,
    String? transcript,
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

    final normalizedNotes = reflectionNotes?.trim();
    final normalizedTranscript = transcript?.trim();

    final session = RehearsalSession(
      id: 'session_${nowMs}_${profile.id.hashCode.abs()}',
      profileId: profile.id,
      startTimestamp: startMs,
      actualDurationSeconds: state.elapsedSeconds,
      totalWords: state.totalWords,
      averageWpm: stats.averageWpm,
      pauseCount: state.pauseCount,
      paceConsistencyScore: stats.paceConsistencyScore,
      reflectionNotes:
          (normalizedNotes == null || normalizedNotes.isEmpty)
              ? null
              : normalizedNotes,
      transcript:
          (normalizedTranscript == null || normalizedTranscript.isEmpty)
              ? null
              : normalizedTranscript,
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
    _telemetryTicker?.cancel();
    _telemetryTicker = null;
    _secondTimer?.cancel();
    _secondTimer = null;
    _audioStreamSub?.cancel();
    _audioStreamSub = null;
    _decodeOutcomeSub?.cancel();
    _decodeOutcomeSub = null;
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
