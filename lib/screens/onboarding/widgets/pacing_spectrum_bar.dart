import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/hud_colors.dart';

class PacingSpectrumBar extends StatelessWidget {
  final int minWpm;
  final int maxWpm;
  final int rushThreshold;
  final double height;

  const PacingSpectrumBar({
    super.key,
    required this.minWpm,
    required this.maxWpm,
    required this.rushThreshold,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const int scaleMin = 70;
    final int scaleMax = math.max(rushThreshold + 40, 220);

    final int slowFlex = (minWpm - scaleMin).clamp(12, 200);
    final int targetFlex = (maxWpm - minWpm).clamp(12, 200);
    final int rushFlex = (scaleMax - rushThreshold).clamp(12, 200);

    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              flex: slowFlex,
              child: ColoredBox(
                color: colors.paceSlow,
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              flex: targetFlex,
              child: ColoredBox(
                color: colors.paceTarget,
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              flex: rushFlex,
              child: ColoredBox(
                color: colors.paceRush,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
