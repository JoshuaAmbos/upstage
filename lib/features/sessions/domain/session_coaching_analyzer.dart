import 'dart:math' as math;
import '../../profiles/domain/speech_profile.dart';
import '../presentation/widgets/pacing_timeline_card.dart';
import 'rehearsal_session.dart';
import 'telemetry_point.dart';

enum CoachingTone {
  positive,
  attention,
  tip,
}

class CoachingTakeaway {
  final CoachingTone tone;
  final String title;
  final String detail;

  const CoachingTakeaway({
    required this.tone,
    required this.title,
    required this.detail,
  });
}

class PauseQualitySummary {
  final int totalPauses;
  final double pausesPerMinute;
  final int longestSpeakingRunSeconds;
  final String qualityLabel;
  final String detailLabel;

  const PauseQualitySummary({
    required this.totalPauses,
    required this.pausesPerMinute,
    required this.longestSpeakingRunSeconds,
    required this.qualityLabel,
    required this.detailLabel,
  });
}

class SessionCoachingReport {
  final List<CoachingTakeaway> takeaways;
  final PauseQualitySummary pauseSummary;

  const SessionCoachingReport({
    required this.takeaways,
    required this.pauseSummary,
  });
}

/// Derives deterministic, plain-language coaching takeaways and pause quality
/// metrics from a completed rehearsal session and its per-second telemetry.
class SessionCoachingAnalyzer {
  const SessionCoachingAnalyzer._();

  static SessionCoachingReport analyze({
    required RehearsalSession session,
    required SpeechProfile profile,
    required List<TelemetryPoint> points,
  }) {
    final sortedPoints = [...points]
      ..sort((a, b) => a.secondOffset.compareTo(b.secondOffset));

    final breakdown = PacingZoneBreakdown.fromPoints(sortedPoints, profile);
    final pauseSummary = _analyzePauses(
      session: session,
      points: sortedPoints,
    );

    final takeaways = <CoachingTakeaway>[];

    // 1. Sustained rush streak with exact timestamp window.
    final rushWindow = _findLongestRushWindow(sortedPoints, profile);
    if (rushWindow != null && rushWindow.durationSeconds >= 4) {
      final rangeLabel = rushWindow.startSecond == rushWindow.endSecond
          ? _formatTime(rushWindow.startSecond)
          : '${_formatTime(rushWindow.startSecond)}–${_formatTime(rushWindow.endSecond)}';
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.attention,
          title: 'Rushed for ${rushWindow.durationSeconds}s around $rangeLabel',
          detail:
              'You peaked at ${rushWindow.peakWpm.round()} WPM (rush threshold is ${profile.rushThreshold}). Try adding a 2-second breath pause right before that transition.',
        ),
      );
    }

    // 2. Opening pace check (first 30 seconds).
    final openingAvg = _windowAverageWpm(
      sortedPoints,
      startSecond: 0,
      endSecond: 30,
    );
    if (openingAvg != null) {
      if (openingAvg >= profile.rushThreshold) {
        takeaways.add(
          CoachingTakeaway(
            tone: CoachingTone.attention,
            title: 'Fast opening (${openingAvg.round()} WPM in first 30s)',
            detail:
                'Adrenaline often speeds up the start. Pause for one full breath before your first sentence to settle into ${profile.minWpm}–${profile.maxWpm} WPM.',
          ),
        );
      } else if (openingAvg < profile.minWpm - 10) {
        takeaways.add(
          CoachingTakeaway(
            tone: CoachingTone.tip,
            title: 'Slow start (${openingAvg.round()} WPM in first 30s)',
            detail:
                'Your opening was below your ${profile.minWpm} WPM floor. Practice your first two sentences until they feel crisp and effortless.',
          ),
        );
      }
    }

    // 3. Overall pace check when no specific rush window was already flagged,
    // or when overall pace is consistently slow.
    final hasRushTakeaway = takeaways.any(
      (t) => t.title.startsWith('Rushed') || t.title.startsWith('Fast opening'),
    );
    if (!hasRushTakeaway &&
        session.averageWpm > 0 &&
        (session.averageWpm >= profile.rushThreshold ||
            breakdown.rushPercent >= 30)) {
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.attention,
          title: 'Overall pace ran fast (${session.averageWpm.round()} WPM)',
          detail:
              'Your target is ${profile.minWpm}–${profile.maxWpm} WPM. Deliberately stretch key phrases and pause at punctuation.',
        ),
      );
    } else if (session.averageWpm > 0 &&
        session.averageWpm < profile.minWpm &&
        breakdown.slowPercent >= 35 &&
        !takeaways.any((t) => t.title.startsWith('Slow start'))) {
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.tip,
          title: 'Overall pace ran slow (${session.averageWpm.round()} WPM)',
          detail:
              'Aim for ${profile.minWpm}–${profile.maxWpm} WPM by trimming long hesitations between sentences.',
        ),
      );
    }

    // 4. Pause quality coaching.
    if (session.actualDurationSeconds >= 45 && pauseSummary.totalPauses == 0) {
      takeaways.add(
        const CoachingTakeaway(
          tone: CoachingTone.tip,
          title: 'No intentional pauses detected',
          detail:
              'Speaking nonstop makes key points blur together. Aim for a 2-second pause every 45–60 seconds so listeners can absorb your message.',
        ),
      );
    } else if (pauseSummary.longestSpeakingRunSeconds >= 60) {
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.tip,
          title:
              '${pauseSummary.longestSpeakingRunSeconds}s stretch without a pause',
          detail:
              'Insert a brief breath pause between major ideas to reset your pace and keep your delivery clear.',
        ),
      );
    } else if (pauseSummary.pausesPerMinute >= 4.0 &&
        breakdown.slowPercent >= 25) {
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.tip,
          title:
              'Frequent pauses (${pauseSummary.pausesPerMinute.toStringAsFixed(1)}/min)',
          detail:
              'Frequent stops pulled down your pace. Rehearse transitions between sections so your flow stays connected.',
        ),
      );
    }

    // 5. Duration target accuracy (for timed profiles).
    if (!profile.isOpenEnded &&
        profile.targetDurationSeconds > 0 &&
        session.actualDurationSeconds >= 20) {
      final diffSeconds =
          session.actualDurationSeconds - profile.targetDurationSeconds;
      final overRatio = diffSeconds / profile.targetDurationSeconds;
      if (overRatio > 0.15) {
        takeaways.add(
          CoachingTakeaway(
            tone: CoachingTone.attention,
            title:
                'Ran ${_formatDurationDelta(diffSeconds)} over your ${profile.shortDurationLabel} target',
            detail:
                'Consider trimming secondary examples or tightening your intro so you finish comfortably on time.',
          ),
        );
      } else if (overRatio < -0.25) {
        takeaways.add(
          CoachingTakeaway(
            tone: CoachingTone.tip,
            title:
                'Finished ${_formatDurationDelta(-diffSeconds)} under your ${profile.shortDurationLabel} target',
            detail:
                'You have room to slow down on complex points or add brief pauses for emphasis.',
          ),
        );
      }
    }

    // 6. Positive reinforcement when pace or pauses are strong.
    final bool strongConsistency = session.paceConsistencyScore >= 75 ||
        breakdown.targetPercent >= 75;
    if (strongConsistency && (rushWindow == null || rushWindow.durationSeconds < 5)) {
      takeaways.insert(
        0,
        CoachingTakeaway(
          tone: CoachingTone.positive,
          title:
              'Strong pace control (${session.paceConsistencyScore.round()}% in zone)',
          detail:
              'You stayed locked into ${profile.minWpm}–${profile.maxWpm} WPM with minimal rushing.',
        ),
      );
    } else if (pauseSummary.qualityLabel == 'Balanced' &&
        takeaways.length < 3) {
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.positive,
          title: 'Well-spaced intentional pauses',
          detail:
              '${pauseSummary.totalPauses} ${pauseSummary.totalPauses == 1 ? 'pause' : 'pauses'} (${pauseSummary.pausesPerMinute.toStringAsFixed(1)}/min) helped keep your pacing steady.',
        ),
      );
    }

    // Fallback when session is very short or sparse.
    if (takeaways.isEmpty) {
      takeaways.add(
        CoachingTakeaway(
          tone: CoachingTone.tip,
          title: 'Keep building your baseline',
          detail:
              'Rehearse for at least 30–60 seconds against ${profile.minWpm}–${profile.maxWpm} WPM to unlock deeper pacing and pause insights.',
        ),
      );
    }

    return SessionCoachingReport(
      takeaways: takeaways.take(3).toList(growable: false),
      pauseSummary: pauseSummary,
    );
  }

  static PauseQualitySummary _analyzePauses({
    required RehearsalSession session,
    required List<TelemetryPoint> points,
  }) {
    final totalPauses = session.pauseCount;
    final durationMinutes = session.actualDurationSeconds > 0
        ? session.actualDurationSeconds / 60.0
        : 0.0;
    final pausesPerMinute =
        durationMinutes > 0 ? totalPauses / durationMinutes : 0.0;

    int currentRun = 0;
    int longestRun = 0;
    for (final pt in points) {
      if (pt.isPauseEvent) {
        currentRun = 0;
      } else if (pt.instantWpm > 0) {
        currentRun++;
        if (currentRun > longestRun) {
          longestRun = currentRun;
        }
      }
    }

    final String qualityLabel;
    if (totalPauses == 0) {
      qualityLabel = session.actualDurationSeconds >= 45 ? 'None' : 'Short run';
    } else if (pausesPerMinute >= 0.7 &&
        pausesPerMinute <= 3.2 &&
        longestRun < 60) {
      qualityLabel = 'Balanced';
    } else if (pausesPerMinute < 0.7 || longestRun >= 60) {
      qualityLabel = 'Sparse';
    } else {
      qualityLabel = 'Frequent';
    }

    final parts = <String>[];
    if (durationMinutes > 0) {
      parts.add('${pausesPerMinute.toStringAsFixed(1)}/min');
    }
    if (longestRun > 0) {
      parts.add('Max ${longestRun}s without pause');
    }
    final detailLabel = parts.isEmpty ? 'No pause intervals' : parts.join(' • ');

    return PauseQualitySummary(
      totalPauses: totalPauses,
      pausesPerMinute: pausesPerMinute,
      longestSpeakingRunSeconds: longestRun,
      qualityLabel: qualityLabel,
      detailLabel: detailLabel,
    );
  }

  static _RushWindow? _findLongestRushWindow(
    List<TelemetryPoint> points,
    SpeechProfile profile,
  ) {
    if (points.isEmpty) return null;

    int currentCount = 0;
    int currentStart = 0;
    double currentPeak = 0;

    _RushWindow? best;

    for (final pt in points) {
      final isRush = !pt.isPauseEvent && pt.instantWpm >= profile.rushThreshold;
      if (isRush) {
        if (currentCount == 0) {
          currentStart = pt.secondOffset;
          currentPeak = pt.instantWpm;
        } else {
          currentPeak = math.max(currentPeak, pt.instantWpm);
        }
        currentCount++;
        final candidate = _RushWindow(
          startSecond: currentStart,
          endSecond: pt.secondOffset,
          durationSeconds: currentCount,
          peakWpm: currentPeak,
        );
        if (best == null || candidate.durationSeconds > best.durationSeconds) {
          best = candidate;
        }
      } else {
        currentCount = 0;
        currentPeak = 0;
      }
    }

    return best;
  }

  static double? _windowAverageWpm(
    List<TelemetryPoint> points, {
    required int startSecond,
    required int endSecond,
  }) {
    final active = points
        .where(
          (p) =>
              p.secondOffset >= startSecond &&
              p.secondOffset <= endSecond &&
              !p.isPauseEvent &&
              p.instantWpm > 0,
        )
        .toList();
    if (active.length < 5) return null;
    final sum = active.fold<double>(0, (acc, p) => acc + p.instantWpm);
    return sum / active.length;
  }

  static String _formatTime(int seconds) {
    final clamped = math.max(0, seconds);
    final m = (clamped ~/ 60).toString().padLeft(2, '0');
    final s = (clamped % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  static String _formatDurationDelta(int seconds) {
    final absSecs = math.max(1, seconds.abs());
    if (absSecs < 60) return '${absSecs}s';
    final mins = absSecs ~/ 60;
    final rem = absSecs % 60;
    return rem == 0 ? '${mins}m' : '${mins}m ${rem}s';
  }
}

class _RushWindow {
  final int startSecond;
  final int endSecond;
  final int durationSeconds;
  final double peakWpm;

  const _RushWindow({
    required this.startSecond,
    required this.endSecond,
    required this.durationSeconds,
    required this.peakWpm,
  });
}
