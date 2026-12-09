import 'package:flutter/material.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../domain/session_coaching_analyzer.dart';

class CoachingTakeawaysCard extends StatelessWidget {
  final SessionCoachingReport report;

  const CoachingTakeawaysCard({
    super.key,
    required this.report,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final pause = report.pauseSummary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.pause_circle_outline_rounded,
                    size: 16,
                    color: colors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Pause cadence: ${pause.qualityLabel}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textHeading,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                pause.detailLabel,
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (report.takeaways.isNotEmpty) ...[
            Divider(
              height: 20,
              color: colors.inputBorder.withValues(alpha: 0.7),
            ),
            for (int i = 0; i < report.takeaways.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _TakeawayRow(takeaway: report.takeaways[i]),
            ],
          ],
        ],
      ),
    );
  }
}

class _TakeawayRow extends StatelessWidget {
  final CoachingTakeaway takeaway;

  const _TakeawayRow({required this.takeaway});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final Color accent;
    final IconData icon;
    switch (takeaway.tone) {
      case CoachingTone.positive:
        accent = colors.paceTarget;
        icon = Icons.check_circle_outline_rounded;
      case CoachingTone.attention:
        accent = colors.paceRush;
        icon = Icons.speed_rounded;
      case CoachingTone.tip:
        accent = colors.brandPrimary;
        icon = Icons.lightbulb_outline_rounded;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                takeaway.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.textHeading,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                takeaway.detail,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
