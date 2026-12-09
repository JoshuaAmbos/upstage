import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/theme/hud_colors.dart';
import '../../../profiles/domain/speech_profile.dart';
import '../../domain/telemetry_point.dart';

class PacingZoneBreakdown {
  final double slowPercent;
  final double targetPercent;
  final double rushPercent;
  final int longestRushSeconds;

  const PacingZoneBreakdown({
    required this.slowPercent,
    required this.targetPercent,
    required this.rushPercent,
    required this.longestRushSeconds,
  });

  factory PacingZoneBreakdown.fromPoints(
    List<TelemetryPoint> points,
    SpeechProfile profile,
  ) {
    final activePoints =
        points.where((p) => p.instantWpm > 0 && !p.isPauseEvent).toList();
    if (activePoints.isEmpty) {
      return const PacingZoneBreakdown(
        slowPercent: 0,
        targetPercent: 0,
        rushPercent: 0,
        longestRushSeconds: 0,
      );
    }

    int slow = 0;
    int target = 0;
    int rush = 0;
    int currentRushStreak = 0;
    int longestRush = 0;

    for (final pt in points) {
      if (pt.isPauseEvent || pt.instantWpm <= 0) {
        currentRushStreak = 0;
        continue;
      }
      if (pt.instantWpm < profile.minWpm) {
        slow++;
        currentRushStreak = 0;
      } else if (pt.instantWpm >= profile.rushThreshold) {
        rush++;
        currentRushStreak++;
        if (currentRushStreak > longestRush) {
          longestRush = currentRushStreak;
        }
      } else {
        target++;
        currentRushStreak = 0;
      }
    }

    final total = slow + target + rush;
    if (total == 0) {
      return const PacingZoneBreakdown(
        slowPercent: 0,
        targetPercent: 0,
        rushPercent: 0,
        longestRushSeconds: 0,
      );
    }

    return PacingZoneBreakdown(
      slowPercent: (slow / total) * 100,
      targetPercent: (target / total) * 100,
      rushPercent: (rush / total) * 100,
      longestRushSeconds: longestRush,
    );
  }
}

class PacingTimelineCard extends StatefulWidget {
  final List<TelemetryPoint> points;
  final SpeechProfile profile;
  final int durationSeconds;

  const PacingTimelineCard({
    super.key,
    required this.points,
    required this.profile,
    required this.durationSeconds,
  });

  @override
  State<PacingTimelineCard> createState() => _PacingTimelineCardState();
}

class _PacingTimelineCardState extends State<PacingTimelineCard> {
  int? _selectedIndex;

  String _formatSeconds(int seconds) {
    final clamped = math.max(0, seconds);
    final m = (clamped ~/ 60).toString().padLeft(2, '0');
    final s = (clamped % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _updateSelection(Offset localPosition, double chartWidth) {
    if (widget.points.length < 2) return;
    const double leftPad = 34;
    const double rightPad = 10;
    final usableWidth = math.max(1.0, chartWidth - leftPad - rightPad);
    final ratio = ((localPosition.dx - leftPad) / usableWidth).clamp(0.0, 1.0);
    final idx = (ratio * (widget.points.length - 1)).round();
    if (_selectedIndex != idx) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    if (widget.points.length < 2) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceLevel2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.inputBorder),
        ),
        child: Text(
          'Not enough pacing samples recorded to plot a timeline for this run.',
          style: TextStyle(fontSize: 13, color: colors.textMuted),
        ),
      );
    }

    final breakdown = PacingZoneBreakdown.fromPoints(
      widget.points,
      widget.profile,
    );
    final selectedPoint =
        _selectedIndex != null && _selectedIndex! < widget.points.length
            ? widget.points[_selectedIndex!]
            : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: colors.surfaceLevel2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.inputBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _LegendDot(color: colors.paceSlow, label: 'Slow'),
                    _LegendDot(color: colors.paceTarget, label: 'In Zone'),
                    _LegendDot(color: colors.paceRush, label: 'Rush'),
                    _LegendDot(color: colors.brandPrimary, label: 'Pause'),
                  ],
                ),
              ),
              if (selectedPoint != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceLevel1,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.inputBorder),
                  ),
                  child: Text(
                    selectedPoint.isPauseEvent
                        ? '${_formatSeconds(selectedPoint.secondOffset)} • Pause'
                        : '${_formatSeconds(selectedPoint.secondOffset)} • ${selectedPoint.instantWpm.round()} WPM',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) =>
                    _updateSelection(d.localPosition, constraints.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _updateSelection(d.localPosition, constraints.maxWidth),
                onHorizontalDragEnd: (_) =>
                    setState(() => _selectedIndex = null),
                child: SizedBox(
                  height: 148,
                  width: constraints.maxWidth,
                  child: CustomPaint(
                    painter: _PacingTimelinePainter(
                      points: widget.points,
                      profile: widget.profile,
                      durationSeconds: widget.durationSeconds,
                      selectedIndex: _selectedIndex,
                      colors: colors,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          _ZoneBreakdownBar(breakdown: breakdown),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                '${breakdown.slowPercent.round()}% Slow',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.paceSlow,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '${breakdown.targetPercent.round()}% In Zone',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.paceTarget,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '${breakdown.rushPercent.round()}% Rush',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.paceRush,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (breakdown.longestRushSeconds > 0)
                Text(
                  'Longest rush: ${breakdown.longestRushSeconds}s',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: colors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _ZoneBreakdownBar extends StatelessWidget {
  final PacingZoneBreakdown breakdown;

  const _ZoneBreakdownBar({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final slowFlex = breakdown.slowPercent.round().clamp(0, 100);
    final targetFlex = breakdown.targetPercent.round().clamp(0, 100);
    final rushFlex = breakdown.rushPercent.round().clamp(0, 100);
    final sum = slowFlex + targetFlex + rushFlex;

    if (sum == 0) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 7,
          child: ColoredBox(color: colors.inputBorder),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 7,
        child: Row(
          children: [
            if (slowFlex > 0)
              Expanded(
                flex: slowFlex,
                child: ColoredBox(
                  color: colors.paceSlow,
                  child: const SizedBox.expand(),
                ),
              ),
            if (targetFlex > 0)
              Expanded(
                flex: targetFlex,
                child: ColoredBox(
                  color: colors.paceTarget,
                  child: const SizedBox.expand(),
                ),
              ),
            if (rushFlex > 0)
              Expanded(
                flex: rushFlex,
                child: ColoredBox(
                  color: colors.paceRush,
                  child: const SizedBox.expand(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PacingTimelinePainter extends CustomPainter {
  final List<TelemetryPoint> points;
  final SpeechProfile profile;
  final int durationSeconds;
  final int? selectedIndex;
  final UpstageColors colors;

  const _PacingTimelinePainter({
    required this.points,
    required this.profile,
    required this.durationSeconds,
    required this.selectedIndex,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double leftPad = 34;
    const double rightPad = 10;
    const double topPad = 8;
    const double bottomPad = 22;

    final plotWidth = math.max(1.0, size.width - leftPad - rightPad);
    final plotHeight = math.max(1.0, size.height - topPad - bottomPad);
    final plotBottom = topPad + plotHeight;

    double maxPointWpm = 0;
    for (final pt in points) {
      if (pt.instantWpm > maxPointWpm) maxPointWpm = pt.instantWpm;
    }

    final double yMin = math.max(0.0, (profile.minWpm - 50).toDouble());
    final double yMax = math.max(
      profile.rushThreshold + 30.0,
      maxPointWpm + 15.0,
    );
    final double ySpan = math.max(1.0, yMax - yMin);

    double yForWpm(double wpm) {
      final norm = ((wpm - yMin) / ySpan).clamp(0.0, 1.0);
      return plotBottom - (norm * plotHeight);
    }

    final int maxOffset = math.max(
      1,
      math.max(durationSeconds, points.last.secondOffset),
    );
    double xForIndex(int index) {
      if (points.length <= 1) return leftPad;
      final offset = points[index].secondOffset;
      final ratio = (offset / maxOffset).clamp(0.0, 1.0);
      return leftPad + (ratio * plotWidth);
    }

    // 1. Target zone shaded band
    final yTargetTop = yForWpm(profile.maxWpm.toDouble());
    final yTargetBottom = yForWpm(profile.minWpm.toDouble());
    final targetBandPaint = Paint()
      ..color = colors.paceTarget.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTRB(leftPad, yTargetTop, leftPad + plotWidth, yTargetBottom),
      targetBandPaint,
    );

    // 2. Horizontal reference lines (minWpm, maxWpm, rushThreshold)
    final guidePaint = Paint()
      ..color = colors.inputBorder.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(leftPad, yTargetTop),
      Offset(leftPad + plotWidth, yTargetTop),
      guidePaint,
    );
    canvas.drawLine(
      Offset(leftPad, yTargetBottom),
      Offset(leftPad + plotWidth, yTargetBottom),
      guidePaint,
    );

    final yRush = yForWpm(profile.rushThreshold.toDouble());
    final rushGuidePaint = Paint()
      ..color = colors.paceRush.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(leftPad, yRush),
      Offset(leftPad + plotWidth, yRush),
      rushGuidePaint,
    );

    // 3. Y-axis labels
    _drawLabel(
      canvas,
      '${profile.rushThreshold}',
      Offset(0, yRush - 6),
      colors.paceRush.withValues(alpha: 0.85),
    );
    _drawLabel(
      canvas,
      '${profile.maxWpm}',
      Offset(0, yTargetTop - 6),
      colors.textMuted,
    );
    _drawLabel(
      canvas,
      '${profile.minWpm}',
      Offset(0, yTargetBottom - 6),
      colors.textMuted,
    );

    // 4. Area fill under curve
    final areaPath = Path()..moveTo(xForIndex(0), plotBottom);
    for (int i = 0; i < points.length; i++) {
      areaPath.lineTo(xForIndex(i), yForWpm(points[i].instantWpm));
    }
    areaPath.lineTo(xForIndex(points.length - 1), plotBottom);
    areaPath.close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          colors.brandPrimary.withValues(alpha: 0.20),
          colors.brandPrimary.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(leftPad, topPad, plotWidth, plotHeight));
    canvas.drawPath(areaPath, areaPaint);

    // 5. Color-coded WPM segments
    final linePaint = Paint()
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < points.length - 1; i++) {
      final p1 = Offset(xForIndex(i), yForWpm(points[i].instantWpm));
      final p2 = Offset(xForIndex(i + 1), yForWpm(points[i + 1].instantWpm));
      final avgWpm = (points[i].instantWpm + points[i + 1].instantWpm) / 2;
      linePaint.color = _colorForWpm(avgWpm);
      canvas.drawLine(p1, p2, linePaint);
    }

    // 6. Pause event markers (subtle vertical guide + baseline dot)
    final pauseLinePaint = Paint()
      ..color = colors.brandPrimary.withValues(alpha: 0.25)
      ..strokeWidth = 1.2;
    final pauseDotPaint = Paint()
      ..color = colors.brandPrimary
      ..style = PaintingStyle.fill;
    for (int i = 0; i < points.length; i++) {
      if (!points[i].isPauseEvent) continue;
      final px = xForIndex(i);
      canvas.drawLine(
        Offset(px, topPad),
        Offset(px, plotBottom),
        pauseLinePaint,
      );
      canvas.drawCircle(Offset(px, plotBottom - 3), 3.2, pauseDotPaint);
    }

    // 7. X-axis time labels
    _drawLabel(
      canvas,
      '00:00',
      Offset(leftPad, plotBottom + 5),
      colors.textMuted,
    );
    if (maxOffset >= 4) {
      final midText = _formatShortTime(maxOffset ~/ 2);
      _drawLabel(
        canvas,
        midText,
        Offset(leftPad + (plotWidth / 2) - 14, plotBottom + 5),
        colors.textMuted,
      );
    }
    final endText = _formatShortTime(maxOffset);
    _drawLabel(
      canvas,
      endText,
      Offset(leftPad + plotWidth - 28, plotBottom + 5),
      colors.textMuted,
    );

    // 8. Interactive selection crosshair
    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < points.length) {
      final sx = xForIndex(selectedIndex!);
      final sy = yForWpm(points[selectedIndex!].instantWpm);
      final crosshairPaint = Paint()
        ..color = colors.textPrimary.withValues(alpha: 0.35)
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(sx, topPad),
        Offset(sx, plotBottom),
        crosshairPaint,
      );
      canvas.drawCircle(
        Offset(sx, sy),
        4.5,
        Paint()..color = _colorForWpm(points[selectedIndex!].instantWpm),
      );
      canvas.drawCircle(
        Offset(sx, sy),
        2.0,
        Paint()..color = colors.surfaceLevel1,
      );
    }
  }

  Color _colorForWpm(double wpm) {
    if (wpm < profile.minWpm) return colors.paceSlow;
    if (wpm >= profile.rushThreshold) return colors.paceRush;
    return colors.paceTarget;
  }

  String _formatShortTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _drawLabel(Canvas canvas, String text, Offset offset, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w500,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _PacingTimelinePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.profile != profile ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.colors != colors;
  }
}
