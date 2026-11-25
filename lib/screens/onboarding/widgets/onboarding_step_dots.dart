import 'package:flutter/material.dart';
import '../../../core/theme/hud_colors.dart';

class OnboardingStepDots extends StatelessWidget {
  final int currentStep;
  final int totalSteps;

  const OnboardingStepDots({
    super.key,
    required this.currentStep,
    this.totalSteps = 3,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(totalSteps, (index) {
        final isActive = index == currentStep;
        return Padding(
          padding: EdgeInsets.only(right: index == totalSteps - 1 ? 0 : 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            width: isActive ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: isActive ? colors.brandPrimary : colors.stepDotInactive,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        );
      }),
    );
  }
}
