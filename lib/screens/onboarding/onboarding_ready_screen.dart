import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/target_profile.dart';
import '../../core/providers/app_preferences_provider.dart';
import '../../core/theme/hud_colors.dart';
import '../../core/widgets/pacing_spectrum_bar.dart';
import '../../core/widgets/speaker_avatar.dart';
import '../../features/home/presentation/main_shell.dart';
import '../../features/profiles/presentation/providers/profile_providers.dart';
import 'widgets/onboarding_back_button.dart';
import 'widgets/onboarding_step_footer.dart';

class OnboardingReadyStep extends StatelessWidget {
  static const Key stagePassAvatarKey = Key('onboarding_stage_pass_avatar');

  final String speakerName;
  final TargetProfile profile;

  const OnboardingReadyStep({
    super.key,
    required this.speakerName,
    required this.profile,
  });

  @override
  Widget build(BuildContext context) {
    return EnsureProviderScope(
      child: _OnboardingReadyStepContent(
        speakerName: speakerName,
        profile: profile,
      ),
    );
  }
}

class _OnboardingReadyStepContent extends ConsumerStatefulWidget {
  final String speakerName;
  final TargetProfile profile;

  const _OnboardingReadyStepContent({
    required this.speakerName,
    required this.profile,
  });

  @override
  ConsumerState<_OnboardingReadyStepContent> createState() =>
      _OnboardingReadyStepContentState();
}

class _OnboardingReadyStepContentState
    extends ConsumerState<_OnboardingReadyStepContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _badgeController;
  late final Animation<double> _badgeScale;

  @override
  void initState() {
    super.initState();
    _badgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..forward();
    _badgeScale = CurvedAnimation(
      parent: _badgeController,
      curve: Curves.easeOutBack,
    );
  }

  @override
  void dispose() {
    _badgeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final profile = widget.profile;
    final userAvatar = ref.watch(userAvatarProvider);
    final trimmedName = widget.speakerName.trim();
    final speakerInitial = trimmedName.isNotEmpty
        ? trimmedName.characters.first.toUpperCase()
        : 'U';

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 20.0),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  (constraints.maxHeight - 40.0).clamp(0.0, double.infinity),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                  'Your stage pass is ready, ${widget.speakerName}.',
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
                    border: Border.all(
                      color: colors.brandPrimary,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SpeakerAvatar(
                            key: OnboardingReadyStep.stagePassAvatarKey,
                            avatar: userAvatar,
                            fallbackInitial: speakerInitial,
                            radius: 22,
                            backgroundColor:
                                colors.brandPrimary.withValues(alpha: 0.14),
                            foregroundColor: colors.brandPrimary,
                            borderColor: colors.brandPrimary,
                            borderWidth: 1.5,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'STAGE PASS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.0,
                                    color: colors.brandPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  profile.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: -0.3,
                                    color: colors.textHeading,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ScaleTransition(
                            scale: _badgeScale,
                            child: FadeTransition(
                              opacity: _badgeController,
                              child: Icon(
                                Icons.check_circle_rounded,
                                size: 22,
                                color: colors.paceTarget,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      PacingSpectrumBar(
                        minWpm: profile.minWpm,
                        maxWpm: profile.maxWpm,
                        rushThreshold: profile.rushThreshold,
                      ),
                      const SizedBox(height: 16),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: colors.inputBorder,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _StatPill(
                              label: 'Target WPM',
                              value: '${profile.minWpm}–${profile.maxWpm}',
                              valueColor: colors.paceTarget,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatPill(
                              label: 'Duration',
                              value: profile.formattedDuration,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _StatPill(
                              label: 'Rush Limit',
                              value: profile.rushThresholdLabel,
                              valueColor: colors.paceRush,
                            ),
                          ),
                        ],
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
        );
      },
    );
  }
}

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
    return EnsureProviderScope(
      child: _OnboardingReadyScreenBody(
        speakerName: speakerName,
        profile: profile,
        onComplete: onComplete,
      ),
    );
  }
}

class _OnboardingReadyScreenBody extends ConsumerWidget {
  final String speakerName;
  final TargetProfile profile;
  final VoidCallback? onComplete;

  const _OnboardingReadyScreenBody({
    required this.speakerName,
    required this.profile,
    this.onComplete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;

    return Scaffold(
      backgroundColor: colors.surfaceLevel0,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const OnboardingBackButton(),
            Expanded(
              child: OnboardingReadyStep(
                speakerName: speakerName,
                profile: profile,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32.0, 12.0, 32.0, 0.0),
              child: OnboardingStepFooter(
                buttonLabel: "Let's Go!",
                onPressed: onComplete ??
                    () async {
                      await ref
                          .read(speakerNameProvider.notifier)
                          .markOnboardingCompleted(speakerName);
                      await ref
                          .read(activeProfileProvider.notifier)
                          .saveOnboardingProfile(profile);
                      if (!context.mounted) return;
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => MainShell(
                            speakerName: speakerName,
                            activeProfile: profile,
                          ),
                        ),
                        (route) => false,
                      );
                    },
                currentStep: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _StatPill({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: colors.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? colors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
