import 'dart:math' as math;
import 'dart:typed_data';
import '../../profiles/domain/speech_profile.dart';
import '../../sessions/domain/telemetry_point.dart';

class PcmVoiceMetrics {
  final double overallRms;
  final double peakFrameRms;
  final bool hasSpeech;
  final double firstVoicedFraction;
  final double lastVoicedFraction;

  const PcmVoiceMetrics({
    required this.overallRms,
    required this.peakFrameRms,
    required this.hasSpeech,
    required this.firstVoicedFraction,
    required this.lastVoicedFraction,
  });
}

class VoicePauseEvaluation {
  final bool isIntentionalPause;
  final bool didIncrementPause;

  const VoicePauseEvaluation({
    required this.isIntentionalPause,
    required this.didIncrementPause,
  });
}

class ComputedSessionStats {
  final double averageWpm;
  final double paceConsistencyScore;

  const ComputedSessionStats({
    required this.averageWpm,
    required this.paceConsistencyScore,
  });
}

class TelemetryCalculator {
  static const int sampleRateHz = 16000;
  static const int bytesPerSample = 2;
  static const Duration slidingWindowDuration = Duration(milliseconds: 7000);
  static const Duration chunkDuration = Duration(milliseconds: 2200);
  static const double minAdaptiveWindowSeconds = 2.5;
  static const double maxAdaptiveWindowSeconds = 7.0;
  static const double emaAlpha = 0.25;
  static const double speechRmsThreshold = 0.012;
  static const int minIntentionalPauseMs = 2000;
  static const int maxIntentionalPauseMs = 3500;

  static final RegExp _hallucinationTagPattern = RegExp(r'\[.*?\]|\(.*?\)');
  static final RegExp _musicSymbolPattern = RegExp(r'[♪♫]+');
  static final RegExp _whitespaceSplitPattern = RegExp(r'\s+');
  static final RegExp _wordCharPattern = RegExp(r'[A-Za-z0-9]');

  static const Set<String> _lowEnergyHallucinations = {
    'you',
    'thank you',
    'thanks for watching',
    'bye',
    'subtitles by the amara org community',
  };

  static double computePcm16Rms(Uint8List pcmBytes) {
    final int sampleCount = pcmBytes.length ~/ bytesPerSample;
    if (sampleCount <= 0) return 0.0;

    final byteData = ByteData.sublistView(pcmBytes);
    double sumSquares = 0.0;
    for (int i = 0; i < sampleCount; i++) {
      final int sample = byteData.getInt16(i * bytesPerSample, Endian.little);
      final double normalized = sample / 32768.0;
      sumSquares += normalized * normalized;
    }
    return math.sqrt(sumSquares / sampleCount);
  }

  static PcmVoiceMetrics analyzeChunkVoiceActivity(
    Uint8List pcmBytes, {
    double threshold = speechRmsThreshold,
  }) {
    final int totalSamples = pcmBytes.length ~/ bytesPerSample;
    if (totalSamples <= 0) {
      return const PcmVoiceMetrics(
        overallRms: 0.0,
        peakFrameRms: 0.0,
        hasSpeech: false,
        firstVoicedFraction: 0.0,
        lastVoicedFraction: 1.0,
      );
    }

    const int frameSamples = 1600;
    final int frameCount = math.max(1, (totalSamples / frameSamples).ceil());
    final byteData = ByteData.sublistView(pcmBytes);

    double totalSumSquares = 0.0;
    double peakFrameRms = 0.0;
    int? firstVoicedFrame;
    int? lastVoicedFrame;

    for (int f = 0; f < frameCount; f++) {
      final int startSample = f * frameSamples;
      final int endSample = math.min(totalSamples, startSample + frameSamples);
      final int count = endSample - startSample;
      if (count <= 0) continue;

      double frameSumSquares = 0.0;
      for (int i = startSample; i < endSample; i++) {
        final int sample = byteData.getInt16(i * bytesPerSample, Endian.little);
        final double normalized = sample / 32768.0;
        frameSumSquares += normalized * normalized;
      }
      totalSumSquares += frameSumSquares;

      final double frameRms = math.sqrt(frameSumSquares / count);
      if (frameRms > peakFrameRms) {
        peakFrameRms = frameRms;
      }
      if (frameRms >= threshold) {
        firstVoicedFrame ??= f;
        lastVoicedFrame = f;
      }
    }

    final double overallRms = math.sqrt(totalSumSquares / totalSamples);
    final bool hasSpeech =
        firstVoicedFrame != null || overallRms >= threshold;

    final double startFraction =
        firstVoicedFrame != null ? (firstVoicedFrame / frameCount) : 0.0;
    final double endFraction = lastVoicedFrame != null
        ? ((lastVoicedFrame + 1) / frameCount).clamp(startFraction + 0.05, 1.0)
        : 1.0;

    return PcmVoiceMetrics(
      overallRms: overallRms,
      peakFrameRms: peakFrameRms,
      hasSpeech: hasSpeech,
      firstVoicedFraction: startFraction.clamp(0.0, 0.95),
      lastVoicedFraction: endFraction.clamp(0.05, 1.0),
    );
  }

  static Uint8List wrapPcm16AsWav(
    Uint8List pcmBytes, {
    int sampleRate = sampleRateHz,
    int numChannels = 1,
    int bitsPerSample = 16,
  }) {
    final int dataLength = pcmBytes.length;
    final int byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    final int blockAlign = numChannels * (bitsPerSample ~/ 8);

    final header = ByteData(44);
    const riff = [0x52, 0x49, 0x46, 0x46];
    const wave = [0x57, 0x41, 0x56, 0x45];
    const fmt = [0x66, 0x6D, 0x74, 0x20];
    const data = [0x64, 0x61, 0x74, 0x61];

    for (var i = 0; i < 4; i++) {
      header.setUint8(i, riff[i]);
      header.setUint8(8 + i, wave[i]);
      header.setUint8(12 + i, fmt[i]);
      header.setUint8(36 + i, data[i]);
    }

    header.setUint32(4, 36 + dataLength, Endian.little);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, numChannels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    header.setUint32(40, dataLength, Endian.little);

    final wav = Uint8List(44 + dataLength);
    wav.setRange(0, 44, header.buffer.asUint8List());
    wav.setRange(44, 44 + dataLength, pcmBytes);
    return wav;
  }

  static String stripHallucinationTags(String rawTranscript) {
    return rawTranscript
        .replaceAll(_hallucinationTagPattern, ' ')
        .replaceAll(_musicSymbolPattern, ' ')
        .replaceAll(_whitespaceSplitPattern, ' ')
        .trim();
  }

  static List<String> extractSpokenWords(
    String rawTranscript, {
    double? chunkPeakRms,
  }) {
    final cleaned = stripHallucinationTags(rawTranscript);
    if (cleaned.isEmpty) return const [];

    final tokens = cleaned
        .split(_whitespaceSplitPattern)
        .where((token) => _wordCharPattern.hasMatch(token))
        .toList();
    if (tokens.isEmpty) return const [];

    if (chunkPeakRms != null && chunkPeakRms < speechRmsThreshold * 1.6) {
      final normalizedPhrase = tokens
          .map((w) => w.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), ''))
          .where((w) => w.isNotEmpty)
          .join(' ');
      if (_lowEnergyHallucinations.contains(normalizedPhrase)) {
        return const [];
      }
    }

    return tokens;
  }

  static String cleanDisplayPhrase(
    String rawTranscript, {
    double? chunkPeakRms,
  }) {
    final words = extractSpokenWords(rawTranscript, chunkPeakRms: chunkPeakRms);
    if (words.isEmpty) return '';
    return words.join(' ');
  }

  static List<DateTime> distributeWordTimestamps({
    required int wordCount,
    required DateTime chunkStart,
    required DateTime chunkEnd,
    double firstVoicedFraction = 0.0,
    double lastVoicedFraction = 1.0,
  }) {
    if (wordCount <= 0) return const [];
    final int chunkMicros =
        math.max(100000, chunkEnd.difference(chunkStart).inMicroseconds);
    final double clampedStart = firstVoicedFraction.clamp(0.0, 0.95);
    final double clampedEnd =
        lastVoicedFraction.clamp(clampedStart + 0.05, 1.0);

    final DateTime voicedStart = chunkStart.add(
      Duration(microseconds: (chunkMicros * clampedStart).round()),
    );
    final int voicedSpanMicros =
        math.max(50000, (chunkMicros * (clampedEnd - clampedStart)).round());

    return List<DateTime>.generate(wordCount, (index) {
      final double progress = (index + 0.5) / wordCount;
      final int offsetMicros = (voicedSpanMicros * progress).round();
      return voicedStart.add(Duration(microseconds: offsetMicros));
    });
  }

  static double computeAdaptiveRawWpm({
    required List<DateTime> wordTimestamps,
    required DateTime now,
    required DateTime? firstSpeechTimestamp,
  }) {
    wordTimestamps.removeWhere(
      (timestamp) => now.difference(timestamp) > slidingWindowDuration,
    );
    if (wordTimestamps.isEmpty || firstSpeechTimestamp == null) {
      return 0.0;
    }

    final double activeSeconds =
        now.difference(firstSpeechTimestamp).inMilliseconds / 1000.0;
    final double effectiveWindow = activeSeconds.clamp(
      minAdaptiveWindowSeconds,
      maxAdaptiveWindowSeconds,
    );
    return (wordTimestamps.length / effectiveWindow) * 60.0;
  }

  static double applyEmaSmoothing({
    required double currentSmoothedWpm,
    required double targetRawWpm,
    double alpha = emaAlpha,
  }) {
    final double next =
        currentSmoothedWpm + alpha * (targetRawWpm - currentSmoothedWpm);
    if (targetRawWpm <= 0.0 && next < 1.0) {
      return 0.0;
    }
    return next;
  }

  static VoicePauseEvaluation evaluateVoicePause({
    required DateTime now,
    required DateTime? lastVoiceActivityTime,
    required bool hasDetectedSpeech,
    required bool pauseAlreadyCountedForSilence,
  }) {
    if (!hasDetectedSpeech || lastVoiceActivityTime == null) {
      return const VoicePauseEvaluation(
        isIntentionalPause: false,
        didIncrementPause: false,
      );
    }

    final int silenceDeltaMs =
        now.difference(lastVoiceActivityTime).inMilliseconds;
    final bool inPauseWindow = silenceDeltaMs >= minIntentionalPauseMs &&
        silenceDeltaMs <= maxIntentionalPauseMs;

    return VoicePauseEvaluation(
      isIntentionalPause: inPauseWindow,
      didIncrementPause: inPauseWindow && !pauseAlreadyCountedForSilence,
    );
  }

  static double? computeLiveConsistency({
    required List<TelemetryPoint> points,
    required SpeechProfile profile,
  }) {
    final activePoints = points.where((p) => p.instantWpm > 0.0).toList();
    if (activePoints.isEmpty) return null;
    final inZoneCount = activePoints
        .where(
          (p) =>
              p.instantWpm >= profile.minWpm && p.instantWpm <= profile.maxWpm,
        )
        .length;
    return (inZoneCount / activePoints.length) * 100.0;
  }

  static ComputedSessionStats computeSessionStats({
    required List<TelemetryPoint> points,
    required SpeechProfile profile,
    required int totalWords,
    required int elapsedSeconds,
    required double fallbackWpm,
  }) {
    final consistency =
        computeLiveConsistency(points: points, profile: profile) ?? 0.0;

    final activePoints = points.where((p) => p.instantWpm > 0.0).toList();
    double averageWpm = 0.0;
    if (elapsedSeconds > 0 && totalWords > 0) {
      averageWpm = (totalWords / elapsedSeconds) * 60.0;
    } else if (activePoints.isNotEmpty) {
      final sum =
          activePoints.fold<double>(0.0, (acc, item) => acc + item.instantWpm);
      averageWpm = sum / activePoints.length;
    } else {
      averageWpm = fallbackWpm;
    }

    return ComputedSessionStats(
      averageWpm: averageWpm,
      paceConsistencyScore: consistency,
    );
  }
}
