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
  Future<void> prepareWhisperModel() async {}

  @override
  Future<Stream<Uint8List>> startPcmStream() async {
    return const Stream<Uint8List>.empty();
  }

  @override
  Future<String> writeWavChunk(
    Uint8List wavBytes, {
    required int slotIndex,
  }) async {
    return slotIndex % 2 == 0 ? 'chunk_a.wav' : 'chunk_b.wav';
  }

  @override
  Future<String?> transcribeWavFile(String wavPath) async {
    return null;
  }

  @override
  Future<void> stopRecording() async {}

  @override
  Future<void> releaseResources() async {}

  @override
  Future<void> openSystemSettings() async {}
}
