import 'dart:math' as math;
import 'dart:typed_data';
import '../../profiles/domain/speech_profile.dart';
import '../../sessions/domain/telemetry_point.dart';

class PcmFloatConversion {
  final Float32List samples;
  final double rms;
  final int? trailingOddByte;
  final double trailingSample;
  final double appliedGain;
  final int peakAmplitude;

  const PcmFloatConversion({
    required this.samples,
    required this.rms,
    this.trailingOddByte,
    this.trailingSample = 0.0,
    this.appliedGain = 1.0,
    this.peakAmplitude = 0,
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
  static const double minAdaptiveWindowSeconds = 2.0;
  static const double maxAdaptiveWindowSeconds = 7.0;

  static const int minIntentionalPauseMs = 2000;
  static const int maxIntentionalPauseMs = 3500;

  static const int agcNoiseFloorPeak = 350;
  static const int agcQuietCeilingPeak = 18000;
  static const double maxAgcGain = 4.5;
  static const double preEmphasisCoeff = 0.95;

  static final RegExp _whitespacePattern = RegExp(r'\s+');
  static final RegExp _wordTokenPattern = RegExp(r"[a-zA-Z0-9']+");
  static final RegExp _alphanumericCharPattern = RegExp(r'[a-zA-Z0-9]');
  static final RegExp _lettersPattern = RegExp(r'[A-Za-z]');
  static final RegExp _standaloneIPattern =
      RegExp(r"\bi('(m|ve|ll|d))?\b", caseSensitive: false);

  static PcmFloatConversion convertPcm16ToFloat32(
    Uint8List rawBytes, {
    int? carryByte,
    double previousSample = 0.0,
    double? previousAgcGain,
  }) {
    Uint8List workingBytes = rawBytes;
    if (carryByte != null) {
      workingBytes = Uint8List(rawBytes.length + 1);
      workingBytes[0] = carryByte;
      workingBytes.setRange(1, workingBytes.length, rawBytes);
    }

    final int evenLength = workingBytes.length & ~1;
    final int? nextCarry = workingBytes.length > evenLength
        ? workingBytes[workingBytes.length - 1]
        : null;

    final int sampleCount = evenLength ~/ bytesPerSample;
    if (sampleCount <= 0) {
      return PcmFloatConversion(
        samples: Float32List(0),
        rms: 0.0,
        trailingOddByte: nextCarry,
        trailingSample: previousSample,
        appliedGain: previousAgcGain ?? 1.0,
        peakAmplitude: 0,
      );
    }

    final byteData = ByteData.sublistView(workingBytes, 0, evenLength);
    int peak = 0;
    for (int i = 0; i < sampleCount; i++) {
      final int sample = byteData.getInt16(i * bytesPerSample, Endian.little);
      final int absSample = sample.abs();
      if (absSample > peak) {
        peak = absSample;
      }
    }

    double targetGain = 1.0;
    if (peak > agcNoiseFloorPeak && peak < agcQuietCeilingPeak) {
      targetGain = (agcQuietCeilingPeak / peak).clamp(1.0, maxAgcGain);
    }

    final double startGain = previousAgcGain ?? targetGain;
    final double endGain = previousAgcGain == null
        ? targetGain
        : (startGain + 0.35 * (targetGain - startGain)).clamp(1.0, maxAgcGain);

    final floatSamples = Float32List(sampleCount);
    double sumSquares = 0.0;
    double prevX = previousSample;
    final double gainStep =
        sampleCount > 1 ? (endGain - startGain) / (sampleCount - 1) : 0.0;

    for (int i = 0; i < sampleCount; i++) {
      final int sample = byteData.getInt16(i * bytesPerSample, Endian.little);
      final double frameGain = startGain + (gainStep * i);
      final double x = ((sample / 32768.0) * frameGain).clamp(-1.0, 1.0);
      final double y = (x - preEmphasisCoeff * prevX).clamp(-1.0, 1.0);
      prevX = x;
      floatSamples[i] = y;
      sumSquares += x * x;
    }

    return PcmFloatConversion(
      samples: floatSamples,
      rms: math.sqrt(sumSquares / sampleCount),
      trailingOddByte: nextCarry,
      trailingSample: prevX,
      appliedGain: endGain,
      peakAmplitude: peak,
    );
  }

  static String _normalizeApostrophes(String input) {
    return input.replaceAll('’', "'").replaceAll('‘', "'");
  }

  static int countSpokenWords(String text) {
    final normalizedText =
        _normalizeApostrophes(text).replaceAll(_whitespacePattern, ' ').trim();
    if (normalizedText.isEmpty) return 0;

    int count = 0;
    for (final match in _wordTokenPattern.allMatches(normalizedText)) {
      if (_alphanumericCharPattern.hasMatch(match.group(0)!)) {
        count += 1;
      }
    }
    return count;
  }

  static String normalizeRecognizedSegment(
    String rawText, {
    bool capitalizeFirstLetter = true,
  }) {
    String cleaned =
        _normalizeApostrophes(rawText).replaceAll(_whitespacePattern, ' ').trim();
    if (cleaned.isEmpty) return '';

    final letterMatches = _lettersPattern.allMatches(cleaned).length;
    final bool isAllCaps =
        letterMatches >= 2 && cleaned == cleaned.toUpperCase();

    if (isAllCaps) {
      cleaned = cleaned.toLowerCase();
      cleaned = cleaned.replaceAllMapped(_standaloneIPattern, (match) {
        final full = match.group(0)!;
        return 'I${full.substring(1)}';
      });
    }

    final firstLetter = _lettersPattern.firstMatch(cleaned);
    if (firstLetter != null) {
      final idx = firstLetter.start;
      final replacement = capitalizeFirstLetter
          ? cleaned[idx].toUpperCase()
          : (isAllCaps ? cleaned[idx] : cleaned[idx].toLowerCase());
      final isPronounI = cleaned.startsWith('I ', idx) ||
          cleaned.startsWith("I'", idx) ||
          idx == cleaned.length - 1 && cleaned[idx].toUpperCase() == 'I';
      cleaned = cleaned.substring(0, idx) +
          (isPronounI ? 'I' : replacement) +
          cleaned.substring(idx + 1);
    }

    return cleaned;
  }

  static String combineLiveTranscript({
    required String committedTranscript,
    required String partialText,
  }) {
    final trimmedCommitted =
        committedTranscript.replaceAll(_whitespacePattern, ' ').trim();
    final trimmedPartial =
        partialText.replaceAll(_whitespacePattern, ' ').trim();

    if (trimmedPartial.isEmpty) {
      return trimmedCommitted;
    }

    final formattedPartial = normalizeRecognizedSegment(
      trimmedPartial,
      capitalizeFirstLetter: true,
    );

    if (trimmedCommitted.isEmpty) {
      return formattedPartial;
    }
    return '$trimmedCommitted $formattedPartial'
        .replaceAll(_whitespacePattern, ' ')
        .trim();
  }

  static double computeWindowedWpm({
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

    final double activeSpeechSeconds =
        now.difference(firstSpeechTimestamp).inMilliseconds / 1000.0;
    final double effectiveWindow = activeSpeechSeconds.clamp(
      minAdaptiveWindowSeconds,
      maxAdaptiveWindowSeconds,
    );
    return (wordTimestamps.length / effectiveWindow) * 60.0;
  }

  static VoicePauseEvaluation evaluateWordSilencePause({
    required DateTime now,
    required DateTime? lastWordTime,
    required bool pauseAlreadyCountedForSilence,
  }) {
    if (lastWordTime == null) {
      return const VoicePauseEvaluation(
        isIntentionalPause: false,
        didIncrementPause: false,
      );
    }

    final int silenceDeltaMs = now.difference(lastWordTime).inMilliseconds;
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
    final activePoints =
        points.where((p) => p.instantWpm > 0.0 && !p.isPauseEvent).toList();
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
