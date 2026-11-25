import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/pacing_spectrum_bar.dart';
import '../../hud/presentation/hud_screen.dart';
import '../../profiles/domain/speech_profile.dart';
import '../../profiles/presentation/providers/profile_providers.dart';
import '../../sessions/domain/rehearsal_session.dart';
import '../../sessions/presentation/providers/session_providers.dart';
import '../../settings/presentation/settings_screen.dart';

class HomeScreen extends StatelessWidget {
  static const Key settingsButtonKey = Key('home_settings_button');
  static const Key switchProfileButtonKey = Key('home_switch_profile_button');
  static const Key startPracticeButtonKey = Key('home_start_practice_button');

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
    return EnsureProviderScope(
      child: _HomeScreenBody(
        fallbackSpeakerName: speakerName,
        fallbackProfile: activeProfile,
        onStartPractice: onStartPractice,
      ),
    );
  }
}

class _HomeScreenBody extends ConsumerWidget {
  final String fallbackSpeakerName;
  final TargetProfile fallbackProfile;
  final VoidCallback? onStartPractice;

  const _HomeScreenBody({
    required this.fallbackSpeakerName,
    required this.fallbackProfile,
    required this.onStartPractice,
  });

  Color _speedAccentColor(double wpm, SpeechProfile profile) {
    if (wpm > profile.rushThreshold || wpm > profile.maxWpm) {
      return AppColors.paceRushRed;
    }
    if (wpm < profile.minWpm) {
      return AppColors.paceSlowBlue;
    }
    return AppColors.paceTargetGreen;
  }

  String _speedStatusLabel(double wpm, SpeechProfile profile) {
    if (wpm > profile.rushThreshold) return 'Rushing';
    if (wpm > profile.maxWpm) return 'Fast';
    if (wpm < profile.minWpm) return 'Slow';
    return 'In Zone';
  }

  String _formatSessionTimestamp(int timestampMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final month = months[dt.month - 1];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$month ${dt.day}, ${dt.year} • $hour12:$minute $period';
  }

  Future<bool> _confirmDeleteSession(BuildContext context) async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: colors.surfaceLevel1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: colors.inputBorder),
          ),
          title: Text(
            'Delete Session?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: colors.textHeading,
            ),
          ),
          content: Text(
            'This rehearsal run and its recorded telemetry points will be permanently removed.',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(color: colors.textMuted),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.paceRushRed,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  void _openProfileSwitcher(
    BuildContext context,
    SpeechProfile currentProfile,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProfileSwitcherSheet(currentProfileId: currentProfile.id),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final speakerAsync = ref.watch(speakerNameProvider);
    final activeProfileAsync = ref.watch(activeProfileProvider);
    final sessionsAsync = ref.watch(activeProfileSessionsProvider);

    final persistedName = speakerAsync.value?.trim() ?? '';
    final resolvedSpeakerName = persistedName.isNotEmpty
        ? persistedName
        : (fallbackSpeakerName.trim().isNotEmpty
            ? fallbackSpeakerName.trim()
            : 'Speaker');

    final SpeechProfile activeProfile = activeProfileAsync.value ??
        SpeechProfile.fromTargetProfile(fallbackProfile, isActive: true);

    final List<RehearsalSession> sessions = sessionsAsync.value ?? const [];

    final bool hasSessions = sessions.isNotEmpty;
    final double meanConsistency = hasSessions
        ? sessions.fold<double>(
              0.0,
              (sum, s) => sum + s.paceConsistencyScore,
            ) /
            sessions.length
        : 0.0;
    final double meanWpm = hasSessions
        ? sessions.fold<double>(0.0, (sum, s) => sum + s.averageWpm) /
            sessions.length
        : 0.0;
    final int totalPauses =
        sessions.fold<int>(0, (sum, s) => sum + s.pauseCount);

    final Color consistencyColor = !hasSessions
        ? colors.textMuted
        : (meanConsistency >= 75
            ? AppColors.paceTargetGreen
            : (meanConsistency >= 50
                ? AppColors.paceSlowBlue
                : AppColors.paceRushRed));
    final String consistencyPillLabel = !hasSessions
        ? 'No Runs'
        : (meanConsistency >= 75
            ? 'On Target'
            : (meanConsistency >= 50 ? 'Building' : 'Needs Focus'));

    final Color avgSpeedColor =
        !hasSessions ? colors.textHeading : _speedAccentColor(meanWpm, activeProfile);
    final String avgSpeedPillLabel =
        !hasSessions ? 'No Runs' : _speedStatusLabel(meanWpm, activeProfile);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: LayoutBuilder(
        builder: (context, _) {
          return SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 110.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.brandPrimary,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(28),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Home',
                                      style: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: -0.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Good day, $resolvedSpeakerName!',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white
                                            .withValues(alpha: 0.88),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Material(
                                color: Colors.white.withValues(alpha: 0.16),
                                shape: CircleBorder(
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.24),
                                  ),
                                ),
                                child: InkWell(
                                  key: HomeScreen.settingsButtonKey,
                                  customBorder: const CircleBorder(),
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => const SettingsScreen(),
                                      ),
                                    );
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Icon(
                                      Icons.settings_rounded,
                                      size: 20,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          IntrinsicHeight(
                            child: Row(
                              children: [
                                Expanded(
                                  child: _HeroStatCard(
                                    label: 'Pace Consistency',
                                    value: hasSessions
                                        ? '${meanConsistency.round()}%'
                                        : '--',
                                    valueColor: colors.textHeading,
                                    pillLabel: consistencyPillLabel,
                                    pillColor: hasSessions
                                        ? consistencyColor
                                        : colors.textMuted,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _HeroStatCard(
                                    label: 'Average Speed',
                                    value: hasSessions
                                        ? '${meanWpm.round()} WPM'
                                        : '--',
                                    valueColor: avgSpeedColor,
                                    pillLabel: avgSpeedPillLabel,
                                    pillColor: hasSessions
                                        ? avgSpeedColor
                                        : colors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildActiveProfileCard(context, activeProfile),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _SecondaryMetricTile(
                              icon: Icons.flag_rounded,
                              label: 'Practice Runs',
                              value:
                                  '${sessions.length} ${sessions.length == 1 ? 'Run' : 'Runs'}',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _SecondaryMetricTile(
                              icon: Icons.pause_circle_outline_rounded,
                              label: 'Intentional Pauses',
                              value:
                                  '$totalPauses ${totalPauses == 1 ? 'Pause' : 'Pauses'}',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Sessions for ${activeProfile.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.3,
                                color: colors.textHeading,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceLevel2,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${sessions.length}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: colors.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (sessions.isEmpty)
                        _buildEmptySessionsCard(colors, activeProfile)
                      else
                        ...sessions.map(
                          (session) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _buildSessionCard(
                              context: context,
                              ref: ref,
                              session: session,
                              profile: activeProfile,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildActiveProfileCard(
    BuildContext context,
    SpeechProfile activeProfile,
  ) {
    final colors = context.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACTIVE SPEECH PROFILE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: colors.brandPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      activeProfile.title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textHeading,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: HomeScreen.switchProfileButtonKey,
                onPressed: () => _openProfileSwitcher(context, activeProfile),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                label: const Text(
                  'Switch',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${activeProfile.wpmRangeLabel} • ${activeProfile.durationLabel} • Rush ${activeProfile.rushThresholdLabel}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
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
            height: 52,
            child: ElevatedButton(
              key: HomeScreen.startPracticeButtonKey,
              onPressed: onStartPractice ??
                  () {
                    Navigator.of(context).push(
                      MaterialPageRoute<HudSessionSummary>(
                        builder: (_) => HudScreen(
                          speechProfile: activeProfile,
                        ),
                      ),
                    );
                  },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Start Practice Session',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySessionsCard(
    UpstageColors colors,
    SpeechProfile activeProfile,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colors.brandPrimary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.mic_none_rounded,
              color: colors.brandPrimary,
              size: 22,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No sessions recorded yet',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colors.textHeading,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Start a practice session under ${activeProfile.title} to track your live WPM and pace consistency.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: colors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionCard({
    required BuildContext context,
    required WidgetRef ref,
    required RehearsalSession session,
    required SpeechProfile profile,
  }) {
    final colors = context.colors;
    final wpmColor = _speedAccentColor(session.averageWpm, profile);

    return Dismissible(
      key: ValueKey('session_${session.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmDeleteSession(context),
      onDismissed: (_) {
        ref.read(sessionRepositoryProvider).deleteSession(session.id);
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.paceRushRed.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: AppColors.paceRushRed,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.inputBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _formatSessionTimestamp(session.startTimestamp),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: wpmColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: wpmColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    '${session.averageWpm.round()} WPM',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: wpmColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey('delete_session_${session.id}'),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: colors.textMuted,
                  ),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Delete session',
                  onPressed: () async {
                    final confirmed = await _confirmDeleteSession(context);
                    if (confirmed) {
                      await ref
                          .read(sessionRepositoryProvider)
                          .deleteSession(session.id);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _SessionInlineMetric(
                  icon: Icons.timer_outlined,
                  text: session.formattedDuration,
                ),
                const SizedBox(width: 14),
                _SessionInlineMetric(
                  icon: Icons.pause_rounded,
                  text:
                      '${session.pauseCount} ${session.pauseCount == 1 ? 'pause' : 'pauses'}',
                ),
                const SizedBox(width: 14),
                _SessionInlineMetric(
                  icon: Icons.track_changes_rounded,
                  text: '${session.paceConsistencyScore.round()}% in zone',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final String pillLabel;
  final Color pillColor;

  const _HeroStatCard({
    required this.label,
    required this.value,
    required this.valueColor,
    required this.pillLabel,
    required this.pillColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.inputBorder.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                letterSpacing: -0.5,
                color: valueColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: pillColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              pillLabel,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: pillColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SecondaryMetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SecondaryMetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.brandPrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              size: 18,
              color: colors.brandPrimary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: colors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: colors.textHeading,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SessionInlineMetric extends StatelessWidget {
  final IconData icon;
  final String text;

  const _SessionInlineMetric({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.textMuted),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileSwitcherSheet extends ConsumerWidget {
  final String currentProfileId;

  const ProfileSwitcherSheet({
    super.key,
    required this.currentProfileId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final profilesAsync = ref.watch(profilesListProvider);
    final profiles = profilesAsync.value ?? const <SpeechProfile>[];
    final existingTitles =
        profiles.map((p) => p.title.toLowerCase()).toSet();
    final availablePresets = TargetProfile.presets
        .where((preset) => !existingTitles.contains(preset.title.toLowerCase()))
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: colors.inputBorder),
      ),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.inputBorder,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Switch Speech Profile',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: colors.textHeading,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Home stats and sessions automatically scope to your active profile.',
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ...profiles.map((profile) {
              final isSelected = profile.id == currentProfileId || profile.isActive;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: colors.surfaceLevel2,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await ref
                          .read(activeProfileProvider.notifier)
                          .setActiveProfile(profile.id);
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? colors.brandPrimary
                              : colors.inputBorder,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textHeading,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${profile.wpmRangeLabel} • ${profile.durationLabel} • Rush ${profile.rushThresholdLabel}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: colors.textMuted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isSelected)
                            Icon(
                              Icons.check_circle_rounded,
                              color: colors.brandPrimary,
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
            if (availablePresets.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'ADD PRESET PROFILE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: colors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: availablePresets.map((preset) {
                  return ActionChip(
                    backgroundColor: colors.surfaceLevel2,
                    side: BorderSide(color: colors.inputBorder),
                    avatar: Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: colors.brandPrimary,
                    ),
                    label: Text(
                      preset.title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    onPressed: () async {
                      await ref
                          .read(activeProfileProvider.notifier)
                          .createProfile(preset, setActive: true);
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
