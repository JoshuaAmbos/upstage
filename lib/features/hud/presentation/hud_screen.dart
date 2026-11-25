import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/providers/app_preferences_provider.dart';
import '../../../core/theme/hud_colors.dart';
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
  final int? inZonePercent;

  const HudSessionSummary({
    required this.profile,
    required this.elapsed,
    required this.finalWpm,
    required this.averageWpm,
    required this.peakWpm,
    required this.intentionalPauses,
    required this.inZonePercent,
  });
}

class HudScreen extends StatelessWidget {
  static const Key peripheralBorderKey = Key('hud_peripheral_border');
  static const Key wpmGaugeKey = Key('hud_wpm_gauge');
  static const Key stopButtonKey = Key('hud_stop_button');
  static const Key previewToggleKey = Key('hud_preview_toggle');

  final SpeechProfile? speechProfile;
  final TargetProfile? profile;
  final int? initialWpm;
  final Duration initialElapsed;
  final int initialPauseCount;
  final int? initialInZonePercent;
  final bool initialIsIntentionalPause;
  final bool autoTick;
  final bool enableLiveAudio;
  final bool? enableSimulationControls;
  final bool initiallyExpandSimulation;
  final ValueChanged<HudSessionSummary>? onStopSession;

  const HudScreen({
    super.key,
    this.speechProfile,
    this.profile,
    this.initialWpm,
    this.initialElapsed = Duration.zero,
    this.initialPauseCount = 0,
    this.initialInZonePercent,
    this.initialIsIntentionalPause = false,
    this.autoTick = true,
    this.enableLiveAudio = true,
    this.enableSimulationControls,
    this.initiallyExpandSimulation = false,
    this.onStopSession,
  });

  @override
  Widget build(BuildContext context) {
    final explicitProfile = speechProfile ??
        (profile != null
            ? SpeechProfile.fromTargetProfile(
                profile!,
                id: 'preview_${profile!.title.toLowerCase().replaceAll(' ', '_')}',
                isActive: true,
                createdAt: 0,
              )
            : null);

    final seed = HudSessionSeed(
      profile: explicitProfile,
      initialWpm: initialWpm,
      initialElapsed: initialElapsed,
      initialPauseCount: initialPauseCount,
      initialInZonePercent: initialInZonePercent,
      initialIsIntentionalPause: initialIsIntentionalPause,
      autoTick: autoTick,
      enableLiveAudio: enableLiveAudio,
    );

    return ProviderScope(
      overrides: [
        hudSessionSeedProvider.overrideWithValue(seed),
      ],
      child: _HudScreenContent(
        enableSimulationControls: enableSimulationControls,
        initiallyExpandSimulation: initiallyExpandSimulation,
        onStopSession: onStopSession,
      ),
    );
  }
}

class _HudScreenContent extends ConsumerStatefulWidget {
  final bool? enableSimulationControls;
  final bool initiallyExpandSimulation;
  final ValueChanged<HudSessionSummary>? onStopSession;

  const _HudScreenContent({
    required this.enableSimulationControls,
    required this.initiallyExpandSimulation,
    required this.onStopSession,
  });

  @override
  ConsumerState<_HudScreenContent> createState() => _HudScreenContentState();
}

class _HudScreenContentState extends ConsumerState<_HudScreenContent> {
  late bool _showSimPanel;
  bool _isStopping = false;

  @override
  void initState() {
    super.initState();
    _showSimPanel = widget.initiallyExpandSimulation;
  }

  bool get _canShowSimulation =>
      widget.enableSimulationControls ?? (kDebugMode || kIsWeb);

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
    if (telemetry.displayWpm > telemetry.profile.maxWpm) return 'SLOW DOWN';
    if (telemetry.displayWpm < telemetry.profile.minWpm) return 'SPEED UP';
    return 'TARGET ZONE';
  }

  Color _statusColor(TelemetryEngineState telemetry) {
    if (telemetry.isIntentionalPause) return AppColors.paceTargetGreen;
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
      fallbackWpm: telemetry.currentWpm,
    );

    return HudSessionSummary(
      profile: telemetry.profile.toTargetProfile(),
      elapsed: Duration(seconds: telemetry.elapsedSeconds),
      finalWpm: telemetry.displayWpm,
      averageWpm: stats.averageWpm.round(),
      peakWpm: telemetry.peakWpm.round(),
      intentionalPauses: telemetry.pauseCount,
      inZonePercent: telemetry.paceConsistencyScore?.round(),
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
      await controller.persistCompletedSession();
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
    final bodyColor =
        isDark ? AppColors.mutedSlateDark : AppColors.slate600;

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

  @override
  Widget build(BuildContext context) {
    ref.watch(themeModeProvider);
    final telemetry = ref.watch(telemetryEngineProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final scaffoldBg = isDark ? AppColors.darkLevel0 : AppColors.lightLevel0;
    final cardBg = isDark ? AppColors.darkLevel1 : AppColors.lightLevel1;
    final cardBorder =
        isDark ? AppColors.darkButtonBorder : AppColors.lightButtonBorder;
    final trackColor = isDark ? AppColors.darkLevel2 : AppColors.lightLevel2;
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    final timeReadout =
        '${_formatSeconds(telemetry.elapsedSeconds)} / ${_formatSeconds(telemetry.profile.targetDurationSeconds)}';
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
                final isCompact = constraints.maxHeight < 700;
                final gaugeTopSpacing = isCompact ? 14.0 : 24.0;
                final cardTopSpacing = isCompact ? 16.0 : 24.0;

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
                            isDark: isDark,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            cardBg: cardBg,
                            cardBorder: cardBorder,
                          ),
                          if (telemetry.isInitializingModel ||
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
                          SizedBox(height: cardTopSpacing),
                          Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 24),
                            child: _buildLiveStatsCard(
                              telemetry: telemetry,
                              isDark: isDark,
                              cardBg: cardBg,
                              cardBorder: cardBorder,
                              trackColor: trackColor,
                              primaryText: primaryText,
                              secondaryText: secondaryText,
                              timeReadout: timeReadout,
                              inZoneReadout: inZoneReadout,
                            ),
                          ),
                          if (_canShowSimulation && _showSimPanel) ...[
                            const SizedBox(height: 12),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: _buildSimulationControls(
                                telemetry: telemetry,
                                cardBg: cardBg,
                                cardBorder: cardBorder,
                                trackColor: trackColor,
                                primaryText: primaryText,
                                secondaryText: secondaryText,
                              ),
                            ),
                          ],
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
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
    required bool isDark,
    required Color primaryText,
    required Color secondaryText,
    required Color cardBg,
    required Color cardBorder,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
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
                              color:
                                  AppColors.paceRushRed.withValues(alpha: 0.55),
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
          ),
          if (_canShowSimulation)
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: HudScreen.previewToggleKey,
                onTap: () => setState(() => _showSimPanel = !_showSimPanel),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _showSimPanel
                        ? AppColors.brandPrimary.withValues(alpha: 0.16)
                        : cardBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _showSimPanel ? AppColors.brandPrimary : cardBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: _showSimPanel
                            ? AppColors.brandPrimary
                            : secondaryText,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Preview',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _showSimPanel ? primaryText : secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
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
    final statusColor = _statusColor(telemetry);
    final targetWpm =
        telemetry.isIntentionalPause ? 0.0 : telemetry.currentWpm;

    return SizedBox(
      key: HudScreen.wpmGaugeKey,
      width: 250,
      height: 250,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: targetWpm),
        duration: const Duration(milliseconds: 300),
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

  Widget _buildLiveStatsCard({
    required TelemetryEngineState telemetry,
    required bool isDark,
    required Color cardBg,
    required Color cardBorder,
    required Color trackColor,
    required Color primaryText,
    required Color secondaryText,
    required String timeReadout,
    required String inZoneReadout,
  }) {
    final statusColor = _statusColor(telemetry);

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

  Widget _buildSimulationControls({
    required TelemetryEngineState telemetry,
    required Color cardBg,
    required Color cardBorder,
    required Color trackColor,
    required Color primaryText,
    required Color secondaryText,
  }) {
    final profile = telemetry.profile;
    final slowSample = (profile.minWpm - 22).clamp(70, 300);
    final targetSample =
        ((profile.minWpm + profile.maxWpm) ~/ 2).clamp(70, 300);
    final rushSample = (profile.rushThreshold + 14).clamp(90, 300);
    final sliderMax = math.max(profile.rushThreshold + 45, 220).toDouble();
    final statusColor = _statusColor(telemetry);
    final controller = ref.read(telemetryEngineProvider.notifier);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SimPresetChip(
                label: 'Slow',
                isActive: !telemetry.isIntentionalPause &&
                    telemetry.displayWpm < profile.minWpm,
                activeColor: AppColors.paceSlowBlue,
                inactiveBg: trackColor,
                inactiveTextColor: secondaryText,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.applySimulatedPace(wpm: slowSample);
                },
              ),
              const SizedBox(width: 6),
              _SimPresetChip(
                label: 'Target',
                isActive: !telemetry.isIntentionalPause &&
                    telemetry.displayWpm >= profile.minWpm &&
                    telemetry.displayWpm <= profile.maxWpm,
                activeColor: AppColors.paceTargetGreen,
                inactiveBg: trackColor,
                inactiveTextColor: secondaryText,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.applySimulatedPace(wpm: targetSample);
                },
              ),
              const SizedBox(width: 6),
              _SimPresetChip(
                label: 'Pause',
                isActive: telemetry.isIntentionalPause,
                activeColor: AppColors.paceTargetGreen,
                inactiveBg: trackColor,
                inactiveTextColor: secondaryText,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.applySimulatedPace(
                    wpm: telemetry.displayWpm,
                    intentionalPause: true,
                  );
                },
              ),
              const SizedBox(width: 6),
              _SimPresetChip(
                label: 'Rush',
                isActive: !telemetry.isIntentionalPause &&
                    telemetry.displayWpm > profile.rushThreshold,
                activeColor: AppColors.paceRushRed,
                inactiveBg: trackColor,
                inactiveTextColor: secondaryText,
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.applySimulatedPace(wpm: rushSample);
                },
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              activeTrackColor: statusColor,
              inactiveTrackColor: trackColor,
              thumbColor: primaryText,
              overlayColor: statusColor.withValues(alpha: 0.16),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: telemetry.currentWpm.clamp(60.0, sliderMax),
              min: 60.0,
              max: sliderMax,
              onChanged: (value) {
                controller.applySimulatedPace(wpm: value.round());
              },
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
  final bool isPaused;
  final bool isAltPhase;

  const _LiveMicWaveformIndicator({
    required this.color,
    required this.pillBg,
    required this.isPaused,
    required this.isAltPhase,
  });

  @override
  Widget build(BuildContext context) {
    final List<double> heights = isPaused
        ? const [4, 4, 4, 4]
        : (isAltPhase ? const [6, 12, 8, 10] : const [10, 7, 13, 6]);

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
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeInOut,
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

class _SimPresetChip extends StatelessWidget {
  final String label;
  final bool isActive;
  final Color activeColor;
  final Color inactiveBg;
  final Color inactiveTextColor;
  final VoidCallback onTap;

  const _SimPresetChip({
    required this.label,
    required this.isActive,
    required this.activeColor,
    required this.inactiveBg,
    required this.inactiveTextColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isActive ? activeColor.withValues(alpha: 0.16) : inactiveBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isActive
                    ? activeColor.withValues(alpha: 0.65)
                    : Colors.transparent,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isActive ? activeColor : inactiveTextColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
