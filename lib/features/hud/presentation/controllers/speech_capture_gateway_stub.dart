import 'dart:async';
import 'dart:typed_data';
import 'speech_capture_gateway.dart';

SpeechCaptureGateway createPlatformSpeechCaptureGateway() =>
    WebFallbackSpeechCaptureGateway();

class WebFallbackSpeechCaptureGateway implements SpeechCaptureGateway {
  @override
  Future<MicrophoneAccessResult> requestMicrophoneAccess() async {
    return MicrophoneAccessResult.unavailableInEnvironment;
  }

  @override
  Future<void> initializeStreamingRecognizer() async {}

  @override
  Future<Stream<Uint8List>> startPcmStream() async {
    return const Stream<Uint8List>.empty();
  }

  @override
  SherpaDecodeOutcome acceptAndDecodeWaveform(Float32List samples) {
    return const SherpaDecodeOutcome(partialText: '', isEndpoint: false);
  }

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> releaseResources() async {}

  @override
  Future<void> openSystemSettings() async {}
}
