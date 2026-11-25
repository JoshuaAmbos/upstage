import 'package:cce106_upstage/core/models/target_profile.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/theme/hud_colors.dart';
import 'package:cce106_upstage/features/home/presentation/main_shell.dart';
import 'package:cce106_upstage/features/hud/presentation/hud_screen.dart';
import 'package:cce106_upstage/features/hud/presentation/widgets/tachometer_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

BoxBorder? _extractPeripheralBorder(WidgetTester tester) {
  final container = tester.widget<AnimatedContainer>(
    find.byKey(HudScreen.peripheralBorderKey),
  );
  final decoration = container.foregroundDecoration as BoxDecoration?;
  return decoration?.border;
}

void main() {
  testWidgets('HudScreen renders core layout on 360x800 pure OLED black canvas',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const HudScreen(
          enableSimulationControls: false,
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.darkLevel0);

    final peripheralContainer = tester.widget<AnimatedContainer>(
      find.byKey(HudScreen.peripheralBorderKey),
    );
    expect(peripheralContainer.duration, const Duration(milliseconds: 280));
    final border = _extractPeripheralBorder(tester) as Border;
    expect(border.top.width, 12);
    expect(border.top.color, Colors.transparent);

    expect(find.text('Session'), findsOneWidget);
    expect(find.text('Capstone Defense'), findsOneWidget);

    final gaugeBox = tester.widget<SizedBox>(
      find.byKey(HudScreen.wpmGaugeKey),
    );
    expect(gaugeBox.width, 250);
    expect(gaugeBox.height, 250);

    final customPaints = tester.widgetList<CustomPaint>(
      find.descendant(
        of: find.byKey(HudScreen.wpmGaugeKey),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(
      customPaints.any((cp) => cp.painter is TachometerPainter),
      isTrue,
    );

    expect(find.text('142'), findsOneWidget);
    expect(find.text('WPM'), findsOneWidget);
    expect(find.text('TARGET ZONE'), findsOneWidget);

    expect(find.text('Target: 130–155 WPM'), findsOneWidget);
    expect(find.text('Time'), findsOneWidget);
    expect(find.text('00:00 / 10:00'), findsOneWidget);
    expect(find.text('Pauses'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('2.0–3.5s'), findsOneWidget);
    expect(find.text('In Zone'), findsOneWidget);
    expect(find.text('--%'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
  });

  testWidgets('HudScreen updates peripheral border and status pill across states',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const HudScreen(
          enableSimulationControls: true,
          initiallyExpandSimulation: true,
          autoTick: false,
        ),
      ),
    );

    expect(find.text('TARGET ZONE'), findsOneWidget);
    expect((_extractPeripheralBorder(tester) as Border).top.color,
        Colors.transparent);

    await tester.tap(find.text('Slow'));
    await tester.pumpAndSettle();
    expect(find.text('SPEED UP'), findsOneWidget);
    expect((_extractPeripheralBorder(tester) as Border).top.color,
        Colors.transparent);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSE +1'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceTargetGreen.withValues(alpha: 0.65),
    );

    await tester.tap(find.text('Rush'));
    await tester.pumpAndSettle();
    expect(find.text('SLOW DOWN'), findsOneWidget);
    expect(
      (_extractPeripheralBorder(tester) as Border).top.color,
      AppColors.paceRushRed.withValues(alpha: 0.75),
    );
  });

  testWidgets('HudScreen ticks elapsed time and passes telemetry on Stop',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    HudSessionSummary? capturedSummary;
    const customProfile = TargetProfile(
      title: '5-Minute Pitch',
      minWpm: 145,
      maxWpm: 165,
      rushThreshold: 180,
      durationMinutes: 5,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: HudScreen(
          profile: customProfile,
          initialWpm: 152,
          initialPauseCount: 2,
          onStopSession: (summary) => capturedSummary = summary,
        ),
      ),
    );

    expect(find.text('00:00 / 05:00'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    expect(find.text('00:03 / 05:00'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    await tester.tap(find.byKey(HudScreen.stopButtonKey));
    await tester.pump();

    expect(capturedSummary, isNotNull);
    expect(capturedSummary!.profile.title, '5-Minute Pitch');
    expect(capturedSummary!.elapsed, const Duration(seconds: 3));
    expect(capturedSummary!.finalWpm, 152);
    expect(capturedSummary!.averageWpm, 152);
    expect(capturedSummary!.intentionalPauses, 2);
    expect(capturedSummary!.inZonePercent, 100);
  });

  testWidgets(
      'MainShell pushes HudScreen full-screen hiding bottom nav and pops on Stop',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const MainShell(),
      ),
    );

    expect(find.text('Profiles'), findsOneWidget);
    expect(find.text('Start Practice'), findsOneWidget);

    await tester.tap(find.text('Start Practice'));
    await tester.pumpAndSettle();

    expect(find.byType(HudScreen), findsOneWidget);
    expect(find.text('Profiles'), findsNothing);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();

    expect(find.byType(HudScreen), findsNothing);
    expect(find.text('Profiles'), findsOneWidget);
  });

  testWidgets('HudScreen scrolls cleanly without overflow on compact heights',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const HudScreen(
          enableSimulationControls: true,
          initiallyExpandSimulation: true,
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Session'), findsOneWidget);
  });
}
