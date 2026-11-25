import 'package:flutter/foundation.dart';

@immutable
class TelemetryPoint {
  final int? id;
  final String? sessionId;
  final int secondOffset;
  final double instantWpm;
  final bool isPauseEvent;

  const TelemetryPoint({
    this.id,
    this.sessionId,
    required this.secondOffset,
    required this.instantWpm,
    this.isPauseEvent = false,
  });

  Map<String, Object?> toMap({String? sessionIdOverride}) {
    return {
      if (id != null) 'id': id,
      'session_id': sessionIdOverride ?? sessionId,
      'second_offset': secondOffset,
      'instant_wpm': instantWpm,
      'is_pause_event': isPauseEvent ? 1 : 0,
    };
  }

  factory TelemetryPoint.fromMap(Map<String, Object?> map) {
    return TelemetryPoint(
      id: (map['id'] as num?)?.toInt(),
      sessionId: map['session_id'] as String?,
      secondOffset: (map['second_offset'] as num).toInt(),
      instantWpm: (map['instant_wpm'] as num).toDouble(),
      isPauseEvent: ((map['is_pause_event'] as num?)?.toInt() ?? 0) == 1,
    );
  }
}
