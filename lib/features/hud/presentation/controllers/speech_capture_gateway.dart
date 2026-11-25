import 'dart:typed_data';
import 'speech_capture_gateway_stub.dart'
    if (dart.library.ffi) 'speech_capture_gateway_io.dart';

enum MicrophoneAccessResult {
  granted,
  denied,
  unavailableInEnvironment,
}

abstract class SpeechCaptureGateway {
  Future<MicrophoneAccessResult> requestMicrophoneAccess();
  Future<void> prepareWhisperModel();
  Future<Stream<Uint8List>> startPcmStream();
  Future<String> writeWavChunk(Uint8List wavBytes, {required int slotIndex});
  Future<String?> transcribeWavFile(String wavPath);
  Future<void> stopRecording();
  Future<void> releaseResources();
  Future<void> openSystemSettings();
}

SpeechCaptureGateway createSpeechCaptureGateway() =>
    createPlatformSpeechCaptureGateway();
