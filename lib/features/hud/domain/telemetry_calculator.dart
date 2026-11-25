import 'dart:math' as math;
import 'dart:typed_data';
import '../../profiles/domain/speech_profile.dart';
import '../../sessions/domain/telemetry_point.dart';

class PcmVoiceMetrics {
  final double overallRms;
  final double peakFrameRms;
  final bool hasSpeech;
  final int trailingSilenceMs;

  const PcmVoiceMetrics({
    required this.overallRms,
    required this.peakFrameRms,
    required this.hasSpeech,
    required this.trailingSilenceMs,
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

class CleanedChunkTranscript {
  final String text;
  final int spokenWordCount;

  const CleanedChunkTranscript({
    required this.text,
    required this.spokenWordCount,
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
  static const int bytesPer100Ms = 3200;

  static const Duration chunkDuration = Duration(milliseconds: 2500);
  static const Duration slidingWindowDuration = Duration(milliseconds: 7000);
  static const double minAdaptiveWindowSeconds = 2.0;
  static const double maxAdaptiveWindowSeconds = 7.0;
  static const int sentencePauseTriggerMs = 1000;

  static const double speechRmsThreshold = 0.012;
  static const int minIntentionalPauseMs = 2000;
  static const int maxIntentionalPauseMs = 3500;

  static final RegExp _hallucinationTagPattern = RegExp(r'\[.*?\]|\(.*?\)');
  static final RegExp _musicSymbolPattern = RegExp(r'[♪♫]+');
  static final RegExp _whitespacePattern = RegExp(r'\s+');
  static final RegExp _wordTokenPattern = RegExp(r"[a-zA-Z0-9']+");
  static final RegExp _alphanumericCharPattern = RegExp(r'[a-zA-Z0-9]');
  static final RegExp _contractionPattern = RegExp(r"[a-zA-Z]+'[a-zA-Z]+");
  static final RegExp _trailingPeriodsPattern = RegExp(r'\.+$');
  static final RegExp _sentenceEndingPattern = RegExp(r'[.?!]\s*$');
  static final RegExp _firstLetterPattern = RegExp(r'[A-Za-z]');

  static const Set<String> _lowEnergyHallucinations = {
    'you',
    'thank you',
    'thanks for watching',
    'bye',
    'subtitles by the amara org community',
  };

  static double computePcm16Rms(Uint8List pcmBytes) {
    final int alignedBytes = pcmBytes.length & ~1;
    final int sampleCount = alignedBytes ~/ bytesPerSample;
    if (sampleCount <= 0) return 0.0;

    final byteData = ByteData.sublistView(pcmBytes, 0, alignedBytes);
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
    final int alignedBytes = pcmBytes.length & ~1;
    final int totalSamples = alignedBytes ~/ bytesPerSample;
    if (totalSamples <= 0) {
      return const PcmVoiceMetrics(
        overallRms: 0.0,
        peakFrameRms: 0.0,
        hasSpeech: false,
        trailingSilenceMs: 0,
      );
    }

    const int frameSamples = 1600;
    final int frameCount = math.max(1, (totalSamples / frameSamples).ceil());
    final byteData = ByteData.sublistView(pcmBytes, 0, alignedBytes);

    double totalSumSquares = 0.0;
    double peakFrameRms = 0.0;
    bool anyVoicedFrame = false;
    int trailingSilentFrames = 0;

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
        anyVoicedFrame = true;
        trailingSilentFrames = 0;
      } else {
        trailingSilentFrames += 1;
      }
    }

    final double overallRms = math.sqrt(totalSumSquares / totalSamples);
    final bool hasSpeech = anyVoicedFrame || overallRms >= threshold;

    return PcmVoiceMetrics(
      overallRms: overallRms,
      peakFrameRms: peakFrameRms,
      hasSpeech: hasSpeech,
      trailingSilenceMs: trailingSilentFrames * 100,
    );
  }

  static Uint8List wrapPcm16AsWav(
    Uint8List pcmBytes, {
    int sampleRate = sampleRateHz,
    int numChannels = 1,
    int bitsPerSample = 16,
  }) {
    final int alignedLength = pcmBytes.length & ~1;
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

    header.setUint32(4, 36 + alignedLength, Endian.little);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, numChannels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    header.setUint32(40, alignedLength, Endian.little);

    final wav = Uint8List(44 + alignedLength);
    wav.setRange(0, 44, header.buffer.asUint8List());
    wav.setRange(44, 44 + alignedLength, pcmBytes);
    return wav;
  }

  static String _normalizeApostrophes(String input) {
    return input.replaceAll('’', "'").replaceAll('‘', "'");
  }

  static String stripNoiseTags(String rawTranscript) {
    return _normalizeApostrophes(rawTranscript)
        .replaceAll(_hallucinationTagPattern, ' ')
        .replaceAll(_musicSymbolPattern, ' ')
        .replaceAll(_whitespacePattern, ' ')
        .trim();
  }

  static int countSpokenWords(String text) {
    final cleaned = stripNoiseTags(text);
    if (cleaned.isEmpty) return 0;

    int count = 0;
    for (final match in _wordTokenPattern.allMatches(cleaned)) {
      final token = match.group(0)!.replaceAll(RegExp(r"^'+|'+$"), '');
      if (token.isEmpty || !_alphanumericCharPattern.hasMatch(token)) {
        continue;
      }
      if (_contractionPattern.hasMatch(token)) {
        count += 2;
      } else {
        count += 1;
      }
    }
    return count;
  }

  static CleanedChunkTranscript cleanChunkTranscript({
    required String rawTranscript,
    required int trailingSilenceMs,
    double? chunkPeakRms,
  }) {
    String cleaned = stripNoiseTags(rawTranscript);
    if (cleaned.isEmpty) {
      return const CleanedChunkTranscript(text: '', spokenWordCount: 0);
    }

    if (chunkPeakRms != null && chunkPeakRms < speechRmsThreshold * 1.6) {
      final normalized = cleaned
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
          .replaceAll(_whitespacePattern, ' ')
          .trim();
      if (_lowEnergyHallucinations.contains(normalized)) {
        return const CleanedChunkTranscript(text: '', spokenWordCount: 0);
      }
    }

    if (trailingSilenceMs < sentencePauseTriggerMs) {
      cleaned = cleaned.replaceFirst(_trailingPeriodsPattern, '').trimRight();
    }

    final int wordCount = countSpokenWords(cleaned);
    if (wordCount <= 0) {
      return const CleanedChunkTranscript(text: '', spokenWordCount: 0);
    }

    return CleanedChunkTranscript(
      text: cleaned,
      spokenWordCount: wordCount,
    );
  }

  static String appendChunkToTranscript({
    required String existingTranscript,
    required String newChunkText,
  }) {
    final trimmedChunk = newChunkText.trim();
    if (trimmedChunk.isEmpty) return existingTranscript;

    final trimmedExisting = existingTranscript.trimRight();
    if (trimmedExisting.isEmpty) {
      return trimmedChunk;
    }

    final bool previousEndedSentence =
        _sentenceEndingPattern.hasMatch(trimmedExisting);
    String formattedChunk = trimmedChunk;

    if (!previousEndedSentence) {
      final firstLetterMatch = _firstLetterPattern.firstMatch(formattedChunk);
      if (firstLetterMatch != null) {
        final idx = firstLetterMatch.start;
        formattedChunk = formattedChunk.substring(0, idx) +
            formattedChunk[idx].toLowerCase() +
            formattedChunk.substring(idx + 1);
      }
    }

    return '$trimmedExisting $formattedChunk';
  }

  static List<DateTime> distributeWordTimestamps({
    required int wordCount,
    required DateTime chunkStartTime,
    required DateTime chunkEndTime,
    int trailingSilenceMs = 0,
  }) {
    if (wordCount <= 0) return const [];

    final DateTime adjustedEnd = trailingSilenceMs > 0
        ? chunkEndTime.subtract(Duration(milliseconds: trailingSilenceMs))
        : chunkEndTime;
    final DateTime effectiveEnd = adjustedEnd.isAfter(chunkStartTime)
        ? adjustedEnd
        : chunkEndTime;

    final int spanMicros = math.max(
      100000,
      effectiveEnd.difference(chunkStartTime).inMicroseconds,
    );

    return List<DateTime>.generate(wordCount, (index) {
      final double progress = (index + 0.5) / wordCount;
      final int offsetMicros = (spanMicros * progress).round();
      return chunkStartTime.add(Duration(microseconds: offsetMicros));
    });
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
