import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/target_preset.dart';

const Uuid _presetUuid = Uuid();

@immutable
class SpeechPreset {
  final String id;
  final String title;
  final int minWpm;
  final int maxWpm;
  final int rushThreshold;
  final int targetDurationSeconds;
  final bool isActive;
  final int createdAt;

  const SpeechPreset({
    required this.id,
    required this.title,
    required this.minWpm,
    required this.maxWpm,
    required this.rushThreshold,
    required this.targetDurationSeconds,
    this.isActive = false,
    required this.createdAt,
  });

  static const String defaultCapstoneId = 'preset_capstone_defense';
  static const String deletedPresetTitle = 'Deleted Preset';

  factory SpeechPreset.deletedFallback(String id) {
    return SpeechPreset(
      id: id,
      title: deletedPresetTitle,
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      targetDurationSeconds: 600,
      createdAt: 0,
    );
  }

  bool get isDeletedFallback =>
      createdAt == 0 && title == deletedPresetTitle;

  String get specSummary =>
      '$wpmRangeLabel • $durationLabel • Rush >$rushThreshold';

  factory SpeechPreset.defaultCapstone({int? createdAt}) {
    return SpeechPreset(
      id: defaultCapstoneId,
      title: 'Capstone Defense',
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      targetDurationSeconds: 600,
      isActive: true,
      createdAt: createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  factory SpeechPreset.fromTargetPreset(
    TargetPreset preset, {
    String? id,
    bool isActive = false,
    int? createdAt,
  }) {
    final now = createdAt ?? DateTime.now().millisecondsSinceEpoch;
    return SpeechPreset(
      id: id ?? 'preset_${_presetUuid.v4()}',
      title: preset.title.trim(),
      minWpm: preset.minWpm,
      maxWpm: preset.maxWpm,
      rushThreshold: preset.rushThreshold,
      targetDurationSeconds:
          preset.durationMinutes <= 0 ? 0 : preset.durationMinutes * 60,
      isActive: isActive,
      createdAt: now,
    );
  }

  TargetPreset toTargetPreset() {
    return TargetPreset(
      title: title,
      minWpm: minWpm,
      maxWpm: maxWpm,
      rushThreshold: rushThreshold,
      durationMinutes: durationMinutes,
    );
  }

  bool get isOpenEnded => targetDurationSeconds <= 0;

  int get durationMinutes => isOpenEnded
      ? 0
      : (targetDurationSeconds / 60).round().clamp(1, 999);

  String get wpmRangeLabel => '$minWpm–$maxWpm WPM';

  String get formattedDuration {
    if (isOpenEnded) return 'Open-Ended';
    final mins = (targetDurationSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (targetDurationSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String get durationLabel {
    if (isOpenEnded) return 'Open-Ended';
    if (targetDurationSeconds % 60 == 0) {
      return '${targetDurationSeconds ~/ 60}:00 min';
    }
    return formattedDuration;
  }

  String get shortDurationLabel {
    if (isOpenEnded) return 'Open-Ended';
    return '$durationMinutes min';
  }

  String get compactDurationLabel {
    if (isOpenEnded) return 'Open';
    return '${durationMinutes}m';
  }

  String get rushThresholdLabel => '>$rushThreshold WPM';

  SpeechPreset copyWith({
    String? id,
    String? title,
    int? minWpm,
    int? maxWpm,
    int? rushThreshold,
    int? targetDurationSeconds,
    bool? isActive,
    int? createdAt,
  }) {
    return SpeechPreset(
      id: id ?? this.id,
      title: title ?? this.title,
      minWpm: minWpm ?? this.minWpm,
      maxWpm: maxWpm ?? this.maxWpm,
      rushThreshold: rushThreshold ?? this.rushThreshold,
      targetDurationSeconds:
          targetDurationSeconds ?? this.targetDurationSeconds,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'title': title,
      'min_wpm': minWpm,
      'max_wpm': maxWpm,
      'rush_threshold': rushThreshold,
      'target_duration_seconds': targetDurationSeconds,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt,
    };
  }

  factory SpeechPreset.fromMap(Map<String, Object?> map) {
    return SpeechPreset(
      id: map['id'] as String,
      title: map['title'] as String,
      minWpm: (map['min_wpm'] as num).toInt(),
      maxWpm: (map['max_wpm'] as num).toInt(),
      rushThreshold: (map['rush_threshold'] as num).toInt(),
      targetDurationSeconds: (map['target_duration_seconds'] as num).toInt(),
      isActive: ((map['is_active'] as num?)?.toInt() ?? 0) == 1,
      createdAt: (map['created_at'] as num).toInt(),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SpeechPreset &&
            other.id == id &&
            other.title == title &&
            other.minWpm == minWpm &&
            other.maxWpm == maxWpm &&
            other.rushThreshold == rushThreshold &&
            other.targetDurationSeconds == targetDurationSeconds &&
            other.isActive == isActive &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(
        id,
        title,
        minWpm,
        maxWpm,
        rushThreshold,
        targetDurationSeconds,
        isActive,
        createdAt,
      );
}
