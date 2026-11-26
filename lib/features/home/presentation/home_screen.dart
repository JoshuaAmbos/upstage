import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../hud/presentation/hud_screen.dart';
import '../../profiles/domain/speech_profile.dart';
import '../../profiles/presentation/providers/profile_providers.dart';
import '../../profiles/presentation/widgets/profile_editor_sheet.dart';
import '../../sessions/domain/rehearsal_session.dart';
import '../../sessions/presentation/providers/session_providers.dart';
import '../../settings/presentation/settings_screen.dart';

class HomeScreen extends StatelessWidget {
  static const Key settingsButtonKey = Key('home_settings_button');
  static const Key switchProfileButtonKey = Key('home_switch_profile_button');
  static const Key startPracticeButtonKey = Key('home_start_practice_button');
  static const Key viewAllRunsButtonKey = Key('home_view_all_runs_button');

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

  String _timeOfDayGreeting(DateTime now) {
    if (now.hour < 12) return 'Good morning';
    if (now.hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatHeaderDate(DateTime now) {
    const weekdays = [
      'MONDAY',
      'TUESDAY',
      'WEDNESDAY',
      'THURSDAY',
      'FRIDAY',
      'SATURDAY',
      'SUNDAY',
    ];
    const months = [
      'JANUARY',
      'FEBRUARY',
      'MARCH',
      'APRIL',
      'MAY',
      'JUNE',
      'JULY',
      'AUGUST',
      'SEPTEMBER',
      'OCTOBER',
      'NOVEMBER',
      'DECEMBER',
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

  void _openAllRunsSheet(
    BuildContext context,
    SpeechProfile activeProfile,
  ) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AllRunsSheet(
        activeProfile: activeProfile,
        formatTimestamp: _formatSessionTimestamp,
        speedAccentColor: _speedAccentColor,
        confirmDelete: _confirmDeleteSession,
      ),
    );
  }

  void _startSession(BuildContext context, SpeechProfile activeProfile) {
    if (onStartPractice != null) {
      onStartPractice!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<HudSessionSummary>(
        builder: (_) => HudScreen(
          speechProfile: activeProfile,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
    final List<RehearsalSession> recentSessions = sessions.take(5).toList();
    final now = DateTime.now();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: ColoredBox(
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
                    greeting: _timeOfDayGreeting(now),
                    speakerName: resolvedSpeakerName,
                    dateLabel: _formatHeaderDate(now),
                  ),
                ),
                const SizedBox(height: 12),
                _buildHeroBanner(
                  context: context,
                  colors: colors,
                  activeProfile: activeProfile,
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildSessionsHeader(
                    context: context,
                    colors: colors,
                    activeProfile: activeProfile,
                    hasSessions: sessions.isNotEmpty,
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
                    activeProfile: activeProfile,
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
    required String greeting,
    required String speakerName,
    required String dateLabel,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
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
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.9,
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
    required SpeechProfile activeProfile,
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
                onTap: () => _openProfileSwitcher(context, activeProfile),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 124),
                  padding: const EdgeInsets.fromLTRB(148, 18, 18, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'ACTIVE SPEECH PROFILE',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        activeProfile.title,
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
                        '${activeProfile.wpmRangeLabel} • ${activeProfile.durationLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.85),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Material(
                        key: HomeScreen.switchProfileButtonKey,
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () =>
                              _openProfileSwitcher(context, activeProfile),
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
            child: _PulsingMicFab(
              buttonKey: HomeScreen.startPracticeButtonKey,
              ringBorderColor: colors.surfaceLevel0,
              onPressed: () => _startSession(context, activeProfile),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionsHeader({
    required BuildContext context,
    required UpstageColors colors,
    required SpeechProfile activeProfile,
    required bool hasSessions,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Sessions for ${activeProfile.title}',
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
        if (hasSessions)
          TextButton(
            key: HomeScreen.viewAllRunsButtonKey,
            onPressed: () => _openAllRunsSheet(context, activeProfile),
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
    );
  }

  Widget _buildGroupedSessionsList({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required List<RehearsalSession> sessions,
    required SpeechProfile activeProfile,
  }) {
    if (sessions.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(
          color: colors.surfaceLevel1,
          borderRadius: BorderRadius.circular(16),
        ),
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
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: colors.surfaceLevel1,
        child: Column(
          children: [
            for (int i = 0; i < sessions.length; i++) ...[
              _buildSessionListRow(
                context: context,
                ref: ref,
                colors: colors,
                session: sessions[i],
                profile: activeProfile,
              ),
              if (i < sessions.length - 1)
                Container(
                  height: 1,
                  color: colors.surfaceLevel2,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSessionListRow({
    required BuildContext context,
    required WidgetRef ref,
    required UpstageColors colors,
    required RehearsalSession session,
    required SpeechProfile profile,
  }) {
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
        color: AppColors.paceRushRed.withValues(alpha: 0.16),
        child: const Icon(
          Icons.delete_outline_rounded,
          color: AppColors.paceRushRed,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatSessionTimestamp(session.startTimestamp),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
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
                    '${session.averageWpm.round()}',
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
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: colors.textMuted,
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

class _PulsingMicFab extends StatefulWidget {
  final Key buttonKey;
  final Color ringBorderColor;
  final VoidCallback onPressed;

  const _PulsingMicFab({
    required this.buttonKey,
    required this.ringBorderColor,
    required this.onPressed,
  });

  @override
  State<_PulsingMicFab> createState() => _PulsingMicFabState();
}

class _PulsingMicFabState extends State<_PulsingMicFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;
  late final Animation<double> _buttonBreath;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();

    _pulseScale = Tween<double>(begin: 1.0, end: 1.44).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );
    _pulseOpacity = Tween<double>(begin: 0.45, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOut,
      ),
    );
    _buttonBreath = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.06)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.06, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return Transform.scale(
                  scale: _pulseScale.value,
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.brandPrimary
                          .withValues(alpha: _pulseOpacity.value),
                    ),
                  ),
                );
              },
            ),
          ),
          ScaleTransition(
            scale: _buttonBreath,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.brandPrimary,
                border: Border.all(
                  color: widget.ringBorderColor,
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brandPrimary.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: IconButton(
                  key: widget.buttonKey,
                  tooltip: 'Start Session',
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.mic_rounded,
                    size: 25,
                    color: Colors.white,
                  ),
                  onPressed: widget.onPressed,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllRunsSheet extends ConsumerWidget {
  final SpeechProfile activeProfile;
  final String Function(int timestampMs) formatTimestamp;
  final Color Function(double wpm, SpeechProfile profile) speedAccentColor;
  final Future<bool> Function(BuildContext context) confirmDelete;

  const _AllRunsSheet({
    required this.activeProfile,
    required this.formatTimestamp,
    required this.speedAccentColor,
    required this.confirmDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final sessions =
        ref.watch(activeProfileSessionsProvider).value ?? const [];
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.78;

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
                      'Sessions for ${activeProfile.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textHeading,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${sessions.length} ${sessions.length == 1 ? 'run' : 'runs'} recorded',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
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
                    final wpmColor =
                        speedAccentColor(session.averageWpm, activeProfile);

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceLevel2,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  formatTimestamp(session.startTimestamp),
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
                              final confirmed = await confirmDelete(context);
                              if (confirmed) {
                                await ref
                                    .read(sessionRepositoryProvider)
                                    .deleteSession(session.id);
                              }
                            },
                          ),
                        ],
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

class ProfileSwitcherSheet extends ConsumerWidget {
  static const Key createCustomProfileChipKey =
      Key('switcher_create_custom_profile');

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
        profiles.map((p) => p.title.trim().toLowerCase()).toSet();
    final availablePresets = TargetProfile.presets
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
                        'Switch Speech Profile',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: colors.textHeading,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: ProfileSwitcherSheet.createCustomProfileChipKey,
                      onPressed: () async {
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        await showProfileEditorSheet(navigator.context);
                      },
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('New Custom'),
                    ),
                  ],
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
                  final isSelected =
                      profile.id == currentProfileId || profile.isActive;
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
                              .read(activeProfileProvider.notifier)
                              .setActiveProfile(profile.id);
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
                        side: BorderSide.none,
                        avatar: const Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: AppColors.brandPrimary,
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
        ),
      ),
    );
  }
}
