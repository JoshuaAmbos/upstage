import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../../core/theme/hud_colors.dart';

class TachometerPainter extends CustomPainter {
  final double wpm;
  final int minWpm;
  final int maxWpm;
  final int rushThreshold;
  final Color activeColor;
  final Color trackColor;
  final Color needleColor;
  final Color innerGuideColor;
  final Color slowColor;
  final Color targetColor;
  final Color rushColor;

  const TachometerPainter({
    required this.wpm,
    required this.minWpm,
    required this.maxWpm,
    required this.rushThreshold,
    required this.activeColor,
    this.trackColor = AppColors.darkLevel2,
    this.needleColor = Colors.white,
    this.innerGuideColor = const Color(0x8C1E293B),
    this.slowColor = AppColors.paceSlowBlue,
    this.targetColor = AppColors.paceTargetGreen,
    this.rushColor = AppColors.paceRushRed,
  });

  static const double _startAngle = math.pi * 0.75;
  static const double _totalSweep = math.pi * 1.5;

  double get _scaleMin => math.min(60, minWpm - 40).toDouble();
  double get _scaleMax => math.max(rushThreshold + 45, 220).toDouble();

  double _fractionForWpm(double value) {
    final span = (_scaleMax - _scaleMin).clamp(1.0, double.infinity);
    return ((value - _scaleMin) / span).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2;
    final zoneBandRadius = outerRadius - 4.0;
    final trackRadius = outerRadius - 16.0;
    final innerGuideRadius = trackRadius - 13.0;

    final innerGuidePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = innerGuideColor;
    canvas.drawCircle(center, innerGuideRadius, innerGuidePaint);

    final trackRect = Rect.fromCircle(center: center, radius: trackRadius);
    final baseTrackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12.0
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    canvas.drawArc(trackRect, _startAngle, _totalSweep, false, baseTrackPaint);

    final minFraction = _fractionForWpm(minWpm.toDouble());
    final maxFraction = _fractionForWpm(maxWpm.toDouble());
    final rushFraction = _fractionForWpm(rushThreshold.toDouble());

    final zoneRect = Rect.fromCircle(center: center, radius: zoneBandRadius);
    const segmentGap = 0.028;

    _drawZoneArc(
      canvas: canvas,
      rect: zoneRect,
      startFraction: 0.0,
      endFraction: minFraction,
      gapAfter: segmentGap,
      color: slowColor.withValues(alpha: 0.85),
      strokeWidth: 3.5,
    );
    _drawZoneArc(
      canvas: canvas,
      rect: zoneRect,
      startFraction: minFraction,
      endFraction: maxFraction,
      gapBefore: segmentGap / 2,
      gapAfter: segmentGap / 2,
      color: targetColor,
      strokeWidth: 4.0,
    );
    _drawZoneArc(
      canvas: canvas,
      rect: zoneRect,
      startFraction: maxFraction,
      endFraction: 1.0,
      gapBefore: segmentGap,
      color: rushColor.withValues(alpha: 0.85),
      strokeWidth: 3.5,
    );

    _drawZoneArc(
      canvas: canvas,
      rect: trackRect,
      startFraction: minFraction,
      endFraction: maxFraction,
      color: targetColor.withValues(alpha: 0.16),
      strokeWidth: 12.0,
    );

    _drawTick(
      canvas: canvas,
      center: center,
      angle: _startAngle + (_totalSweep * minFraction),
      innerRadius: trackRadius - 7.5,
      outerRadius: trackRadius + 7.5,
      color: slowColor.withValues(alpha: 0.75),
    );
    _drawTick(
      canvas: canvas,
      center: center,
      angle: _startAngle + (_totalSweep * maxFraction),
      innerRadius: trackRadius - 7.5,
      outerRadius: trackRadius + 7.5,
      color: targetColor.withValues(alpha: 0.85),
    );
    _drawTick(
      canvas: canvas,
      center: center,
      angle: _startAngle + (_totalSweep * rushFraction),
      innerRadius: trackRadius - 7.5,
      outerRadius: trackRadius + 7.5,
      color: rushColor.withValues(alpha: 0.9),
    );

    final activeFraction = wpm <= 0 ? 0.0 : _fractionForWpm(wpm);
    final activeSweep = _totalSweep * activeFraction;
    final needleAngle = _startAngle + activeSweep;

    if (activeSweep > 0.005) {
      final glowPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14.0
        ..strokeCap = StrokeCap.round
        ..color = activeColor.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0);
      canvas.drawArc(trackRect, _startAngle, activeSweep, false, glowPaint);

      final activeArcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12.0
        ..strokeCap = StrokeCap.round
        ..color = activeColor;
      canvas.drawArc(
        trackRect,
        _startAngle,
        activeSweep,
        false,
        activeArcPaint,
      );
    }

    _drawNeedleIndicator(
      canvas: canvas,
      center: center,
      angle: needleAngle,
      trackRadius: trackRadius,
    );
  }

  void _drawZoneArc({
    required Canvas canvas,
    required Rect rect,
    required double startFraction,
    required double endFraction,
    required Color color,
    required double strokeWidth,
    double gapBefore = 0.0,
    double gapAfter = 0.0,
  }) {
    final start = _startAngle + (_totalSweep * startFraction) + gapBefore;
    final end = _startAngle + (_totalSweep * endFraction) - gapAfter;
    final sweep = end - start;
    if (sweep <= 0) return;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, start, sweep, false, paint);
  }

  void _drawTick({
    required Canvas canvas,
    required Offset center,
    required double angle,
    required double innerRadius,
    required double outerRadius,
    required Color color,
  }) {
    final p1 = Offset(
      center.dx + innerRadius * math.cos(angle),
      center.dy + innerRadius * math.sin(angle),
    );
    final p2 = Offset(
      center.dx + outerRadius * math.cos(angle),
      center.dy + outerRadius * math.sin(angle),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawLine(p1, p2, paint);
  }

  void _drawNeedleIndicator({
    required Canvas canvas,
    required Offset center,
    required double angle,
    required double trackRadius,
  }) {
    final needleInner = Offset(
      center.dx + (trackRadius - 15.0) * math.cos(angle),
      center.dy + (trackRadius - 15.0) * math.sin(angle),
    );
    final needleOuter = Offset(
      center.dx + (trackRadius + 9.0) * math.cos(angle),
      center.dy + (trackRadius + 9.0) * math.sin(angle),
    );
    final markerCenter = Offset(
      center.dx + trackRadius * math.cos(angle),
      center.dy + trackRadius * math.sin(angle),
    );

    final shaftPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = needleColor;
    canvas.drawLine(needleInner, needleOuter, shaftPaint);

    final haloPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = activeColor.withValues(alpha: 0.42)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);
    canvas.drawCircle(markerCenter, 8.5, haloPaint);

    final outerDotPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = activeColor;
    canvas.drawCircle(markerCenter, 6.5, outerDotPaint);

    final innerDotPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white;
    canvas.drawCircle(markerCenter, 3.0, innerDotPaint);
  }

  @override
  bool shouldRepaint(covariant TachometerPainter oldDelegate) {
    return oldDelegate.wpm != wpm ||
        oldDelegate.minWpm != minWpm ||
        oldDelegate.maxWpm != maxWpm ||
        oldDelegate.rushThreshold != rushThreshold ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.needleColor != needleColor ||
        oldDelegate.innerGuideColor != innerGuideColor ||
        oldDelegate.slowColor != slowColor ||
        oldDelegate.targetColor != targetColor ||
        oldDelegate.rushColor != rushColor;
  }
}
