import 'package:flutter/material.dart';
import 'onboarding_step_dots.dart';

class OnboardingStepFooter extends StatelessWidget {
  final String buttonLabel;
  final VoidCallback onPressed;
  final int currentStep;

  const OnboardingStepFooter({
    super.key,
    required this.buttonLabel,
    required this.onPressed,
    required this.currentStep,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: onPressed,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  buttonLabel,
                  key: ValueKey(buttonLabel),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          OnboardingStepDots(currentStep: currentStep),
        ],
      ),
    );
  }
}
