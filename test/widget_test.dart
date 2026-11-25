import 'package:cce106_upstage/core/theme/app_theme.dart';
import 'package:cce106_upstage/core/theme/hud_colors.dart';
import 'package:cce106_upstage/main.dart';
import 'package:cce106_upstage/screens/get_started_screen.dart';
import 'package:cce106_upstage/screens/what_is_your_name_screen.dart';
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

  testWidgets('Tapping Get Started navigates to WhatIsYourNameScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const UpstageApp());
    expect(find.byType(GetStartedScreen), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.byType(WhatIsYourNameScreen), findsOneWidget);
    expect(find.text('What should we call you?'), findsOneWidget);
    expect(
      find.text("We'll use your name to personalize your experience."),
      findsOneWidget,
    );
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

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AppColors.darkLevel0);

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
}
