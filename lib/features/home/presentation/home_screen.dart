import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/models/target_preset.dart';
import '../../../core/models/user_avatar.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/plan_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/paywall_sheet.dart';
import '../../../core/widgets/pro_badge.dart';
import '../../../core/widgets/pulsing_hero_fab.dart';
import '../../../core/widgets/speaker_avatar.dart';
import '../../hud/presentation/hud_screen.dart';
import '../../me/presentation/widgets/avatar_picker_sheet.dart';
import '../../presets/domain/speech_preset.dart';
import '../../presets/presentation/providers/preset_providers.dart';
import '../../presets/presentation/widgets/preset_editor_sheet.dart';
import '../../sessions/domain/rehearsal_session.dart';
import '../../sessions/presentation/providers/session_providers.dart';
import '../../sessions/presentation/widgets/session_detail_sheet.dart';
import '../../settings/presentation/settings_screen.dart';

class HomeScreen extends StatelessWidget {
  static const Key settingsButtonKey = Key('home_settings_button');
  static const Key switchPresetButtonKey = Key('home_switch_preset_button');
  static const Key startPracticeButtonKey = Key('home_start_practice_button');
  static const Key viewAllRunsButtonKey = Key('home_view_all_runs_button');
  static const Key avgWpmCardKey = Key('home_avg_wpm_card');
  static const Key paceConsistencyCardKey = Key('home_pace_consistency_card');
  static const Key avatarButtonKey = Key('home_avatar_button');

  final String speakerName;
  final TargetPreset activePreset;
  final VoidCallback? onStartPractice;
  final VoidCallback? onOpenPresetsTab;

  const HomeScreen({
    super.key,
    this.speakerName = 'Speaker',
    this.activePreset = const TargetPreset(
      title: 'Capstone Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 10,
    ),
    this.onStartPractice,
    this.onOpenPresetsTab,
  });

  @override
  Widget build(BuildContext context) {
    return EnsureProviderScope(
      child: _HomeScreenBody(
        fallbackSpeakerName: speakerName,
        fallbackPreset: activePreset,
        onStartPractice: onStartPractice,
        onOpenPresetsTab: onOpenPresetsTab,
      ),
    );
  }
}

class _HomeScreenBody extends ConsumerWidget {
  final String fallbackSpeakerName;
  final TargetPreset fallbackPreset;
  final VoidCallback? onStartPractice;
  final VoidCallback? onOpenPresetsTab;

  const _HomeScreenBody({
    required this.fallbackSpeakerName,
    required this.fallbackPreset,
    required this.onStartPractice,
    this.onOpenPresetsTab,
  });

  Color _speedAccentColor(double wpm, SpeechPreset preset) {
    if (wpm > preset.rushThreshold || wpm > preset.maxWpm) {
      return AppColors.paceRushRed;
    }
    if (wpm < preset.minWpm) {
      return AppColors.paceSlowBlue;
    }
    return AppColors.paceTargetGreen;
  }

  String _timeOfDayGreeting(DateTime now) {
    if (now.hour < 12) return 'Good morning';
    if (now.hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatHeaderDate(DateTime now) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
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

  void _openPresetSwitcher(
    BuildContext context,
    SpeechPreset currentPreset,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PresetSwitcherSheet(currentPresetId: currentPreset.id),
    );
  }

  void _openAllRunsSheet(
    BuildContext context,
    SpeechPreset activePreset,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AllRunsSheet(
        activePreset: activePreset,
        formatTimestamp: _formatSessionTimestamp,
        speedAccentColor: _speedAccentColor,
        confirmDelete: _confirmDeleteSession,
      ),
    );
  }

  void _startSession(BuildContext context, SpeechPreset activePreset) {
    if (onStartPractice != null) {
      onStartPractice!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<HudSessionSummary>(
        builder: (_) => HudScreen(
          speechPreset: activePreset,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final speakerAsync = ref.watch(speakerNameProvider);
    final userAvatar = ref.watch(userAvatarProvider);
    final activePresetAsync = ref.watch(activePresetProvider);
    final sessionsAsync = ref.watch(activePresetSessionsProvider);

    final persistedName = speakerAsync.value?.trim() ?? '';
    final resolvedSpeakerName = persistedName.isNotEmpty
        ? persistedName
        : (fallbackSpeakerName.trim().isNotEmpty
            ? fallbackSpeakerName.trim()
            : 'Speaker');
    final speakerInitial = resolvedSpeakerName.isNotEmpty
        ? resolvedSpeakerName.characters.first.toUpperCase()
        : 'U';

    final SpeechPreset activePreset = activePresetAsync.value ??
        SpeechPreset.fromTargetPreset(fallbackPreset, isActive: true);

    final List<RehearsalSession> sessions = sessionsAsync.value ?? const [];
    final bool hasSessions = sessions.isNotEmpty;
    final double meanWpm = hasSessions
        ? sessions.fold<double>(0.0, (sum, s) => sum + s.averageWpm) /
            sessions.length
        : 0.0;
    final double meanConsistency = hasSessions
        ? sessions.fold<double>(
              0.0,
              (sum, s) => sum + s.paceConsistencyScore,
            ) /
            sessions.length
        : 0.0;
    final List<RehearsalSession> recentSessions = sessions.take(5).toList();
    final now = DateTime.now();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: colors.surfaceLevel0,
        child: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 108),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: _buildTopHeader(
                    context: context,
                    colors: colors,
                    userAvatar: userAvatar,
                    speakerInitial: speakerInitial,
                    greeting: _timeOfDayGreeting(now),
                    speakerName: resolvedSpeakerName,
                    dateLabel: _formatHeaderDate(now),
                  ),
                ),
                const SizedBox(height: 12),
                _buildHeroBanner(
                  context: context,
                  colors: colors,
                  activePreset: activePreset,
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildPresetStatsSection(
                    context: context,
                    colors: colors,
                    activePreset: activePreset,
                    sessions: sessions,
                    meanWpm: meanWpm,
                    meanConsistency: meanConsistency,
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildSessionsHeader(
                    context: context,
                    colors: colors,
                    activePreset: activePreset,
                    sessionCount: sessions.length,
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildGroupedSessionsList(
                    context: context,
                    ref: ref,
                    colors: colors,
                    sessions: recentSessions,
                    activePreset: activePreset,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader({
    required BuildContext context,
    required UpstageColors colors,
    required UserAvatar userAvatar,
    required String speakerInitial,
    required String greeting,
    required String speakerName,
    required String dateLabel,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            key: HomeScreen.avatarButtonKey,
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              showAvatarPickerSheet(
                context,
                fallbackInitial: speakerInitial,
              );
            },
            child: SpeakerAvatar(
              avatar: userAvatar,
              fallbackInitial: speakerInitial,
              radius: 21,
              backgroundColor: AppColors.brandPrimary.withValues(alpha: 0.14),
              foregroundColor: AppColors.brandPrimary,
              borderColor: colors.inputBorder,
              borderWidth: 1,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$greeting, $speakerName!',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.4,
                  color: colors.textHeading,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                dateLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 42,
          height: 42,
          child: Material(
            color: colors.surfaceLevel1,
            shape: const CircleBorder(),
            child: IconButton(
              key: HomeScreen.settingsButtonKey,
              tooltip: 'Settings',
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.settings_rounded,
                size: 20,
                color: colors.textPrimary,
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroBanner({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechPreset activePreset,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 44, bottom: 30),
            child: Material(
              color: AppColors.brandPrimary,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _openPresetSwitcher(context, activePreset),
                child: Container(
                  width: double.infinity,
                  height: 148,
                  padding: const EdgeInsets.fromLTRB(148, 16, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'ACTIVE SPEECH PRESET',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: Colors.white.withValues(alpha: 0.9),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        activePreset.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.3,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${activePreset.wpmRangeLabel} • ${activePreset.durationLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.94),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Material(
                        key: HomeScreen.switchPresetButtonKey,
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () =>
                              _openPresetSwitcher(context, activePreset),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.swap_horiz_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Change',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 4,
            top: 0,
            bottom: 30,
            child: IgnorePointer(
              child: Transform.flip(
                flipX: true,
                child: Image.asset(
                  AppAssets.speechGraphics,
                  width: 146,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  errorBuilder: (context, error, stackTrace) => SizedBox(
                    width: 146,
                    child: Center(
                      child: Icon(
                        Icons.record_voice_over_rounded,
                        size: 52,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 8,
            bottom: 0,
            child: PulsingHeroFab(
              buttonKey: HomeScreen.startPracticeButtonKey,
              icon: Icons.mic_rounded,
              tooltip: 'Start Session',
              ringBorderColor: colors.surfaceLevel0,
              onPressed: () => _startSession(context, activePreset),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetStatsSection({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechPreset activePreset,
    required List<RehearsalSession> sessions,
    required double meanWpm,
    required double meanConsistency,
  }) {
    final bool hasSessions = sessions.isNotEmpty;
    final bool hasSpokenData = hasSessions && meanWpm > 0;
    final Color wpmColor = hasSpokenData
        ? _speedAccentColor(meanWpm, activePreset)
        : colors.textMuted;
    final Color consistencyColor = !hasSpokenData
        ? colors.textMuted
        : (meanConsistency >= 75
            ? AppColors.paceTargetGreen
            : (meanConsistency >= 50
                ? AppColors.paceSlowBlue
                : AppColors.paceRushRed));

    void handleOpenTargets() {
      HapticFeedback.selectionClick();
      if (onOpenPresetsTab != null) {
        onOpenPresetsTab!();
      } else {
        showPresetEditorSheet(context, initialPreset: activePreset);
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(18),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _PresetStatColumn(
                cardKey: HomeScreen.avgWpmCardKey,
                label: 'Avg. Words-per-minute',
                value: hasSpokenData ? '${meanWpm.round()} WPM' : '-- WPM',
                valueColor: wpmColor,
                onTap: () {
                  if (hasSessions) {
                    _openAllRunsSheet(context, activePreset);
                  } else {
                    handleOpenTargets();
                  }
                },
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              color: colors.surfaceLevel2,
            ),
            Expanded(
              child: _PresetStatColumn(
                cardKey: HomeScreen.paceConsistencyCardKey,
                label: 'Pace Consistency %',
                value: hasSpokenData
                    ? '${meanConsistency.round()} %'
                    : '-- %',
                valueColor: consistencyColor,
                onTap: () {
                  if (hasSessions) {
                    HapticFeedback.selectionClick();
                    showSessionDetailSheet(
                      context: context,
                      session: sessions.first,
                      preset: activePreset,
                    );
                  } else {
                    handleOpenTargets();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSessionsHeader({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechPreset activePreset,
    required int sessionCount,
  }) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  'Sessions for ${activePreset.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                    color: colors.textHeading,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: const Key('home_sessions_count_pill'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: colors.brandPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$sessionCount',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colors.brandPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (sessionCount > 0) ...[
          const SizedBox(width: 8),
          TextButton(
            key: HomeScreen.viewAllRunsButtonKey,
            onPressed: () => _openAllRunsSheet(context, activePreset),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'View All',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.brandPrimary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildGroupedSessionsList({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required List<RehearsalSession> sessions,
    required SpeechPreset activePreset,
  }) {
    if (sessions.isEmpty) {
      return Material(
        color: colors.surfaceLevel1,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Row(
            children: [
              Icon(
                Icons.mic_none_rounded,
                size: 18,
                color: colors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No sessions recorded yet — tap the microphone button to start a practice run.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.35,
                    color: colors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: colors.surfaceLevel1,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < sessions.length; i++) ...[
            _buildSessionListRow(
              context: context,
              ref: ref,
              colors: colors,
              session: sessions[i],
              preset: activePreset,
            ),
            if (i < sessions.length - 1)
              Container(
                height: 1,
                color: colors.surfaceLevel2,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSessionListRow({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required RehearsalSession session,
    required SpeechPreset preset,
  }) {
    final bool hasPace = session.averageWpm > 0;
    final wpmColor = hasPace
        ? _speedAccentColor(session.averageWpm, preset)
        : colors.textMuted;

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
        color: AppColors.paceRushRed.withValues(alpha: 0.16),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: AppColors.paceRushRed,
        ),
      ),
      child: InkWell(
        onTap: () => showSessionDetailSheet(
          context: context,
          session: session,
          preset: preset,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 34,
                decoration: BoxDecoration(
                  color: wpmColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _formatSessionTimestamp(session.startTimestamp),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                              color: colors.textPrimary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (session.reflectionNotes != null &&
                            session.reflectionNotes!.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.notes_rounded,
                            size: 14,
                            color: colors.textMuted,
                          ),
                        ],
                      ],
                    ),
                  const SizedBox(height: 2),
                  Text(
                    '${session.formattedDuration} • ${session.paceConsistencyScore.round()}% in zone',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              constraints: const BoxConstraints(minWidth: 46),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surfaceLevel2,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hasPace ? '${session.averageWpm.round()}' : '--',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      color: wpmColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    'WPM',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colors.textMuted,
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _PresetStatColumn extends StatelessWidget {
  final Key? cardKey;
  final String label;
  final String value;
  final Color valueColor;
  final VoidCallback? onTap;

  const _PresetStatColumn({
    this.cardKey,
    required this.label,
    required this.value,
    required this.valueColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: cardKey,
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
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
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: colors.textMuted,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.4,
                    color: valueColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _AllRunsSheet extends ConsumerWidget {
  final SpeechPreset activePreset;
  final String Function(int timestampMs) formatTimestamp;
  final Color Function(double wpm, SpeechPreset preset) speedAccentColor;
  final Future<bool> Function(BuildContext context) confirmDelete;

  const _AllRunsSheet({
    required this.activePreset,
    required this.formatTimestamp,
    required this.speedAccentColor,
    required this.confirmDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final sessions =
        ref.watch(activePresetSessionsProvider).value ?? const [];
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.78;
    final bool hasLockedRuns =
        !isPro && sessions.length > PlanLimits.maxFreeVisibleSessions;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.surfaceLevel2,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Sessions for ${activePreset.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textHeading,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hasLockedRuns
                                ? '${PlanLimits.maxFreeVisibleSessions} of ${sessions.length} runs unlocked on Free'
                                : '${sessions.length} ${sessions.length == 1 ? 'run' : 'runs'} recorded',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textMuted,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        if (hasLockedRuns) ...[
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => showPaywallSheet(
                              context,
                              feature: ProFeature.unlimitedSessions,
                            ),
                            child: const ProBadge(
                              label: 'GO PRO',
                              showIcon: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    final isLocked = !isPro &&
                        index >= PlanLimits.maxFreeVisibleSessions;
                    final wpmColor =
                        speedAccentColor(session.averageWpm, activePreset);

                    return Material(
                      color: colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          if (isLocked) {
                            showPaywallSheet(
                              context,
                              feature: ProFeature.unlimitedSessions,
                            );
                            return;
                          }
                          showSessionDetailSheet(
                            context: context,
                            session: session,
                            preset: activePreset,
                          );
                        },
                        child: Opacity(
                          opacity: isLocked ? 0.68 : 1.0,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              formatTimestamp(
                                                session.startTimestamp,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: colors.textPrimary,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (session.reflectionNotes != null &&
                                              session.reflectionNotes!
                                                  .isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            Icon(
                                              Icons.notes_rounded,
                                              size: 14,
                                              color: colors.textMuted,
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${session.formattedDuration} • ${session.pauseCount} ${session.pauseCount == 1 ? 'pause' : 'pauses'} • ${session.paceConsistencyScore.round()}% in zone',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colors.textMuted,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (isLocked) ...[
                                  const ProBadge(),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    size: 17,
                                    color: colors.textMuted,
                                  ),
                                ] else ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: wpmColor.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${session.averageWpm.round()} WPM',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: wpmColor,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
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
                                      final confirmed =
                                          await confirmDelete(context);
                                      if (confirmed) {
                                        await ref
                                            .read(sessionRepositoryProvider)
                                            .deleteSession(session.id);
                                      }
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PresetSwitcherSheet extends ConsumerWidget {
  static const Key createCustomPresetChipKey =
      Key('switcher_create_custom_preset');

  final String currentPresetId;

  const PresetSwitcherSheet({
    super.key,
    required this.currentPresetId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isPro = ref.watch(isProProvider);
    final presetsAsync = ref.watch(presetsListProvider);
    final presets = presetsAsync.value ?? const <SpeechPreset>[];
    final bool isAtFreeLimit =
        !isPro && presets.length >= PlanLimits.maxFreePresets;
    final existingTitles =
        presets.map((p) => p.title.trim().toLowerCase()).toSet();
    final availablePresets = TargetPreset.presets
        .where((preset) => !existingTitles.contains(preset.title.toLowerCase()))
        .toList();
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.82;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Switch Speech Preset',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: colors.textHeading,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: PresetSwitcherSheet.createCustomPresetChipKey,
                      onPressed: () async {
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        if (isAtFreeLimit) {
                          final unlocked = await showPaywallSheet(
                            navigator.context,
                            feature: ProFeature.unlimitedPresets,
                          );
                          if (!unlocked || !navigator.mounted) return;
                        }
                        if (!navigator.mounted) return;
                        await showPresetEditorSheet(navigator.context);
                      },
                      icon: Icon(
                        isAtFreeLimit ? Icons.lock_outline_rounded : Icons.add_rounded,
                        size: 17,
                      ),
                      label: Text(isAtFreeLimit ? 'Pro Custom' : 'New Custom'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Home stats and sessions automatically scope to your active preset.',
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                ...presets.map((preset) {
                  final isSelected =
                      preset.id == currentPresetId || preset.isActive;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: isSelected
                          ? AppColors.brandPrimary.withValues(alpha: 0.12)
                          : colors.surfaceLevel2,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          await ref
                              .read(activePresetProvider.notifier)
                              .setActivePreset(preset.id);
                          if (context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      preset.title,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: colors.textHeading,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${preset.wpmRangeLabel} • ${preset.durationLabel} • Rush ${preset.rushThresholdLabel}',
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
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.brandPrimary,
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
                    'ADD STARTER PRESET',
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
                        side: BorderSide.none,
                        avatar: Icon(
                          isAtFreeLimit
                              ? Icons.lock_outline_rounded
                              : Icons.add_rounded,
                          size: 16,
                          color: isAtFreeLimit
                              ? colors.textMuted
                              : AppColors.brandPrimary,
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
                          if (isAtFreeLimit) {
                            final unlocked = await showPaywallSheet(
                              context,
                              feature: ProFeature.unlimitedPresets,
                            );
                            if (!unlocked || !context.mounted) return;
                          }
                          await ref
                              .read(activePresetProvider.notifier)
                              .createPreset(preset, setActive: true);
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
        ),
      ),
    );
  }
}
