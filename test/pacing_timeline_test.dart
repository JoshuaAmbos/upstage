import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/features/profiles/domain/speech_profile.dart';
import 'package:cce106_upstage/features/sessions/domain/telemetry_point.dart';
import 'package:cce106_upstage/features/sessions/presentation/widgets/pacing_timeline_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final profile = SpeechProfile.defaultCapstone(createdAt: 1000);
  // minWpm: 130, maxWpm: 155, rushThreshold: 170

  test('PacingZoneBreakdown computes zone percentages and longest rush streak',
      () {
    const points = [
      TelemetryPoint(secondOffset: 1, instantWpm: 110), // slow
      TelemetryPoint(secondOffset: 2, instantWpm: 140), // target
      TelemetryPoint(secondOffset: 3, instantWpm: 150), // target
      TelemetryPoint(secondOffset: 4, instantWpm: 175), // rush (1)
      TelemetryPoint(secondOffset: 5, instantWpm: 180), // rush (2)
      TelemetryPoint(secondOffset: 6, instantWpm: 0, isPauseEvent: true),
      TelemetryPoint(secondOffset: 7, instantWpm: 145), // target
      TelemetryPoint(secondOffset: 8, instantWpm: 172), // rush (1)
    ];

    final breakdown = PacingZoneBreakdown.fromPoints(points, profile);
    // 7 active points: 1 slow, 3 target, 3 rush
    expect(breakdown.slowPercent, closeTo(100 / 7, 0.01));
    expect(breakdown.targetPercent, closeTo(300 / 7, 0.01));
    expect(breakdown.rushPercent, closeTo(300 / 7, 0.01));
    expect(breakdown.longestRushSeconds, 2);
  });

  testWidgets('PacingTimelineCard renders chart, breakdown, and touch readout',
      (WidgetTester tester) async {
    const points = [
      TelemetryPoint(secondOffset: 0, instantWpm: 120),
      TelemetryPoint(secondOffset: 1, instantWpm: 140),
      TelemetryPoint(secondOffset: 2, instantWpm: 150),
      TelemetryPoint(secondOffset: 3, instantWpm: 178),
      TelemetryPoint(secondOffset: 4, instantWpm: 182),
      TelemetryPoint(secondOffset: 5, instantWpm: 0, isPauseEvent: true),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: PacingTimelineCard(
              points: points,
              profile: profile,
              durationSeconds: 5,
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Slow'), findsOneWidget);
    expect(find.text('In Zone'), findsOneWidget);
    expect(find.text('Rush'), findsOneWidget);
    expect(find.text('20% Slow'), findsOneWidget);
    expect(find.text('40% In Zone'), findsOneWidget);
    expect(find.text('40% Rush'), findsOneWidget);
    expect(find.text('Longest rush: 2s'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    // Tap on the chart to inspect a point
    await tester.tap(find.byType(GestureDetector).last);
    await tester.pump();
    expect(find.textContaining('00:'), findsOneWidget);
  });

  testWidgets('PacingTimelineCard shows fallback when fewer than 2 points',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: PacingTimelineCard(
            points: const [TelemetryPoint(secondOffset: 0, instantWpm: 135)],
            profile: profile,
            durationSeconds: 1,
          ),
        ),
      ),
    );

    expect(
      find.text(
        'Not enough pacing samples recorded to plot a timeline for this run.',
      ),
      findsOneWidget,
    );
  });
}
