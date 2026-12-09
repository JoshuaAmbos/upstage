import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/models/user_avatar.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/providers/plan_provider.dart';
import '../../../core/theme/hud_colors.dart';
import '../../../core/widgets/speaker_avatar.dart';
import '../../profiles/domain/speech_profile.dart';
import '../domain/telemetry_calculator.dart';
import 'controllers/telemetry_engine_controller.dart';
import 'widgets/tachometer_painter.dart';

@immutable
class HudSessionSummary {
  final TargetProfile profile;
  final Duration elapsed;
  final int finalWpm;
  final int averageWpm;
  final int peakWpm;
  final int intentionalPauses;
  final int totalWords;
  final int? inZonePercent;
  final String transcript;

  const HudSessionSummary({
    required this.profile,
    required this.elapsed,
    required this.finalWpm,
    required this.averageWpm,
    required this.peakWpm,
    required this.intentionalPauses,
    required this.totalWords,
    required this.inZonePercent,
    required this.transcript,
  });
}

class HudScreen extends StatelessWidget {
  static const Key peripheralBorderKey = Key('hud_peripheral_border');
  static const Key wpmGaugeKey = Key('hud_wpm_gauge');
  static const Key transcriptBoxKey = Key('hud_live_transcript_box');
  static const Key transcriptAvatarKey = Key('hud_transcript_avatar');
  static const Key stopButtonKey = Key('hud_stop_button');

  final SpeechProfile? speechProfile;
  final TargetProfile? profile;
  final bool autoTick;
  final ValueChanged<HudSessionSummary>? onStopSession;

  const HudScreen({
    super.key,
    this.speechProfile,
    this.profile,
    this.autoTick = true,
    this.onStopSession,
  });

  @override
  Widget build(BuildContext context) {
    final explicitProfile = speechProfile ??
        (profile != null
            ? SpeechProfile.fromTargetProfile(
                profile!,
                id: 'profile_${profile!.title.toLowerCase().replaceAll(' ', '_')}',
                isActive: true,
                createdAt: 0,
              )
            : null);

    final seed = HudSessionSeed(
      profile: explicitProfile,
      autoTick: autoTick,
    );

    return ProviderScope(
      overrides: [
        hudSessionSeedProvider.overrideWithValue(seed),
      ],
      child: _HudScreenContent(
        onStopSession: onStopSession,
      ),
    );
  }
}

class _HudScreenContent extends ConsumerStatefulWidget {
  final ValueChanged<HudSessionSummary>? onStopSession;

  const _HudScreenContent({
    required this.onStopSession,
  });

  @override
  ConsumerState<_HudScreenContent> createState() => _HudScreenContentState();
}

class _HudScreenContentState extends ConsumerState<_HudScreenContent> {
  final ScrollController _transcriptScrollController = ScrollController();
  bool _isStopping = false;
  bool _isTranscriptHidden = false;

  @override
  void dispose() {
    _transcriptScrollController.dispose();
    super.dispose();
  }

  void _scrollTranscriptToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_transcriptScrollController.hasClients) return;
      final maxExtent = _transcriptScrollController.position.maxScrollExtent;
      if (maxExtent > 0) {
        _transcriptScrollController.animateTo(
          maxExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Color _peripheralBorderColor(TelemetryEngineState telemetry) {
    if (telemetry.isIntentionalPause) {
      return AppColors.paceTargetGreen.withValues(alpha: 0.65);
    }
    if (telemetry.currentWpm > telemetry.profile.rushThreshold) {
      return AppColors.paceRushRed.withValues(alpha: 0.75);
    }
    return Colors.transparent;
  }

  String _statusLabel(TelemetryEngineState telemetry) {
    if (telemetry.isIntentionalPause) return 'PAUSE +1';
    if (telemetry.totalWords == 0 && telemetry.displayWpm == 0) {
      return 'LISTENING';
    }
    if (telemetry.displayWpm > telemetry.profile.maxWpm) return 'SLOW DOWN';
    if (telemetry.displayWpm < telemetry.profile.minWpm) return 'SPEED UP';
    return 'TARGET ZONE';
  }

  Color _statusColor(TelemetryEngineState telemetry, Color neutralAccent) {
    if (telemetry.isIntentionalPause) return AppColors.paceTargetGreen;
    if (telemetry.totalWords == 0 && telemetry.displayWpm == 0) {
      return neutralAccent;
    }
    if (telemetry.displayWpm > telemetry.profile.maxWpm) {
      return AppColors.paceRushRed;
    }
    if (telemetry.displayWpm < telemetry.profile.minWpm) {
      return AppColors.paceSlowBlue;
    }
    return AppColors.paceTargetGreen;
  }

  String _formatSeconds(int seconds) {
    final clamped = seconds.clamp(0, 359999);
    final mins = (clamped ~/ 60).toString().padLeft(2, '0');
    final secs = (clamped % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  HudSessionSummary _buildSummary(TelemetryEngineState telemetry) {
    final stats = TelemetryCalculator.computeSessionStats(
      points: telemetry.telemetryPoints,
      profile: telemetry.profile,
      totalWords: telemetry.totalWords,
      elapsedSeconds: telemetry.elapsedSeconds,
      fallbackWpm: telemetry.smoothedWpm,
    );

    return HudSessionSummary(
      profile: telemetry.profile.toTargetProfile(),
      elapsed: Duration(seconds: telemetry.elapsedSeconds),
      finalWpm: telemetry.displayWpm,
      averageWpm: stats.averageWpm.round(),
      peakWpm: telemetry.peakWpm.round(),
      intentionalPauses: telemetry.pauseCount,
      totalWords: telemetry.totalWords,
      inZonePercent: telemetry.paceConsistencyScore?.round(),
      transcript: telemetry.liveTranscript,
    );
  }

  Future<void> _handleStop() async {
    if (_isStopping) return;
    _isStopping = true;
    HapticFeedback.mediumImpact();

    final controller = ref.read(telemetryEngineProvider.notifier);
    await controller.haltCapture();
    if (!mounted) return;

    final telemetry = ref.read(telemetryEngineProvider);
    final summary = _buildSummary(telemetry);

    if (widget.onStopSession != null) {
      widget.onStopSession!(summary);
      _isStopping = false;
      return;
    }

    bool shouldSave = true;
    if (telemetry.elapsedSeconds < 10) {
      final decision = await _showShortSessionDialog();
      if (!mounted) return;
      if (decision == null) {
        _isStopping = false;
        return;
      }
      shouldSave = decision;
    }

    if (shouldSave) {
      final reflectionNotes = await _showReflectionNotesSheet();
      if (!mounted) return;
      await controller.persistCompletedSession(
        reflectionNotes: reflectionNotes,
        transcript: telemetry.liveTranscript.isNotEmpty
            ? telemetry.liveTranscript
            : null,
      );
    }

    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(summary);
    } else {
      _isStopping = false;
    }
  }

  Future<bool?> _showShortSessionDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = isDark ? AppColors.darkLevel1 : AppColors.lightLevel1;
    final borderColor =
        isDark ? AppColors.darkButtonBorder : AppColors.lightButtonBorder;
    final titleColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final bodyColor = isDark ? AppColors.mutedSlateDark : AppColors.slate600;

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: dialogBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: borderColor),
          ),
          title: Text(
            'Short Practice Run',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: titleColor,
            ),
          ),
          content: Text(
            'Session was under 10 seconds. Save or discard run?',
            style: TextStyle(
              fontSize: 14.5,
              height: 1.4,
              color: bodyColor,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                'Discard',
                style: TextStyle(
                  color: AppColors.paceRushRed,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.brandPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Future<String?> _showReflectionNotesSheet() {
    return showModalBottomSheet<String?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ReflectionNotesSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(themeModeProvider);
    ref.listen<String>(
      telemetryEngineProvider.select((s) => s.liveTranscript),
      (previous, next) {
        if (next.isNotEmpty && next != previous) {
          _scrollTranscriptToBottom();
        }
      },
    );

    final telemetry = ref.watch(telemetryEngineProvider);
    final userAvatar = ref.watch(userAvatarProvider);
    final speakerName = ref.watch(speakerNameProvider).value?.trim() ?? '';
    final speakerInitial =
        speakerName.isNotEmpty ? speakerName.characters.first.toUpperCase() : 'U';
    final darkStageHud = ref.watch(effectiveDarkStageHudProvider);
    final isDark =
        darkStageHud || Theme.of(context).brightness == Brightness.dark;

    final scaffoldBg = isDark ? AppColors.darkLevel0 : AppColors.lightLevel0;
    final cardBg = isDark ? AppColors.darkLevel1 : AppColors.lightLevel1;
    final cardBorder =
        isDark ? AppColors.darkButtonBorder : AppColors.lightButtonBorder;
    final trackColor = isDark ? AppColors.darkLevel2 : AppColors.lightLevel2;
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    final timeReadout = telemetry.profile.isOpenEnded
        ? _formatSeconds(telemetry.elapsedSeconds)
        : '${_formatSeconds(telemetry.elapsedSeconds)} / ${_formatSeconds(telemetry.profile.targetDurationSeconds)}';
    final inZoneReadout = telemetry.paceConsistencyScore == null
        ? '--%'
        : '${telemetry.paceConsistencyScore!.round()}%';

    final overlayStyle =
        (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: scaffoldBg,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: AnimatedContainer(
        key: HudScreen.peripheralBorderKey,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        foregroundDecoration: BoxDecoration(
          border: Border.all(
            color: _peripheralBorderColor(telemetry),
            width: 12,
          ),
        ),
        child: Scaffold(
          backgroundColor: scaffoldBg,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxHeight < 720;
                final gaugeTopSpacing = isCompact ? 10.0 : 18.0;
                final sectionSpacing = isCompact ? 10.0 : 14.0;

                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildTopHeader(
                            telemetry: telemetry,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                          ),
                          if (!telemetry.isInitializingModel &&
                              telemetry.statusBannerText != null) ...[
                            const SizedBox(height: 10),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: _buildStatusBanner(
                                telemetry: telemetry,
                                cardBg: cardBg,
                                cardBorder: cardBorder,
                                secondaryText: secondaryText,
                              ),
                            ),
                          ],
                          if (telemetry.permissionDenied) ...[
                            const SizedBox(height: 12),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: _buildPermissionAlert(
                                cardBg: cardBg,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                              ),
                            ),
                          ],
                          SizedBox(height: gaugeTopSpacing),
                          Center(
                            child: _buildCentralGauge(
                              telemetry: telemetry,
                              isDark: isDark,
                              trackColor: trackColor,
                              cardBorder: cardBorder,
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                            ),
                          ),
                          SizedBox(height: sectionSpacing),
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 24),
                            child: _buildLiveTranscriptBox(
                              telemetry: telemetry,
                              userAvatar: userAvatar,
                              speakerInitial: speakerInitial,
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                            ),
                          ),
                          SizedBox(height: sectionSpacing),
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 24),
                            child: _buildLiveStatsCard(
                              telemetry: telemetry,
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              trackColor: trackColor,
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                              timeReadout: timeReadout,
                              inZoneReadout: inZoneReadout,
                            ),
                          ),
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                            child: SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: ElevatedButton(
                                key: HudScreen.stopButtonKey,
                                onPressed: _handleStop,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.brandPrimary,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Text(
                                  'Stop',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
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
        ),
      ),
    );
  }

  Widget _buildTopHeader({
    required TelemetryEngineState telemetry,
    required Color primaryText,
    required Color secondaryText,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  'Session',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.4,
                    color: primaryText,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 450),
                opacity: telemetry.pulseAltPhase ? 0.38 : 1.0,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.paceRushRed,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.paceRushRed.withValues(alpha: 0.55),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            telemetry.profile.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner({
    required TelemetryEngineState telemetry,
    required Color cardBg,
    required Color cardBorder,
    required Color secondaryText,
  }) {
    final message = telemetry.isInitializingModel
        ? 'Preparing speech model...'
        : (telemetry.statusBannerText ?? '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder),
      ),
      child: Row(
        children: [
          if (telemetry.isInitializingModel) ...[
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.brandPrimary,
              ),
            ),
            const SizedBox(width: 10),
          ] else ...[
            const Icon(
              Icons.info_outline_rounded,
              size: 15,
              color: AppColors.brandPrimary,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: secondaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionAlert({
    required Color cardBg,
    required Color primaryText,
    required Color secondaryText,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.paceRushRed.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.mic_off_rounded,
                size: 18,
                color: AppColors.paceRushRed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Microphone Permission Required',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Allow microphone access so Upstage can measure your live speaking pace offline.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: secondaryText,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => ref
                    .read(telemetryEngineProvider.notifier)
                    .retryMicrophonePermission(),
                child: const Text('Retry'),
              ),
              TextButton(
                onPressed: () => ref
                    .read(telemetryEngineProvider.notifier)
                    .openMicrophoneSettings(),
                child: const Text('Open Settings'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCentralGauge({
    required TelemetryEngineState telemetry,
    required bool isDark,
    required Color trackColor,
    required Color cardBorder,
    required Color primaryText,
    required Color secondaryText,
  }) {
    final statusColor = _statusColor(telemetry, AppColors.brandPrimary);

    return SizedBox(
      key: HudScreen.wpmGaugeKey,
      width: 250,
      height: 250,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: telemetry.currentWpm),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        builder: (context, animatedWpm, child) {
          return CustomPaint(
            painter: TachometerPainter(
              wpm: animatedWpm,
              minWpm: telemetry.profile.minWpm,
              maxWpm: telemetry.profile.maxWpm,
              rushThreshold: telemetry.profile.rushThreshold,
              activeColor: statusColor,
              trackColor: trackColor,
              needleColor: primaryText,
              innerGuideColor: isDark
                  ? trackColor.withValues(alpha: 0.55)
                  : cardBorder.withValues(alpha: 0.7),
            ),
            child: child,
          );
        },
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${telemetry.displayWpm}',
                  style: TextStyle(
                    fontSize: 54,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                    letterSpacing: -1.5,
                    color: primaryText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'WPM',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: secondaryText,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.42),
                    ),
                  ),
                  child: Text(
                    _statusLabel(telemetry),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveTranscriptBox({
    required TelemetryEngineState telemetry,
    required UserAvatar userAvatar,
    required String speakerInitial,
    required Color cardBg,
    required Color cardBorder,
    required Color primaryText,
    required Color secondaryText,
  }) {
    final bool hasTranscript = telemetry.liveTranscript.isNotEmpty;
    final Color statusAccent = _statusColor(telemetry, AppColors.brandPrimary);
    final Color ringColor = statusAccent.withValues(alpha: 0.78);
    final double voiceLevel =
        telemetry.isRecording && !telemetry.isIntentionalPause
            ? telemetry.voiceRmsLevel.clamp(0.0, 1.0)
            : 0.0;
    final bool isSpeaking =
        voiceLevel > 0.08 || (telemetry.currentWpm > 0 && !telemetry.isIntentionalPause);

    return Container(
      key: HudScreen.transcriptBoxKey,
      width: double.infinity,
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cardBorder, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Tooltip(
            message: _isTranscriptHidden
                ? 'Show live transcript'
                : 'Hide live transcript',
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _isTranscriptHidden = !_isTranscriptHidden);
                },
                child: AnimatedScale(
                  scale: isSpeaking && telemetry.pulseAltPhase ? 1.06 : 1.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: isSpeaking
                          ? [
                              BoxShadow(
                                color: statusAccent.withValues(alpha: 0.34),
                                blurRadius: 8 + (voiceLevel * 6),
                                spreadRadius: 1,
                              ),
                            ]
                          : const [],
                    ),
                    child: SpeakerAvatar(
                      key: HudScreen.transcriptAvatarKey,
                      avatar: userAvatar,
                      fallbackInitial: speakerInitial,
                      radius: 22,
                      backgroundColor:
                          AppColors.brandPrimary.withValues(alpha: 0.16),
                      foregroundColor: AppColors.brandPrimary,
                      borderColor: ringColor,
                      borderWidth: isSpeaking ? 2.25 : 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'LIVE TRANSCRIPT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: AppColors.brandPrimary,
                        ),
                      ),
                    ),
                    if (_isTranscriptHidden) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.visibility_off_rounded,
                        size: 12,
                        color: secondaryText,
                      ),
                    ],
                    if (telemetry.totalWords > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${telemetry.totalWords} ${telemetry.totalWords == 1 ? 'word' : 'words'}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: secondaryText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Expanded(
                  child: _isTranscriptHidden
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Transcript hidden • Tap avatar to show',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontStyle: FontStyle.italic,
                              color: secondaryText.withValues(alpha: 0.85),
                            ),
                          ),
                        )
                      : hasTranscript
                      ? SingleChildScrollView(
                          controller: _transcriptScrollController,
                          physics: const ClampingScrollPhysics(),
                          child: Text(
                            telemetry.liveTranscript,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                              color: primaryText,
                            ),
                          ),
                        )
                      : telemetry.isInitializingModel
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: AppColors.brandPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      'Initializing speech engine...',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontStyle: FontStyle.italic,
                                        color: secondaryText.withValues(
                                          alpha: 0.9,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Start speaking to see live transcript...',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontStyle: FontStyle.italic,
                                  color: secondaryText.withValues(alpha: 0.85),
                                ),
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

  Widget _buildLiveStatsCard({
    required TelemetryEngineState telemetry,
    required Color cardBg,
    required Color cardBorder,
    required Color trackColor,
    required Color primaryText,
    required Color secondaryText,
    required String timeReadout,
    required String inZoneReadout,
  }) {
    final statusColor = _statusColor(telemetry, AppColors.brandPrimary);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: cardBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Target: ${telemetry.profile.minWpm}–${telemetry.profile.maxWpm} WPM',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: primaryText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _LiveMicWaveformIndicator(
                color: statusColor,
                pillBg: trackColor,
                rmsLevel: telemetry.voiceRmsLevel,
                isPaused: telemetry.isIntentionalPause,
                isAltPhase: telemetry.pulseAltPhase,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(
              height: 1,
              thickness: 1,
              color: cardBorder,
            ),
          ),
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: _MetricColumn(
                    label: 'Time',
                    value: timeReadout,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: cardBorder.withValues(alpha: 0.7),
                ),
                Expanded(
                  flex: 4,
                  child: _MetricColumn(
                    label: 'Pauses',
                    value: '${telemetry.pauseCount}',
                    sublabel: '2.0–3.5s',
                    primaryText: primaryText,
                    secondaryText: secondaryText,
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: cardBorder.withValues(alpha: 0.7),
                ),
                Expanded(
                  flex: 3,
                  child: _MetricColumn(
                    label: 'In Zone',
                    value: inZoneReadout,
                    valueColor: telemetry.paceConsistencyScore != null
                        ? AppColors.paceTargetGreen
                        : primaryText,
                    primaryText: primaryText,
                    secondaryText: secondaryText,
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

class _MetricColumn extends StatelessWidget {
  final String label;
  final String value;
  final String? sublabel;
  final Color? valueColor;
  final Color primaryText;
  final Color secondaryText;

  const _MetricColumn({
    required this.label,
    required this.value,
    this.sublabel,
    this.valueColor,
    required this.primaryText,
    required this.secondaryText,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: secondaryText,
            ),
          ),
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? primaryText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (sublabel != null) ...[
                const SizedBox(width: 4),
                Text(
                  sublabel!,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: secondaryText.withValues(alpha: 0.8),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LiveMicWaveformIndicator extends StatelessWidget {
  final Color color;
  final Color pillBg;
  final double rmsLevel;
  final bool isPaused;
  final bool isAltPhase;

  const _LiveMicWaveformIndicator({
    required this.color,
    required this.pillBg,
    required this.rmsLevel,
    required this.isPaused,
    required this.isAltPhase,
  });

  @override
  Widget build(BuildContext context) {
    final double gain = (rmsLevel * 8.0).clamp(0.0, 1.0);
    final List<double> heights = isPaused
        ? const [4, 4, 4, 4]
        : (gain > 0.05
            ? [
                4.0 + 7.0 * gain,
                5.0 + 9.0 * gain,
                4.0 + 8.0 * gain,
                4.0 + 6.0 * gain,
              ]
            : (isAltPhase ? const [5, 7, 6, 5] : const [6, 5, 7, 5]));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPaused ? Icons.graphic_eq_rounded : Icons.mic_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          SizedBox(
            height: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: List.generate(heights.length, (index) {
                return Padding(
                  padding: EdgeInsets.only(left: index == 0 ? 0 : 2),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    width: 2.5,
                    height: heights[index],
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReflectionNotesSheet extends StatefulWidget {
  const _ReflectionNotesSheet();

  @override
  State<_ReflectionNotesSheet> createState() => _ReflectionNotesSheetState();
}

class _ReflectionNotesSheetState extends State<_ReflectionNotesSheet> {
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.darkLevel1 : AppColors.lightLevel1;
    final borderColor =
        isDark ? AppColors.darkButtonBorder : AppColors.lightButtonBorder;
    final titleColor = isDark ? Colors.white : AppColors.textPrimaryLight;
    final bodyColor = isDark ? AppColors.mutedSlateDark : AppColors.slate600;
    final fieldFill = isDark ? AppColors.darkLevel0 : AppColors.lightLevel0;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 16, 24, 24 + bottomInset),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: borderColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Session Reflection',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Add optional notes about your pacing, transitions, or areas to refine.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: bodyColor,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notesController,
                maxLines: 4,
                minLines: 3,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: titleColor, fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: 'How did this rehearsal feel? (Optional)',
                  hintStyle: TextStyle(color: bodyColor.withValues(alpha: 0.7)),
                  filled: true,
                  fillColor: fieldFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.brandPrimary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(null),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: bodyColor,
                        side: BorderSide(color: borderColor),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Skip',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        final trimmed = _notesController.text.trim();
                        Navigator.of(context).pop(
                          trimmed.isEmpty ? null : trimmed,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandPrimary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Save Session',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
