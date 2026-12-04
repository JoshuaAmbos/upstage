import 'package:flutter/foundation.dart';

@immutable
class RehearsalSession {
  final String id;
  final String profileId;
  final int startTimestamp;
  final int actualDurationSeconds;
  final int totalWords;
  final double averageWpm;
  final int pauseCount;
  final double paceConsistencyScore;
  final String? reflectionNotes;
  final String? transcript;

  const RehearsalSession({
    required this.id,
    required this.profileId,
    required this.startTimestamp,
    required this.actualDurationSeconds,
    required this.totalWords,
    required this.averageWpm,
    required this.pauseCount,
    required this.paceConsistencyScore,
    this.reflectionNotes,
    this.transcript,
  });

  String get formattedDuration {
    final mins = (actualDurationSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (actualDurationSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  DateTime get startedAt =>
      DateTime.fromMillisecondsSinceEpoch(startTimestamp);

  String get startLabel {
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
    final dt = startedAt;
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $hour12:$minute $period';
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'profile_id': profileId,
      'start_timestamp': startTimestamp,
      'actual_duration_seconds': actualDurationSeconds,
      'total_words': totalWords,
      'average_wpm': averageWpm,
      'pause_count': pauseCount,
      'pace_consistency_score': paceConsistencyScore,
      'reflection_notes': reflectionNotes,
      'transcript': transcript,
    };
  }

  RehearsalSession copyWith({
    String? reflectionNotes,
    bool clearReflectionNotes = false,
    String? transcript,
  }) {
    return RehearsalSession(
      id: id,
      profileId: profileId,
      startTimestamp: startTimestamp,
      actualDurationSeconds: actualDurationSeconds,
      totalWords: totalWords,
      averageWpm: averageWpm,
      pauseCount: pauseCount,
      paceConsistencyScore: paceConsistencyScore,
      reflectionNotes:
          clearReflectionNotes ? null : (reflectionNotes ?? this.reflectionNotes),
      transcript: transcript ?? this.transcript,
    );
  }

  factory RehearsalSession.fromMap(Map<String, Object?> map) {
    return RehearsalSession(
      id: map['id'] as String,
      profileId: map['profile_id'] as String,
      startTimestamp: (map['start_timestamp'] as num).toInt(),
      actualDurationSeconds: (map['actual_duration_seconds'] as num).toInt(),
      totalWords: (map['total_words'] as num).toInt(),
      averageWpm: (map['average_wpm'] as num).toDouble(),
      pauseCount: (map['pause_count'] as num).toInt(),
      paceConsistencyScore: (map['pace_consistency_score'] as num).toDouble(),
      reflectionNotes: map['reflection_notes'] as String?,
      transcript: map['transcript'] as String?,
    );
  }
}
