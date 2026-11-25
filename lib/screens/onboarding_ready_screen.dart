import 'package:flutter/material.dart';
import '../core/models/target_profile.dart';
import '../core/theme/hud_colors.dart';
import 'widgets/onboarding_back_button.dart';
import 'widgets/onboarding_step_footer.dart';

class OnboardingReadyScreen extends StatelessWidget {
  final String speakerName;
  final TargetProfile profile;
  final VoidCallback? onComplete;

  const OnboardingReadyScreen({
    super.key,
    required this.speakerName,
    required this.profile,
    this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surfaceLevel0,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const OnboardingBackButton(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: (constraints.maxHeight * 0.10)
                                  .clamp(20.0, 88.0),
                            ),
                            Text(
                              "You're all set!",
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                                height: 1.2,
                                color: colors.textHeading,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Your opening target is ready, $speakerName.',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w400,
                                height: 1.4,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 28),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: colors.surfaceLevel1,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: colors.inputBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'TARGET PROFILE',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.9,
                                      color: colors.brandPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    profile.title,
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: -0.3,
                                      color: colors.textHeading,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: colors.inputBorder,
                                  ),
                                  const SizedBox(height: 16),
                                  _SummaryMetricRow(
                                    label: 'Target Pace',
                                    value: profile.wpmRangeLabel,
                                    indicatorColor: colors.paceTarget,
                                  ),
                                  const SizedBox(height: 12),
                                  _SummaryMetricRow(
                                    label: 'Duration',
                                    value: profile.formattedDuration,
                                  ),
                                  const SizedBox(height: 12),
                                  _SummaryMetricRow(
                                    label: 'Rush Threshold',
                                    value: profile.rushThresholdLabel,
                                    indicatorColor: colors.paceRush,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: Icon(
                                    Icons.lightbulb_outline_rounded,
                                    size: 18,
                                    color: colors.brandPrimary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Tip: Place your phone face-up on your desk during practice for peripheral cues.',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      height: 1.45,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: OnboardingStepFooter(
                          buttonLabel: "Let's Go!",
                          onPressed: onComplete ?? () {},
                          currentStep: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SummaryMetricRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? indicatorColor;

  const _SummaryMetricRow({
    required this.label,
    required this.value,
    this.indicatorColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: colors.textMuted,
            ),
          ),
        ),
        if (indicatorColor != null) ...[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: indicatorColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
