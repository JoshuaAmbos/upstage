import 'dart:async';
import 'dart:typed_data';
import 'speech_capture_gateway.dart';

SpeechCaptureGateway createPlatformSpeechCaptureGateway() =>
    WebFallbackSpeechCaptureGateway();

class WebFallbackSpeechCaptureGateway implements SpeechCaptureGateway {
  @override
  Stream<SherpaDecodeOutcome> get decodeOutcomes =>
      const Stream<SherpaDecodeOutcome>.empty();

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
  void feedPcmChunk(Uint8List pcmBytes) {}

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> releaseResources() async {}

  @override
  Future<void> openSystemSettings() async {}
}
