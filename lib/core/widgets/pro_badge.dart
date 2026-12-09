import 'package:flutter/material.dart';
import '../theme/hud_colors.dart';

/// Compact pill badge indicating a Pro feature or active plan tier.
class ProBadge extends StatelessWidget {
  final String label;
  final Color? color;
  final bool showIcon;

  const ProBadge({
    super.key,
    this.label = 'PRO',
    this.color,
    this.showIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = color ?? context.colors.brandPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(
              Icons.workspace_premium_rounded,
              size: 11.5,
              color: badgeColor,
            ),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }
}
