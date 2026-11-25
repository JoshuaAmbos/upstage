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
  final bool isEndpoint;

  const SherpaDecodeOutcome({
    required this.partialText,
    required this.isEndpoint,
  });
}

abstract class SpeechCaptureGateway {
  Future<MicrophoneAccessResult> requestMicrophoneAccess();
  Future<void> initializeStreamingRecognizer();
  Future<Stream<Uint8List>> startPcmStream();
  SherpaDecodeOutcome acceptAndDecodeWaveform(Float32List samples);
  Future<void> stopRecording();
  Future<void> releaseResources();
  Future<void> openSystemSettings();
}

SpeechCaptureGateway createSpeechCaptureGateway() =>
    createPlatformSpeechCaptureGateway();
