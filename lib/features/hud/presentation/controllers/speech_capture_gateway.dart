import 'package:flutter/foundation.dart';
import 'speech_capture_gateway_stub.dart'
    if (dart.library.ffi) 'speech_capture_gateway_io.dart';

enum MicrophoneAccessResult {
  granted,
  denied,
  unavailableInEnvironment,
}

@immutable
class SherpaDecodeOutcome {
  final String partialText;
  final String committedSegment;
  final bool isEndpoint;
  final double rms;

  const SherpaDecodeOutcome({
    required this.partialText,
    this.committedSegment = '',
    required this.isEndpoint,
    this.rms = 0.0,
  });
}

abstract class SpeechCaptureGateway {
  Stream<SherpaDecodeOutcome> get decodeOutcomes;
  Future<MicrophoneAccessResult> requestMicrophoneAccess();
  Future<void> initializeStreamingRecognizer();
  Future<Stream<Uint8List>> startPcmStream();
  void feedPcmChunk(Uint8List pcmBytes);
  Future<void> stopRecording();
  Future<void> releaseResources();
  Future<void> openSystemSettings();
}

SpeechCaptureGateway createSpeechCaptureGateway() =>
    createPlatformSpeechCaptureGateway();
