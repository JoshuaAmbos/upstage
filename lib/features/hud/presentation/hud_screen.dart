import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/hud_colors.dart';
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

class HudScreen extends StatefulWidget {
  static const Key peripheralBorderKey = Key('hud_peripheral_border');
  static const Key wpmGaugeKey = Key('hud_wpm_gauge');
  static const Key stopButtonKey = Key('hud_stop_button');
  static const Key previewToggleKey = Key('hud_preview_toggle');

  final TargetProfile profile;
  final int? initialWpm;
  final Duration initialElapsed;
  final int initialPauseCount;
  final int? initialInZonePercent;
  final bool initialIsIntentionalPause;
  final bool autoTick;
  final bool? enableSimulationControls;
  final bool initiallyExpandSimulation;
  final ValueChanged<HudSessionSummary>? onStopSession;

  const HudScreen({
    super.key,
    this.profile = const TargetProfile(
      title: 'Capstone Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 10,
    ),
    this.initialWpm,
    this.initialElapsed = Duration.zero,
    this.initialPauseCount = 0,
    this.initialInZonePercent,
    this.initialIsIntentionalPause = false,
    this.autoTick = true,
    this.enableSimulationControls,
    this.initiallyExpandSimulation = false,
    this.onStopSession,
  });

  @override
  State<HudScreen> createState() => _HudScreenState();
}

class _HudScreenState extends State<HudScreen> {
  Timer? _sessionTimer;

  late int _currentWpm;
  late Duration _elapsed;
  late int _pauseCount;
  late int? _inZonePercent;
  late bool _isIntentionalPause;
  late bool _showSimPanel;

  bool _pulseDimmed = false;
  int _sampledSeconds = 0;
  int _inZoneSeconds = 0;
  int _wpmSum = 0;
  int _peakWpm = 0;

  @override
  void initState() {
    super.initState();
    _currentWpm = widget.initialWpm ??
        ((widget.profile.minWpm + widget.profile.maxWpm) ~/ 2);
    _elapsed = widget.initialElapsed;
    _pauseCount = widget.initialPauseCount;
    _inZonePercent = widget.initialInZonePercent;
    _isIntentionalPause = widget.initialIsIntentionalPause;
    _showSimPanel = widget.initiallyExpandSimulation;
    _peakWpm = _currentWpm;

    _enableWakelock();
    if (widget.autoTick) {
      _startSessionTimer();
    }
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    _disableWakelock();
    super.dispose();
  }

  void _enableWakelock() {
    try {
      WakelockPlus.enable().catchError((Object _) {});
    } catch (_) {}
  }

  void _disableWakelock() {
    try {
      WakelockPlus.disable().catchError((Object _) {});
    } catch (_) {}
  }

  void _startSessionTimer() {
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _elapsed += const Duration(seconds: 1);
        _pulseDimmed = !_pulseDimmed;

        if (!_isIntentionalPause && _currentWpm > 0) {
          _sampledSeconds += 1;
          _wpmSum += _currentWpm;
          _peakWpm = math.max(_peakWpm, _currentWpm);
          if (_currentWpm >= widget.profile.minWpm &&
              _currentWpm <= widget.profile.maxWpm) {
            _inZoneSeconds += 1;
          }
          _inZonePercent = ((_inZoneSeconds / _sampledSeconds) * 100).round();
        }
      });
    });
  }

  bool get _canShowSimulation =>
      widget.enableSimulationControls ?? kDebugMode;

  bool get _isRushing =>
      !_isIntentionalPause && _currentWpm > widget.profile.rushThreshold;

  Color get _peripheralBorderColor {
    if (_isIntentionalPause) {
      return AppColors.paceTargetGreen.withValues(alpha: 0.65);
    }
    if (_isRushing) {
      return AppColors.paceRushRed.withValues(alpha: 0.75);
    }
    return Colors.transparent;
  }

  String get _statusLabel {
    if (_isIntentionalPause) return 'PAUSE +1';
    if (_currentWpm > widget.profile.maxWpm) return 'SLOW DOWN';
    if (_currentWpm < widget.profile.minWpm) return 'SPEED UP';
    return 'TARGET ZONE';
  }

  Color get _statusColor {
    if (_isIntentionalPause) return AppColors.paceTargetGreen;
    if (_currentWpm > widget.profile.maxWpm) return AppColors.paceRushRed;
    if (_currentWpm < widget.profile.minWpm) return AppColors.paceSlowBlue;
    return AppColors.paceTargetGreen;
  }

  String _formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(0, 359999);
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _applySimulatedPace({
    required int wpm,
    bool intentionalPause = false,
  }) {
    HapticFeedback.selectionClick();
    setState(() {
      if (intentionalPause && !_isIntentionalPause) {
        _pauseCount += 1;
      }
      _isIntentionalPause = intentionalPause;
      _currentWpm = wpm;
      _peakWpm = math.max(_peakWpm, wpm);
      if (!intentionalPause && _inZonePercent == null) {
        _inZonePercent =
            (wpm >= widget.profile.minWpm && wpm <= widget.profile.maxWpm)
                ? 88
                : 64;
      }
    });
  }

  void _handleStop() {
    HapticFeedback.mediumImpact();
    _sessionTimer?.cancel();
    _disableWakelock();

    final avgWpm =
        _sampledSeconds > 0 ? (_wpmSum / _sampledSeconds).round() : _currentWpm;
    final summary = HudSessionSummary(
      profile: widget.profile,
      elapsed: _elapsed,
      finalWpm: _currentWpm,
      averageWpm: avgWpm,
      peakWpm: _peakWpm,
      intentionalPauses: _pauseCount,
      inZonePercent: _inZonePercent,
    );

    if (widget.onStopSession != null) {
      widget.onStopSession!(summary);
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(summary);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalTargetDuration =
        Duration(minutes: widget.profile.durationMinutes);
    final timeReadout =
        '${_formatDuration(_elapsed)} / ${_formatDuration(totalTargetDuration)}';
    final inZoneReadout =
        _inZonePercent == null ? '--%' : '$_inZonePercent%';

    return Theme(
      data: AppTheme.darkTheme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: AppColors.darkLevel0,
        ),
        child: AnimatedContainer(
          key: HudScreen.peripheralBorderKey,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          foregroundDecoration: BoxDecoration(
            border: Border.all(
              color: _peripheralBorderColor,
              width: 12,
            ),
          ),
          child: Scaffold(
            backgroundColor: AppColors.darkLevel0,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxHeight < 700;
                  final gaugeTopSpacing = isCompact ? 16.0 : 28.0;
                  final cardTopSpacing = isCompact ? 18.0 : 26.0;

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
                            _buildTopHeader(),
                            SizedBox(height: gaugeTopSpacing),
                            Center(child: _buildCentralGauge()),
                            SizedBox(height: cardTopSpacing),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: _buildLiveStatsCard(
                                timeReadout: timeReadout,
                                inZoneReadout: inZoneReadout,
                              ),
                            ),
                            if (_canShowSimulation && _showSimPanel) ...[
                              const SizedBox(height: 12),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 24),
                                child: _buildSimulationControls(),
                              ),
                            ],
                            const Spacer(),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(24, 16, 24, 24),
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
      ),
    );
  }

  Widget _buildTopHeader() {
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
                    const Flexible(
                      child: Text(
                        'Session',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.4,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 450),
                      opacity: _pulseDimmed ? 0.38 : 1.0,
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
                  widget.profile.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.mutedSlateDark,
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
                        ? AppColors.brandPrimary.withValues(alpha: 0.18)
                        : AppColors.darkLevel1,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _showSimPanel
                          ? AppColors.brandPrimary
                          : AppColors.darkButtonBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: _showSimPanel
                            ? AppColors.brandSecondary
                            : AppColors.mutedSlateDark,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Preview',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _showSimPanel
                              ? Colors.white
                              : AppColors.mutedSlateDark,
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

  Widget _buildCentralGauge() {
    final statusColor = _statusColor;
    final targetWpm = _isIntentionalPause ? 0.0 : _currentWpm.toDouble();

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
              minWpm: widget.profile.minWpm,
              maxWpm: widget.profile.maxWpm,
              rushThreshold: widget.profile.rushThreshold,
              activeColor: statusColor,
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
                  '$_currentWpm',
                  style: const TextStyle(
                    fontSize: 54,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                    letterSpacing: -1.5,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'WPM',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.mutedSlateDark,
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
                    _statusLabel,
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
    required String timeReadout,
    required String inZoneReadout,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.darkLevel1,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.darkButtonBorder,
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
                  'Target: ${widget.profile.minWpm}–${widget.profile.maxWpm} WPM',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimaryDark,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _LiveMicWaveformIndicator(
                color: _statusColor,
                isPaused: _isIntentionalPause,
                isAltPhase: _pulseDimmed,
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(
              height: 1,
              thickness: 1,
              color: AppColors.darkButtonBorder,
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
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: AppColors.darkButtonBorder.withValues(alpha: 0.65),
                ),
                Expanded(
                  flex: 4,
                  child: _MetricColumn(
                    label: 'Pauses',
                    value: '$_pauseCount',
                    sublabel: '2.0–3.5s',
                  ),
                ),
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: AppColors.darkButtonBorder.withValues(alpha: 0.65),
                ),
                Expanded(
                  flex: 3,
                  child: _MetricColumn(
                    label: 'In Zone',
                    value: inZoneReadout,
                    valueColor: _inZonePercent != null
                        ? AppColors.paceTargetGreen
                        : AppColors.textPrimaryDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimulationControls() {
    final slowSample = (widget.profile.minWpm - 22).clamp(70, 300);
    final targetSample =
        ((widget.profile.minWpm + widget.profile.maxWpm) ~/ 2).clamp(70, 300);
    final rushSample = (widget.profile.rushThreshold + 14).clamp(90, 300);
    final sliderMax =
        math.max(widget.profile.rushThreshold + 45, 220).toDouble();

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.darkLevel1,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.darkButtonBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SimPresetChip(
                label: 'Slow',
                isActive: !_isIntentionalPause &&
                    _currentWpm < widget.profile.minWpm,
                activeColor: AppColors.paceSlowBlue,
                onTap: () => _applySimulatedPace(wpm: slowSample),
              ),
              const SizedBox(width: 6),
              _SimPresetChip(
                label: 'Target',
                isActive: !_isIntentionalPause &&
                    _currentWpm >= widget.profile.minWpm &&
                    _currentWpm <= widget.profile.maxWpm,
                activeColor: AppColors.paceTargetGreen,
                onTap: () => _applySimulatedPace(wpm: targetSample),
              ),
              const SizedBox(width: 6),
              _SimPresetChip(
                label: 'Pause',
                isActive: _isIntentionalPause,
                activeColor: AppColors.paceTargetGreen,
                onTap: () => _applySimulatedPace(
                  wpm: _currentWpm,
                  intentionalPause: true,
                ),
              ),
              const SizedBox(width: 6),
              _SimPresetChip(
                label: 'Rush',
                isActive: _isRushing,
                activeColor: AppColors.paceRushRed,
                onTap: () => _applySimulatedPace(wpm: rushSample),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              activeTrackColor: _statusColor,
              inactiveTrackColor: AppColors.darkLevel2,
              thumbColor: Colors.white,
              overlayColor: _statusColor.withValues(alpha: 0.16),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: _currentWpm.toDouble().clamp(60.0, sliderMax),
              min: 60.0,
              max: sliderMax,
              onChanged: (value) {
                setState(() {
                  _isIntentionalPause = false;
                  _currentWpm = value.round();
                  _peakWpm = math.max(_peakWpm, _currentWpm);
                });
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

  const _MetricColumn({
    required this.label,
    required this.value,
    this.sublabel,
    this.valueColor,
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
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppColors.mutedSlateDark,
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
                  color: valueColor ?? AppColors.textPrimaryDark,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (sublabel != null) ...[
                const SizedBox(width: 4),
                Text(
                  sublabel!,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.slate600,
                    fontFeatures: [FontFeature.tabularFigures()],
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
  final bool isPaused;
  final bool isAltPhase;

  const _LiveMicWaveformIndicator({
    required this.color,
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
        color: AppColors.darkLevel2.withValues(alpha: 0.75),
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
  final VoidCallback onTap;

  const _SimPresetChip({
    required this.label,
    required this.isActive,
    required this.activeColor,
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
              color: isActive
                  ? activeColor.withValues(alpha: 0.18)
                  : AppColors.darkLevel2,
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
                  color: isActive ? activeColor : AppColors.textLabelDark,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
