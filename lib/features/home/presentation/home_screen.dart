import 'package:flutter/material.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/pacing_spectrum_bar.dart';
import '../../hud/presentation/hud_screen.dart';

class HomeScreen extends StatelessWidget {
  final String speakerName;
  final TargetProfile activeProfile;
  final VoidCallback? onStartPractice;

  const HomeScreen({
    super.key,
    this.speakerName = 'Speaker',
    this.activeProfile = const TargetProfile(
      title: 'Capstone Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 10,
    ),
    this.onStartPractice,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24.0, 16.0, 24.0, 110.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Home',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
                color: colors.textHeading,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Ready for your next practice run, $speakerName?',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.4,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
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
                    'ACTIVE PROFILE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: colors.brandPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${activeProfile.title} • ${activeProfile.wpmRangeLabel}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: colors.textHeading,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${activeProfile.formattedDuration} • Rush ${activeProfile.rushThresholdLabel}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: colors.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PacingSpectrumBar(
                    minWpm: activeProfile.minWpm,
                    maxWpm: activeProfile.maxWpm,
                    rushThreshold: activeProfile.rushThreshold,
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: onStartPractice ??
                          () {
                            Navigator.of(context).push(
                              MaterialPageRoute<HudSessionSummary>(
                                builder: (_) => HudScreen(
                                  profile: activeProfile,
                                ),
                              ),
                            );
                          },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.brandPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Start Practice',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
