import 'dart:math' as math;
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
    const double dotSize = 8.0;
    const double activeWidth = 22.0;
    const double stride = 20.0;
    const double edgeInset = (activeWidth - dotSize) / 2;
    final double totalWidth = (totalSteps - 1) * stride + activeWidth;
    final double targetStep =
        currentStep.clamp(0, totalSteps - 1).toDouble();

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: targetStep),
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
      builder: (context, animatedStep, _) {
        final double fraction = animatedStep - animatedStep.floor();
        final double stretch = math.sin(fraction * math.pi) * 14.0;
        final double pillWidth = activeWidth + stretch;
        final double centerX = edgeInset + dotSize / 2 + animatedStep * stride;
        final double left =
            (centerX - pillWidth / 2).clamp(0.0, totalWidth - pillWidth);

        return SizedBox(
          width: totalWidth,
          height: dotSize,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              for (int i = 0; i < totalSteps; i++)
                Positioned(
                  left: edgeInset + i * stride,
                  child: Container(
                    width: dotSize,
                    height: dotSize,
                    decoration: BoxDecoration(
                      color: colors.stepDotInactive,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              Positioned(
                left: left,
                child: Container(
                  width: pillWidth,
                  height: dotSize,
                  decoration: BoxDecoration(
                    color: colors.brandPrimary,
                    borderRadius: BorderRadius.circular(dotSize / 2),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
