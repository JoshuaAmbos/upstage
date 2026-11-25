import 'package:cce106_upstage/core/models/target_profile.dart';
import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/theme/hud_colors.dart';
import 'package:cce106_upstage/main.dart';
import 'package:cce106_upstage/screens/get_started_screen.dart';
import 'package:cce106_upstage/screens/onboarding_ready_screen.dart';
import 'package:cce106_upstage/screens/profile_setup_screen.dart';
import 'package:cce106_upstage/screens/what_is_your_name_screen.dart';
import 'package:cce106_upstage/screens/widgets/onboarding_back_button.dart';
import 'package:cce106_upstage/screens/widgets/onboarding_step_dots.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('GetStartedScreen renders all core elements in light mode',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    bool startedTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: GetStartedScreen(
          onGetStarted: () {
            startedTapped = true;
          },
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.lightLevel0);
    expect(find.textContaining('Your Speech,'), findsOneWidget);
    expect(find.textContaining('improved.'), findsOneWidget);
    expect(find.text('Never rush a great point again.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pump();
    expect(startedTapped, isTrue);
  });

  testWidgets('GetStartedScreen applies dark theme tokens and custom logo',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const GetStartedScreen(
          logo: Icon(Icons.mic, key: Key('custom_logo')),
        ),
      ),
    );

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.darkLevel0);
    expect(find.byKey(const Key('custom_logo')), findsOneWidget);
  });

  testWidgets('GetStartedScreen scrolls without overflow on compact heights',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const GetStartedScreen(),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('WhatIsYourNameScreen validates empty/whitespace input',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    String? submittedName;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: WhatIsYourNameScreen(
          onSubmitted: (name) => submittedName = name,
        ),
      ),
    );

    expect(find.byType(OnboardingStepDots), findsOneWidget);
    expect(find.byType(OnboardingBackButton), findsNothing);

    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Please enter your name.'), findsOneWidget);
    expect(submittedName, isNull);

    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Please enter your name.'), findsOneWidget);
    expect(submittedName, isNull);
  });

  testWidgets('WhatIsYourNameScreen trims valid input and supports keyboard done',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    String? submittedName;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: WhatIsYourNameScreen(
          onSubmitted: (name) => submittedName = name,
        ),
      ),
    );

    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextFormField), '  Josh  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(submittedName, 'Josh');
    expect(find.text('Please enter your name.'), findsNothing);
  });

  testWidgets('ProfileSetupScreen validates custom target inputs accurately',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    TargetProfile? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: ProfileSetupScreen(
          speakerName: 'Josh',
          onContinue: (profile) => selected = profile,
        ),
      ),
    );

    expect(find.text("Let's set up your first target,\nJosh!"), findsOneWidget);
    expect(find.text('Capstone Defense'), findsOneWidget);
    expect(find.text('5-Minute Pitch'), findsOneWidget);
    expect(find.text('Debate Opening'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);

    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();

    expect(find.text('Profile Title'), findsOneWidget);
    expect(find.text('Min WPM'), findsOneWidget);
    expect(find.text('Max WPM'), findsOneWidget);
    expect(find.text('Rush Limit'), findsOneWidget);
    expect(find.text('Duration (mins)'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Please enter a profile title.'), findsOneWidget);
    expect(selected, isNull);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Keynote');
    await tester.enterText(fields.at(1), '140');
    await tester.enterText(fields.at(2), '130');
    await tester.enterText(fields.at(3), '125');
    await tester.enterText(fields.at(4), '12');

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('Must be > Min'), findsOneWidget);
    expect(find.text('Must be > Max'), findsOneWidget);
    expect(selected, isNull);

    await tester.enterText(fields.at(2), '160');
    await tester.enterText(fields.at(3), '175');

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(selected, isNotNull);
    expect(selected!.title, 'Keynote');
    expect(selected!.minWpm, 140);
    expect(selected!.maxWpm, 160);
    expect(selected!.rushThreshold, 175);
    expect(selected!.durationMinutes, 12);
  });

  testWidgets('Full 3-step onboarding flow navigates forward and back cleanly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const UpstageApp());

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.byType(WhatIsYourNameScreen), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Josh');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(find.text("Let's set up your first target,\nJosh!"), findsOneWidget);

    await tester.tap(find.text('5-Minute Pitch'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingReadyScreen), findsOneWidget);
    expect(find.text("You're all set!"), findsOneWidget);
    expect(find.text('5-Minute Pitch'), findsOneWidget);
    expect(find.text('145–165 WPM'), findsOneWidget);
    expect(find.text('5:00 min'), findsOneWidget);
    expect(find.text('>180 WPM'), findsOneWidget);
    expect(
      find.text(
        'Tip: Place your phone face-up on your desk during practice for peripheral cues.',
      ),
      findsOneWidget,
    );
    expect(find.text("Let's Go!"), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSetupScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(WhatIsYourNameScreen), findsOneWidget);
  });
}
