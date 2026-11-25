import 'package:flutter/material.dart';
import '../../../core/theme/hud_colors.dart';

class OnboardingBackButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const OnboardingBackButton({
    super.key,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 20.0, top: 8.0),
        child: IconButton(
          onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: colors.backIcon,
          ),
        ),
      ),
    );
  }
}
