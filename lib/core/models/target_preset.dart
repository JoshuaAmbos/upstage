import 'package:flutter/foundation.dart';

@immutable
class TargetPreset {
  final String title;
  final int minWpm;
  final int maxWpm;
  final int rushThreshold;
  final int durationMinutes;

  const TargetPreset({
    required this.title,
    required this.minWpm,
    required this.maxWpm,
    required this.rushThreshold,
    required this.durationMinutes,
  });

  static const List<TargetPreset> presets = [
    TargetPreset(
      title: 'Capstone Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      durationMinutes: 10,
    ),
    TargetPreset(
      title: '5-Minute Pitch',
      minWpm: 145,
      maxWpm: 165,
      rushThreshold: 180,
      durationMinutes: 5,
    ),
    TargetPreset(
      title: 'Debate Opening',
      minWpm: 120,
      maxWpm: 140,
      rushThreshold: 160,
      durationMinutes: 7,
    ),
  ];

  String get wpmRangeLabel => '$minWpm–$maxWpm WPM';
  String get presetSubtitle =>
      '$wpmRangeLabel • $durationMinutes min • Rush >$rushThreshold';
  String get formattedDuration => '$durationMinutes:00 min';
  String get rushThresholdLabel => '>$rushThreshold WPM';
}
