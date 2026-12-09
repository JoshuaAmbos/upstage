import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/features/profiles/domain/speech_profile.dart';
import 'package:cce106_upstage/features/sessions/domain/rehearsal_session.dart';
import 'package:cce106_upstage/features/sessions/domain/session_coaching_analyzer.dart';
import 'package:cce106_upstage/features/sessions/domain/telemetry_point.dart';
import 'package:cce106_upstage/features/sessions/presentation/widgets/coaching_takeaways_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final profile = SpeechProfile.defaultCapstone(createdAt: 1000);
  // minWpm: 130, maxWpm: 155, rushThreshold: 170, targetDurationSeconds: 600

  RehearsalSession makeSession({
    int durationSeconds = 120,
    double averageWpm = 145,
    int pauseCount = 2,
    double paceConsistencyScore = 82,
  }) {
    return RehearsalSession(
      id: 'session_test',
      profileId: profile.id,
      startTimestamp: 1700000000000,
      actualDurationSeconds: durationSeconds,
      totalWords: (averageWpm * durationSeconds / 60).round(),
      averageWpm: averageWpm,
      pauseCount: pauseCount,
      paceConsistencyScore: paceConsistencyScore,
    );
  }

  test('detects sustained rush window with timestamp range', () {
    final points = <TelemetryPoint>[
      for (int i = 0; i < 10; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 142),
      for (int i = 10; i <= 14; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 178 + (i - 10).toDouble()),
      for (int i = 15; i < 30; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 145),
    ];

    final report = SessionCoachingAnalyzer.analyze(
      session: makeSession(durationSeconds: 30, paceConsistencyScore: 68),
      profile: profile,
      points: points,
    );

    expect(
      report.takeaways.any(
        (t) =>
            t.tone == CoachingTone.attention &&
            t.title.contains('Rushed for 5s around 00:10–00:14'),
      ),
      isTrue,
    );
  });

  test('flags no intentional pauses on longer runs and computes max run', () {
    final points = <TelemetryPoint>[
      for (int i = 0; i < 65; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 145),
    ];

    final report = SessionCoachingAnalyzer.analyze(
      session: makeSession(
        durationSeconds: 65,
        pauseCount: 0,
        paceConsistencyScore: 85,
      ),
      profile: profile,
      points: points,
    );

    expect(report.pauseSummary.qualityLabel, 'None');
    expect(report.pauseSummary.longestSpeakingRunSeconds, 65);
    expect(
      report.takeaways.any(
        (t) => t.title == 'No intentional pauses detected',
      ),
      isTrue,
    );
  });

  test('recognizes strong pace control and balanced pauses', () {
    final points = <TelemetryPoint>[
      for (int i = 0; i < 25; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 142),
      const TelemetryPoint(secondOffset: 25, instantWpm: 0, isPauseEvent: true),
      for (int i = 26; i < 55; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 148),
      const TelemetryPoint(secondOffset: 55, instantWpm: 0, isPauseEvent: true),
      for (int i = 56; i < 70; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 140),
    ];

    final report = SessionCoachingAnalyzer.analyze(
      session: makeSession(
        durationSeconds: 70,
        pauseCount: 2,
        paceConsistencyScore: 88,
      ),
      profile: profile,
      points: points,
    );

    expect(report.pauseSummary.qualityLabel, 'Balanced');
    expect(report.pauseSummary.longestSpeakingRunSeconds, 29);
    expect(report.takeaways.first.tone, CoachingTone.positive);
    expect(report.takeaways.first.title, contains('Strong pace control'));
  });

  test('detects fast opening in first 30 seconds', () {
    final points = <TelemetryPoint>[
      for (int i = 0; i < 24; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 180),
      const TelemetryPoint(secondOffset: 24, instantWpm: 0, isPauseEvent: true),
      for (int i = 25; i < 45; i++)
        TelemetryPoint(secondOffset: i, instantWpm: 142),
    ];

    final report = SessionCoachingAnalyzer.analyze(
      session: makeSession(
        durationSeconds: 40,
        pauseCount: 1,
        paceConsistencyScore: 65,
      ),
      profile: profile,
      points: points,
    );

    expect(
      report.takeaways.any((t) => t.title.startsWith('Fast opening')),
      isTrue,
    );
  });

  testWidgets('CoachingTakeawaysCard renders pause cadence and takeaways',
      (WidgetTester tester) async {
    const report = SessionCoachingReport(
      pauseSummary: PauseQualitySummary(
        totalPauses: 3,
        pausesPerMinute: 1.5,
        longestSpeakingRunSeconds: 38,
        qualityLabel: 'Balanced',
        detailLabel: '1.5/min • Max 38s without pause',
      ),
      takeaways: [
        CoachingTakeaway(
          tone: CoachingTone.positive,
          title: 'Strong pace control (88% in zone)',
          detail: 'You stayed locked into 130–155 WPM with minimal rushing.',
        ),
        CoachingTakeaway(
          tone: CoachingTone.attention,
          title: 'Rushed for 5s around 00:10–00:14',
          detail: 'Try adding a 2-second breath pause right before that transition.',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: CoachingTakeawaysCard(report: report),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Pause cadence: Balanced'), findsOneWidget);
    expect(find.text('1.5/min • Max 38s without pause'), findsOneWidget);
    expect(find.text('Strong pace control (88% in zone)'), findsOneWidget);
    expect(find.text('Rushed for 5s around 00:10–00:14'), findsOneWidget);
  });
}
