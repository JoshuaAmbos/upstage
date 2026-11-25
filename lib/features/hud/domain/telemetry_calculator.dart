import 'dart:typed_data';
import '../../profiles/domain/speech_profile.dart';
import '../../sessions/domain/telemetry_point.dart';

class SlidingWindowEvaluation {
  final double currentWpm;
  final bool isIntentionalPause;
  final bool didIncrementPause;

  const SlidingWindowEvaluation({
    required this.currentWpm,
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
  static const Duration slidingWindowDuration = Duration(milliseconds: 7000);
  static const Duration chunkDuration = Duration(milliseconds: 3000);
  static const int minIntentionalPauseMs = 2000;
  static const int maxIntentionalPauseMs = 3500;

  static final RegExp _hallucinationTagPattern = RegExp(r'\[.*?\]|\(.*?\)');
  static final RegExp _whitespaceSplitPattern = RegExp(r'\s+');
  static final RegExp _wordCharPattern = RegExp(r'[A-Za-z0-9]');

  static Uint8List wrapPcm16AsWav(
    Uint8List pcmBytes, {
    int sampleRate = 16000,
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
    return rawTranscript.replaceAll(_hallucinationTagPattern, '').trim();
  }

  static List<String> extractSpokenWords(String rawTranscript) {
    final cleaned = stripHallucinationTags(rawTranscript);
    if (cleaned.isEmpty) return const [];
    return cleaned
        .split(_whitespaceSplitPattern)
        .where((token) => _wordCharPattern.hasMatch(token))
        .toList();
  }

  static List<DateTime> distributeWordTimestamps({
    required int wordCount,
    required DateTime chunkEnd,
    Duration span = chunkDuration,
  }) {
    if (wordCount <= 0) return const [];
    final chunkStart = chunkEnd.subtract(span);
    final totalMicros = span.inMicroseconds;
    return List<DateTime>.generate(wordCount, (index) {
      final offsetMicros = ((totalMicros * (index + 1)) / wordCount).round();
      return chunkStart.add(Duration(microseconds: offsetMicros));
    });
  }

  static SlidingWindowEvaluation evaluateWindow({
    required List<DateTime> wordTimestamps,
    required DateTime now,
    required DateTime? lastWordTimestamp,
    required bool pauseAlreadyCountedForSilence,
  }) {
    wordTimestamps.removeWhere(
      (timestamp) => now.difference(timestamp) > slidingWindowDuration,
    );

    final double wpm = (wordTimestamps.length / 7.0) * 60.0;

    if (lastWordTimestamp == null) {
      return SlidingWindowEvaluation(
        currentWpm: wpm,
        isIntentionalPause: false,
        didIncrementPause: false,
      );
    }

    final int silenceDeltaMs = now.difference(lastWordTimestamp).inMilliseconds;
    final bool inPauseWindow = silenceDeltaMs >= minIntentionalPauseMs &&
        silenceDeltaMs <= maxIntentionalPauseMs;

    return SlidingWindowEvaluation(
      currentWpm: wpm,
      isIntentionalPause: inPauseWindow,
      didIncrementPause: inPauseWindow && !pauseAlreadyCountedForSilence,
    );
  }

  static double? computeLiveConsistency({
    required List<TelemetryPoint> points,
    required SpeechProfile profile,
  }) {
    if (points.isEmpty) return null;
    final inZoneCount = points
        .where(
          (p) =>
              p.instantWpm >= profile.minWpm && p.instantWpm <= profile.maxWpm,
        )
        .length;
    return (inZoneCount / points.length) * 100.0;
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

    double averageWpm = 0.0;
    if (points.isNotEmpty) {
      final totalInstant =
          points.fold<double>(0.0, (sum, item) => sum + item.instantWpm);
      averageWpm = totalInstant / points.length;
    } else if (elapsedSeconds > 0 && totalWords > 0) {
      averageWpm = (totalWords / elapsedSeconds) * 60.0;
    } else {
      averageWpm = fallbackWpm;
    }

    return ComputedSessionStats(
      averageWpm: averageWpm,
      paceConsistencyScore: consistency,
    );
  }
}
