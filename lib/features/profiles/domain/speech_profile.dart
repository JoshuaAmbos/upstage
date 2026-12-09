import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/target_profile.dart';
import '../../../core/models/user_avatar.dart';

const Uuid _profileUuid = Uuid();

@immutable
class SpeechProfile {
  final String id;
  final String title;
  final int minWpm;
  final int maxWpm;
  final int rushThreshold;
  final int targetDurationSeconds;
  final bool isActive;
  final int createdAt;
  final String? avatarRef;
  final String? localImagePath;

  const SpeechProfile({
    required this.id,
    required this.title,
    required this.minWpm,
    required this.maxWpm,
    required this.rushThreshold,
    required this.targetDurationSeconds,
    this.isActive = false,
    required this.createdAt,
    this.avatarRef,
    this.localImagePath,
  });

  static const String defaultCapstoneId = 'profile_capstone_defense';
  static const String deletedProfileTitle = 'Deleted Profile';

  factory SpeechProfile.deletedFallback(String id) {
    return SpeechProfile(
      id: id,
      title: deletedProfileTitle,
      minWpm: 130,
      maxWpm: 155,
      rushThreshold: 170,
      targetDurationSeconds: 600,
      createdAt: 0,
    );
  }

  bool get isDeletedFallback =>
      createdAt == 0 && title == deletedProfileTitle;

  String get specSummary =>
      '$wpmRangeLabel • $durationLabel • Rush >$rushThreshold';

  factory SpeechProfile.defaultCapstone({int? createdAt}) {
    return SpeechProfile(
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

  factory SpeechProfile.fromTargetProfile(
    TargetProfile profile, {
    String? id,
    bool isActive = false,
    int? createdAt,
  }) {
    final now = createdAt ?? DateTime.now().millisecondsSinceEpoch;
    return SpeechProfile(
      id: id ?? 'profile_${_profileUuid.v4()}',
      title: profile.title.trim(),
      minWpm: profile.minWpm,
      maxWpm: profile.maxWpm,
      rushThreshold: profile.rushThreshold,
      targetDurationSeconds:
          profile.durationMinutes <= 0 ? 0 : profile.durationMinutes * 60,
      isActive: isActive,
      createdAt: now,
    );
  }

  TargetProfile toTargetProfile() {
    return TargetProfile(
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

  UserAvatar get resolvedAvatar {
    final local = localImagePath?.trim();
    if (local != null && local.isNotEmpty) {
      final remote = (avatarRef != null && avatarRef!.startsWith('storage:'))
          ? avatarRef!.substring('storage:'.length)
          : null;
      return UserAvatar.custom(
        localFilePath: local,
        remoteStoragePath: remote,
      );
    }
    if (avatarRef != null && avatarRef!.isNotEmpty) {
      return UserAvatar.fromSyncString(avatarRef);
    }
    return UserAvatar.none;
  }

  SpeechProfile copyWith({
    String? id,
    String? title,
    int? minWpm,
    int? maxWpm,
    int? rushThreshold,
    int? targetDurationSeconds,
    bool? isActive,
    int? createdAt,
    String? avatarRef,
    String? localImagePath,
    bool clearAvatar = false,
  }) {
    return SpeechProfile(
      id: id ?? this.id,
      title: title ?? this.title,
      minWpm: minWpm ?? this.minWpm,
      maxWpm: maxWpm ?? this.maxWpm,
      rushThreshold: rushThreshold ?? this.rushThreshold,
      targetDurationSeconds:
          targetDurationSeconds ?? this.targetDurationSeconds,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      avatarRef: clearAvatar ? null : (avatarRef ?? this.avatarRef),
      localImagePath:
          clearAvatar ? null : (localImagePath ?? this.localImagePath),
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
      'avatar_ref': avatarRef,
      'local_image_path': localImagePath,
    };
  }

  factory SpeechProfile.fromMap(Map<String, Object?> map) {
    return SpeechProfile(
      id: map['id'] as String,
      title: map['title'] as String,
      minWpm: (map['min_wpm'] as num).toInt(),
      maxWpm: (map['max_wpm'] as num).toInt(),
      rushThreshold: (map['rush_threshold'] as num).toInt(),
      targetDurationSeconds: (map['target_duration_seconds'] as num).toInt(),
      isActive: ((map['is_active'] as num?)?.toInt() ?? 0) == 1,
      createdAt: (map['created_at'] as num).toInt(),
      avatarRef: map['avatar_ref'] as String?,
      localImagePath: map['local_image_path'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SpeechProfile &&
            other.id == id &&
            other.title == title &&
            other.minWpm == minWpm &&
            other.maxWpm == maxWpm &&
            other.rushThreshold == rushThreshold &&
            other.targetDurationSeconds == targetDurationSeconds &&
            other.isActive == isActive &&
            other.createdAt == createdAt &&
            other.avatarRef == avatarRef &&
            other.localImagePath == localImagePath);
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
        avatarRef,
        localImagePath,
      );
}
